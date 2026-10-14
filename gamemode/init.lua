--[[
	Hide and Seek - Server Component
	Round controller, spawning, spectator, conversion, admin commands.
	------------------------------------------------------
]]

-- ============================================================================
-- FILE INCLUDES
-- ============================================================================

-- This gamemode's own folder name, read from the engine rather than written down.
--
-- Every file.Find below used to name the folder as a literal, which is what made forking this
-- gamemode a find-and-replace job: a copy under a new name would silently discover the
-- ORIGINAL's lang files, player classes, plugins and libs, and load them. Deriving it means a
-- fork works by being copied.
local FOLDER = string.Replace(GM.Folder or "hideandseek", "gamemodes/", "")

AddCSLuaFile("cl_init.lua")
AddCSLuaFile("cl_hud.lua")
AddCSLuaFile("cl_scoreboard.lua")
AddCSLuaFile("cl_teamselect.lua")
AddCSLuaFile("shared.lua")
AddCSLuaFile("sh_config.lua")
AddCSLuaFile("cl_config.lua")
AddCSLuaFile("cl_appearance.lua")
AddCSLuaFile("sh_lang.lua")
AddCSLuaFile("sh_messages.lua")
AddCSLuaFile("pointshop.lua")  -- the PointShop sends it too; harmless twice

-- Add lang files
local langFiles = file.Find("gamemodes/" .. FOLDER .. "/gamemode/lang/*.lua", "GAME")
for _, langFile in ipairs(langFiles) do
	AddCSLuaFile("lang/" .. langFile)
end

-- Add player class files
local classFiles = file.Find("gamemodes/" .. FOLDER .. "/gamemode/player_class/*.lua", "GAME")
for _, classFile in ipairs(classFiles) do
	AddCSLuaFile("player_class/" .. classFile)
end

-- Add mapvote files
AddCSLuaFile("mapvote/mapvote_shared.lua")
AddCSLuaFile("mapvote/cl_mapvote.lua")

-- Add plugin files (AddCSLuaFile must happen before include(shared.lua))
if file.Exists("gamemodes/" .. FOLDER .. "/gamemode/sh_plugins.lua", "GAME") then
	AddCSLuaFile("sh_plugins.lua")
	local pluginFiles = file.Find("gamemodes/" .. FOLDER .. "/gamemode/plugins/*.lua", "GAME")
	for _, pluginFile in ipairs(pluginFiles) do
		AddCSLuaFile("plugins/" .. pluginFile)
	end
end

-- Send client-only lib files (cl_*.lua) to clients
local clLibFiles = file.Find("gamemodes/" .. FOLDER .. "/gamemode/libs/cl_*.lua", "GAME")
for _, libFile in ipairs(clLibFiles) do
	AddCSLuaFile("libs/" .. libFile)
end

include("shared.lua")

-- Execute plugins now that COREFW (defined in shared.lua) is available
if file.Exists("gamemodes/" .. FOLDER .. "/gamemode/sh_plugins.lua", "GAME") then
	include("sh_plugins.lua")
end

-- ============================================================================
-- MODULE FILES (split out of init.lua). Server-only; they define GM methods,
-- hooks and concommands that only touch net strings / globals at runtime, so
-- loading them up here (before those are declared below) is safe.
-- ============================================================================
include("sv_rounds.lua")      -- round state globals + seeker pick + last-hider check
include("sv_spectator.lua")    -- spectator system + BearSpectatorFix hook
include("sv_deathnotice.lua")  -- GM:PlayerDeath net death notices
include("sv_weapons.lua")      -- weapon pickup rules + whitelist
-- sv_movement.lua and libs/cl_movement.lua moved into the PointShop addon, so Bear Hunt gets
-- the same tool and both gamemodes move the same way. The addon loads and sends them.
AddCSLuaFile("libs/cl_trail.lua")     -- last-hider trail, drawn per viewer
include("sv_commands.lua")     -- ULX admin commands

COREFW:Dbg("INIT", "init.lua loaded, setting up network strings")

-- ============================================================================
-- NETWORK STRINGS
-- ============================================================================

util.AddNetworkString("HAS_TeamChange")
util.AddNetworkString("RoundAddedTime")
util.AddNetworkString("HAS_SeekerState")
util.AddNetworkString("HAS_Caught")
util.AddNetworkString("HAS_LastHider")
util.AddNetworkString("PlayerKilledByPlayer")
util.AddNetworkString("PlayerKilledSelf")
util.AddNetworkString("PlayerKilled")

-- ============================================================================
-- SERVER CONVARS
-- ============================================================================

CreateConVar("bear_require_minplayers", "1", FCVAR_ARCHIVE, "Require minimum players to start rounds")
CreateConVar("bear_min_players", "2", FCVAR_ARCHIVE, "Minimum non-spectator players required")

-- The round loop lives in sv_rounds.lua (included at the top of this file).
-- It owns the round state globals (SeekerChosen, LastHiderCalled) which the round and
-- player lifecycle hooks below read and write.

-- HAS.IsBigMap and HAS.ChooseBears are gone. Both existed only to serve the pre-round
-- bear draw: IsBigMap decided whether the map was large enough to justify a second or third
-- bear, and ChooseBears did the drawing. Hide and Seek never draws before the round -- the
-- single seeker is picked out of the live hiders in ChooseSeeker -- so neither had a
-- caller left once that branch went.

-- The ModelFix timer is gone.
--
-- It ran twice a second over every player, comparing their model against their team's model
-- and correcting anything that did not match, with an exemption for a PointShop model the
-- player actually had equipped. It existed because two teams had two models and any number
-- of things could leave someone wearing the wrong one -- a stale holster restore, a
-- mid-round team change, a disguise.
--
-- With one shared default there is no wrong-team model to correct to. Every model a player
-- can legitimately have is now either HASCFG.DefaultModel or something they own and
-- equipped, and PS_ResolvePlayerModel decides between those on spawn and on team change.
-- A polling loop that re-derives the same answer 120 times a minute is not a safety net
-- once the two inputs it arbitrates between have collapsed into one.

-- ============================================================================
-- UTILITY FUNCTIONS
-- ============================================================================

function UTIL_SpawnAllPlayers()
	for _, v in pairs(player.GetAll()) do
		if v:CanRespawn() and v:Team() ~= TEAM_SPECTATOR and v:Team() ~= TEAM_CONNECTING then
			v:Spawn()
		end
	end
end

function UTIL_StripAllPlayers()
	for _, v in pairs(player.GetAll()) do
		if v:Team() ~= TEAM_SPECTATOR and v:Team() ~= TEAM_CONNECTING then
			v:StripWeapons()
			v:StripAmmo()
		end
	end
end

function UTIL_FreezeAllPlayers()
	for _, v in pairs(player.GetAll()) do
		if v:Team() ~= TEAM_SPECTATOR and v:Team() ~= TEAM_CONNECTING then
			v:Freeze(true)
		end
	end
end

function UTIL_UnFreezeAllPlayers()
	for _, v in pairs(player.GetAll()) do
		if v:Team() ~= TEAM_SPECTATOR and v:Team() ~= TEAM_CONNECTING then
			v:Freeze(false)
		end
	end
end

local function killall()
	for _, v in pairs(player.GetAll()) do v:KillSilent() end
end

-- ============================================================================
-- ROUND CONTROLLER
-- ============================================================================

function GM:SetRoundWinner(ply, txt)
	SetGlobalEntity("RoundWinner", ply)
	SetGlobalInt("RRTextID", self:RRTextToID(txt))
end

function GM:SetRoundResult(i, txt)
	SetGlobalInt("RoundResult", i)
	SetGlobalInt("RRTextID", self:RRTextToID(txt))
end

function GM:ClearRoundResult()
	SetGlobalEntity("RoundWinner", NULL)
	SetGlobalInt("RoundResult", 0)
	SetGlobalInt("RRTextID", HAS.RR.NONE)
end

function GM:RRTextToID(txt)
	if not txt or txt == "" then return HAS.RR.NONE end
	local s = tostring(txt)
	if s == HASLang.HidersWin then return HAS.RR.HIDERS_WIN end
	if s == HASLang.SeekersWin then return HAS.RR.SEEKERS_WIN end
	if s == HASLang.DrawRnd then return HAS.RR.DRAW end
	return HAS.RR.NONE
end

function GM:SetInRound(b)
	SetGlobalBool("InRound", b)
end

function GM:GetRoundTime(iNum)
	-- The hiding window is added on top of the round rather than taken out of it, so
	-- HASCFG.RoundTime means what it says: that many seconds of actual hunting. Counting
	-- the blind against the clock would pay the hiders for time nobody was looking for
	-- them, and would quietly shorten the hunt every time an admin raised HideTime.
	return self.RoundLength + (HASCFG.HideTime or 0)
end

function GM:AddRoundTime(t)
	if not self:InRound() then return end
	SetGlobalFloat("RoundEndTime", GetGlobalFloat("RoundEndTime", CurTime()) + t)
	timer.Adjust("RoundEndTimer", GetGlobalFloat("RoundEndTime") - GetGlobalFloat("RoundStartTime"), 0, function()
		GAMEMODE:RoundTimerEnd()
	end)
	net.Start("RoundAddedTime")
		net.WriteFloat(t)
	net.Broadcast()
end

function GM:HasReachedRoundLimit(iNum)
	if HASCFG.RoundLimit > 0 and iNum > HASCFG.RoundLimit then
		Infectreset = false
		timer.Simple(0.5, function()
			if MapVote and MapVote.Start then
				pcall(function() MapVote:Start() end)
			end
		end)
		return true
	end
	return false
end

function GM:CanStartRound(iNum)
	local cv = GetConVar("bear_require_minplayers")
	if cv and cv:GetBool() and not self._ForceStartOverride then
		local min = math.max(1, GetConVar("bear_min_players"):GetInt())
		local count = 0
		for _, ply in ipairs(player.GetAll()) do
			if IsValid(ply) then
				if ply:IsBot() then
					count = count + 1
				else
					local spec = ply:Team() == TEAM_SPECTATOR or ply:Team() == TEAM_UNASSIGNED
					local want = ply:GetInfoNum("bear_spectate", 0) == 1
					if not spec and not want then count = count + 1 end
				end
			end
		end
		if count < min then return false end
	end
	return true
end

function GM:CanEndRoundBasedGame()
	return false
end

function GM:StartRoundBasedGame()
	self:PreRoundStart(1)
end

function GM:PreRoundStart(iNum)
	local timeLimit = self.GameLength and (self.GameLength * 60) or -1
	local timeLimitReached = timeLimit > 0 and CurTime() >= timeLimit
	if timeLimitReached or self:HasReachedRoundLimit(iNum) then
		COREFW:Dbg("ROUND", "EndOfGame triggered (timelimit or roundlimit)")
		self:EndOfGame(true)
		return
	end
	if not self:CanStartRound(iNum) then
		-- Waiting for players. This re-enters once a second, so neither this nor the
		-- entry log below may fire unthrottled — an idle server would otherwise write
		-- 86k lines a day and rotate anything useful out of the debug dump.
		self._lastWaitPrint = self._lastWaitPrint or 0
		if CurTime() - self._lastWaitPrint >= 30 then
			COREFW:Dbg("ROUND", "Cannot start round " .. iNum .. " - not enough players, retrying...")
			self._lastWaitPrint = CurTime()
		end
		timer.Simple(1, function() GAMEMODE:PreRoundStart(iNum) end)
		return
	end

	-- Logged here rather than at the top of the function so it only fires when a round
	-- is actually starting, not on every failed retry.
	COREFW:Dbg("ROUND", "PreRoundStart(" .. iNum .. ") called")

	timer.Simple(self.RoundPreStartTime, function() GAMEMODE:RoundStart() end)
	SetGlobalInt("RoundNumber", iNum)
	SetGlobalFloat("RoundStartTime", CurTime() + self.RoundPreStartTime)

	self:ClearRoundResult()
	self:OnPreRoundStart(iNum)
	self:SetInRound(true)
end

function GM:RoundStart()
	local num = GetGlobalInt("RoundNumber")
	local dur = self:GetRoundTime(num)
	COREFW:Dbg("ROUND", "RoundStart() round#" .. num .. " duration=" .. dur .. "s")

	self:OnRoundStart(num)

	timer.Create("RoundEndTimer", dur, 0, function() GAMEMODE:RoundTimerEnd() end)
	-- FIX: Removed empty CheckRoundEnd timer — GM:CheckRoundEnd() was an empty function.
	-- Round end is already handled by PostPlayerDeath/PlayerDisconnected calling CheckPlayerDeathRoundEnd.

	SetGlobalFloat("RoundEndTime", CurTime() + dur)
end

function GM:RoundEndWithResult(result, txt)
	-- A round ending had no sound at all. The reference gamemode plays one on both endings,
	-- and it is the single moment in the round where every player wants to know something
	-- happened without reading anything.
	--
	-- Here rather than at the two call sites: both endings pass through this function, and
	-- putting it at the sites is how you end up with one of them silent after a refactor.
	for _, p in ipairs(player.GetAll()) do
		if IsValid(p) then p:EmitSound("misc/happy_birthday.wav", 90, 100) end
	end

	if type(result) == "number" then
		self:SetRoundResult(result, txt)
		self:RoundEnd()
		self:OnRoundResult(result, txt)
	else
		self:SetRoundWinner(result, txt)
		self:RoundEnd()
		self:OnRoundWinner(result, txt)
	end
end

function GM:RoundEnd()
	if not self:InRound() then return end
	COREFW:Dbg("ROUND", "RoundEnd() round#" .. GetGlobalInt("RoundNumber"))

	self:OnRoundEnd(GetGlobalInt("RoundNumber"))
	self:SetInRound(false)

	timer.Destroy("RoundEndTimer")
	timer.Destroy("CheckRoundEnd")
	SetGlobalFloat("RoundEndTime", -1)

	timer.Simple(self.RoundPostLength, function()
		GAMEMODE:PreRoundStart(GetGlobalInt("RoundNumber") + 1)
	end)
end

-- ============================================================================
-- ROUND EVENTS
-- ============================================================================

function GM:OnPreRoundStart(num)
	COREFW:Dbg("ROUND", "OnPreRoundStart(" .. num .. ") - cleaning map")
	game.CleanUpMap()

	-- Reset the round's seeker state. Everyone starts the round hiding, every round.
	SeekerChosen = false
	LastHiderCalled = false

	-- Remove loose weapons
	for _, v in ipairs(ents.FindByClass("weapon_*")) do v:Remove() end

	-- Move everyone to Victims (except human spectators)
	local pool = table.Add(team.GetPlayers(TEAM_SEEK), team.GetPlayers(TEAM_UNASSIGNED))
	table.Add(pool, team.GetPlayers(TEAM_SPECTATOR))

	for _, ply in ipairs(pool) do
		if IsValid(ply) then
			-- Bots always go to victims
			if ply:IsBot() then
				ply:SetTeam(TEAM_HIDE)
			elseif ply:GetInfoNum("bear_spectate", 0) == 1 then
				ply:SetTeam(TEAM_SPECTATOR)
			else
				ply:SetTeam(TEAM_HIDE)
			end
		end
	end

	-- No seeker is drawn here. Bear Hunt picked its bears before the round and scaled the
	-- count with the playercount; Hide and Seek starts with the whole server hiding and picks
	-- the one seeker out of them after the hiding window, in ChooseSeeker.
	--
	-- That is why the HUD is told "no seeker" here rather than at the point of the pick:
	-- the window between the round starting and the seeker existing is a real part of the
	-- round, not a gap to paper over.
	COREFW:Dbg("ROUND", "Round queued - everyone hides, seeker picked after the hiding window")
	net.Start("HAS_SeekerState") net.WriteBool(false) net.Broadcast()

	UTIL_StripAllPlayers()
	UTIL_SpawnAllPlayers()
	UTIL_FreezeAllPlayers()

	COREFW:Dbg("ROUND", "All players stripped/spawned/frozen")
	HAS.SeekerReleased = false

	hook.Call("OnPreRoundStart", nil, num)
	BroadcastLua("hook.Call('OnPreRoundStart', nil, " .. num .. ")")
end

function GM:OnRoundStart(num)
	COREFW:Dbg("ROUND", "OnRoundStart(" .. num .. ") - unfreezing all")
	UTIL_UnFreezeAllPlayers()

	-- Seeker first, hiding window second. ChooseSeeker blinds them and sets the timer that
	-- lifts it; see the note there for why the pick does not wait for the window to expire.
	ChooseSeeker()

	hook.Call("OnRoundStart", nil, num)
	BroadcastLua("hook.Call('OnRoundStart', nil, " .. num .. ")")
end

function GM:OnRoundEnd(num)
	HAS.SeekerReleased = false  -- explicit false, not nil (prevents nil-comparison edge cases)
	timer.Remove("HAS_Unblind")
	timer.Remove("HAS_AFKCheck")
	-- Zero rather than left at the last round's value, so nothing between rounds reads a
	-- stale deadline and decides the seeker is blind during the intermission.
	SetGlobalFloat("BlindEndTime", 0)
	-- Clear per-round player state.
	-- Any collision override a special round set is dropped here, before the per-player
	-- clear below, so the re-apply in that loop lands on the restored default rather than
	-- on the round's override. A round ending early or erroring partway cannot leak it.
	HAS.ForcePlayerCollision = nil

	for _, p in ipairs(player.GetAll()) do
		-- Cleared here so ChooseSeeker's `or CurTime()` cannot carry a survival clock over
		-- from last round and pay somebody for time they spent in a round that already ended.
		p._HiddenSince = nil
		p:ApplyCollisionRules()
	end
	hook.Call("OnRoundEnd", nil, num)
	BroadcastLua("hook.Call('OnRoundEnd', nil, " .. num .. ")")
end

function GM:OnRoundResult(result, txt)
	team.AddScore(result, 1)
end

function GM:OnRoundWinner(ply, txt)
	if IsValid(ply) then ply:AddFrags(1) end
end

-- ============================================================================
-- ROUND END CHECKS
-- ============================================================================

function GM:GetTeamAliveCounts()
	local t = {}
	-- FIX: Use ipairs on sequential table from player.GetAll()
	for _, v in ipairs(player.GetAll()) do
		if v:Alive() and v:Team() > 0 and v:Team() < 1000 then
			local tm = v:Team()
			t[tm] = (t[tm] or 0) + 1
		end
	end
	return t
end

-- NOTE: GM:CheckRoundEnd is deliberately not defined. Nothing in this gamemode or the
-- base gamemode calls it — round end is driven entirely by CheckPlayerDeathRoundEnd
-- (from PostPlayerDeath / PlayerDisconnected) and RoundTimerEnd. An empty stub here
-- just looked like a hook that was supposed to do something.

function GM:RoundTimerEnd()
	if not self:InRound() then return end
	COREFW:Dbg("ROUND", "RoundTimerEnd() - time ran out, victims survive")

	-- Time ran out - victims survive
	for _, ply in pairs(player.GetAll()) do
		if ply:Team() == TEAM_HIDE and ply:Alive() then
			-- Survivor payout. No longer gated on the round having been an infection round,
			-- because every round is now.
			local survived  = ply._HiddenSince and (CurTime() - ply._HiddenSince) or 0
			local timePts   = math.floor(survived * (HASCFG.SurvivorPointsPerSec or 1))
			local fullBonus = HASCFG.SurvivorFullRoundBonus or 300
			local pts = 100 + timePts + fullBonus
			if LastHiderCalled then pts = pts + (HASCFG.LastHiderBonus or 200) end

			if ply.PS_GivePoints then
				local trailMsg = ""
				if TrailRisk and HASCFG.TrailRiskReward then
					local mult = TrailRisk.GetMultiplier(ply, HASCFG)
					if mult > 1.0 then
						local bonus = math.floor(pts * mult) - pts
						pts = pts + bonus
						trailMsg = string.format(" (Trail bonus: x%.2f!)", mult)
					end
				end
				ply:PS_GivePoints(pts)
				ply:PS_NotifyMsg("has.stayed_hidden", pts, trailMsg)
			end
		end
	end

	self:RoundEndWithResult(TEAM_HIDE, HASLang.HidersWin)
	timer.Simple(1, killall)
end

function GM:CheckPlayerDeathRoundEnd()
	if not self:InRound() then return end

	-- Nothing to decide while the seeker is still blind. Hiders are scattering and nobody
	-- can be caught, so the only way the counts move is a fall or a map hazard, and ending
	-- the round on that would end it before it started.
	if HAS.SeekerBlind() then return end

	local Teams = self:GetTeamAliveCounts()
	COREFW:Dbg("ROUND", "CheckPlayerDeathRoundEnd: seekerChosen=" .. tostring(SeekerChosen))
	for tid, cnt in pairs(Teams) do
		COREFW:Dbg("ROUND", "  team " .. tid .. " (" .. (team.GetName(tid) or "?") .. "): " .. cnt .. " alive")
	end

	local function SafeEnd(r, t)
		local ok, err = pcall(function() GAMEMODE:RoundEndWithResult(r, t) end)
		if not ok then
			MsgN("[RoundEnd Error] " .. tostring(err))
			SetGlobalInt("RoundNumber", 1)
		end
	end

	-- One ending, because there is one round type: the round is over when nobody is hiding.
	-- Seekers dying never ends it — they respawn — so the old normal-round branches (draw,
	-- last-team-standing, total domination) had nothing left to decide and are gone.
	local hidersAlive = Teams[TEAM_HIDE] or 0

	if hidersAlive == 1 and not LastHiderCalled then
		COREFW:Dbg("ROUND", "hidersAlive=1, calling last hider")
		self:CheckLastHider()
	end

	if hidersAlive == 0 and SeekerChosen then
		SafeEnd(TEAM_SEEK, HASLang.SeekersWin)
		for _, p in pairs(player.GetAll()) do
			if p:Team() == TEAM_SEEK and p.PS_GivePoints then
				p:PS_GivePoints(200); p:PS_NotifyMsg("has.everyone_found")
			end
		end
		timer.Simple(1, killall)
	end
end

hook.Add("PlayerDisconnected", "RoundCheck_Disconnect", function()
	timer.Simple(0.2, function() GAMEMODE:CheckPlayerDeathRoundEnd() end)
end)

hook.Add("PostPlayerDeath", "RoundCheck_Death", function()
	timer.Simple(0.2, function() GAMEMODE:CheckPlayerDeathRoundEnd() end)
end)

-- ============================================================================
-- GAMEMODE INITIALIZE
-- ============================================================================

function GM:Initialize()
	COREFW:Dbg("INIT", "GM:Initialize() starting")
	self.BaseClass:Initialize()
	self:CreateTeams()
	COREFW:Dbg("INIT", "RoundBased=" .. tostring(self.RoundBased) .. " TeamBased=" .. tostring(self.TeamBased))

	if self.RoundBased then
		COREFW:Dbg("INIT", "Scheduling StartRoundBasedGame in 3s")
		timer.Simple(3, function() GAMEMODE:StartRoundBasedGame() end)
	end
end

function GM:Think()
	self.BaseClass:Think()

	-- The per-tick living-hider list is gone with the proximity catch it fed. It existed so
	-- every seeker could scan for hiders in range without each one allocating its own table;
	-- with the catch moved into the hands SWEP nothing scans, so nothing needs the list and
	-- no class Think is dispatched at all.

	-- Game time limit check
	if not self.IsEndOfGame and not self.RoundBased then
		local timeLimit = self.GameLength and (self.GameLength * 60) or -1
		if timeLimit > 0 and CurTime() >= timeLimit then
			self:EndOfGame(true)
		end
	end
end

-- Hard backstop for player-vs-player collision.
--
-- Collision groups are the mechanism player *movement* respects, and ApplyCollisionRules
-- sets those. This covers the physics path as well, so nothing gets through by another
-- route — a shove resolved as a physics impulse rather than a movement trace, for one.
--
-- REMOVED: a ShouldCollide hook that returned false for every player pair.
--
-- ShouldCollide is not limited to physics contacts — trace collision rules consult it too,
-- and a bullet fired from one player at another is a trace between two players. Blanket
-- false meant those traces could not register a hit, so nobody could damage anybody.
--
-- It was never load-bearing anyway: the collision group set in ApplyCollisionRules already
-- handles pass-through, and SetAvoidPlayers(false) is what actually stopped the shoving.
-- This was a belt-and-braces addition for a problem the other two already covered.

-- Turns player collision on or off for everyone currently alive, for a mode that wants it.
--
-- Sets the runtime override rather than HASCFG, deliberately: HASCFG is static config, so
-- writing to it from a round would persist past that round and quietly become the new
-- default. HAS.ForcePlayerCollision is cleared in OnRoundEnd, so a round that turns this
-- on cannot leak it into the next one even if it ends early or errors partway through.
--
--   HAS.SetPlayerCollision(true)   -- during the round
--   HAS.SetPlayerCollision(nil)    -- back to whatever HASCFG says
function HAS.SetPlayerCollision(enabled)
	HAS.ForcePlayerCollision = enabled

	for _, p in ipairs(player.GetAll()) do
		if p.ApplyCollisionRules then p:ApplyCollisionRules() end
	end
end

-- ============================================================================
-- PLAYER SPAWN & DEATH
-- ============================================================================

function GM:PlayerInitialSpawn(pl)
	COREFW:Dbg("SPAWN", "PlayerInitialSpawn: " .. pl:Nick() .. " [" .. pl:SteamID() .. "]")
	pl:SetTeam(TEAM_UNASSIGNED)
	pl:SetPlayerClass("Spectator")
	pl.m_bFirstSpawn = true

	-- Bots get auto-teamed immediately in PlayerSpawn, skip the delay
	if pl:IsBot() then return end

	-- Auto-join to Victims after a short delay (lets client convars replicate),
	-- then sync the infection HUD state. These used to be two independent timers
	-- (2s and 3s) with no ordering guarantee between them; folding the HUD sync into
	-- the tail of the join means it can never land before the player has a team.
	-- Skip the join if they explicitly chose spectator via bear_spectate cvar.
	timer.Simple(3, function()
		if not IsValid(pl) then return end
		if pl:Team() ~= TEAM_UNASSIGNED then return end -- already picked a team

		if pl:GetInfoNum("bear_spectate", 0) == 1 then
			pl:SetTeam(TEAM_SPECTATOR)
			COREFW:Dbg("TEAM", "Auto-spectate (cvar): " .. pl:Nick())
		else
			self:PlayerJoinTeam(pl, TEAM_HIDE)
			COREFW:Dbg("TEAM", "Auto-join Victims: " .. pl:Nick())
		end

		-- Sync round state to late-joiners so their HUD is correct
		if SeekerChosen then
			net.Start("HAS_SeekerState") net.WriteBool(true) net.Send(pl)
			COREFW:Dbg("INFECT", "Synced seeker state to late-joiner: " .. pl:Nick())
		end
	end)
end

function GM:PlayerSpawn(pl)
	COREFW:Dbg("SPAWN", "PlayerSpawn: " .. pl:Nick() .. " team=" .. pl:Team() .. " class=" .. pl:GetPlayerClassName() .. " first=" .. tostring(pl.m_bFirstSpawn))
	if pl.m_bFirstSpawn then
		pl.m_bFirstSpawn = nil

		if pl:IsBot() then
			self:AutoTeam(pl)
		else
			pl:StripWeapons()
			self:PlayerSpawnAsSpectator(pl)
			if #player.GetAll() > 1 then
				pl:Spectate(OBS_MODE_CHASE)
				pl:SpectateEntity(table.Random(player.GetAll()))
			end
		end
		return
	end

	pl:CheckPlayerClassOnSpawn()

	if self.TeamBased and (pl:Team() == TEAM_SPECTATOR or pl:Team() == TEAM_UNASSIGNED) then
		self:PlayerSpawnAsSpectator(pl)
		return
	end

	pl:UnSpectate()

	-- Nobody dies in this gamemode. Being caught is a team change in place (PLAYER:Caught),
	-- so the only things that could kill a player are the map and themselves -- and a hider
	-- dying to a ledge is a round they lost to geometry rather than to a seeker.
	--
	-- God mode rather than a damage hook because it is the one switch that covers every
	-- source at once, including the ones a hook cannot see. Where a hazard SHOULD still
	-- count, it goes through Kill() (see the trigger_hurt handling in sv_map_cleanup),
	-- which bypasses this deliberately.
	pl:GodEnable()

	hook.Call("PlayerLoadout", self, pl)
	hook.Call("PlayerSetModel", self, pl)
	pl:SetupHands()
	-- Collision group is no longer forced here. It is set by ApplyCollisionRules, which
	-- OnSpawn calls below — doing it here as well meant this ran BEFORE the teammate
	-- exemption was configured and silently disabled it.
	pl:OnSpawn()

	-- Last: the player is finished, so the shop puts their items on top now, once, rather
	-- than a second later on a timer that raced the above. pointshop.lua sets readySignal,
	-- which is what tells the shop to wait for this.
	if PS and PS.PlayerReady then PS:PlayerReady(pl) end
end

function GM:PlayerSpawnAsSpectator(pl)
	pl:StripWeapons()

	-- Turned off here rather than left to the class flag. PLAYER:OnSpawn is what reads
	-- DrawViewModel off the player class, and it only runs on the playing path further down
	-- PlayerSpawn — both spectator branches return before reaching it. So a spectator kept
	-- whatever the flag was last set to, which is true, and the arms drew and played their
	-- idle-in animation on map load before anyone had a team.
	pl:DrawViewModel(false)

	pl:Spectate(OBS_MODE_ROAMING)
end

function GM:PlayerLoadout(pl)
	pl:CheckPlayerClassOnSpawn()
	pl:OnLoadout()

	-- Both teams get the same thing: has_hands and nothing else.
	--
	-- The infection round this descends from armed its victims with an SMG and a shotgun,
	-- because it was a horde fight. Hide and Seek is not a fight: a hider who can shoot back
	-- does not hide, and the whole round collapses into a deathmatch that happens to start
	-- with everyone in a cupboard.
	--
	-- has_hands rather than ps_empty_hands, because the tag lives in the SWEP now. Both are
	-- invisible in hand, so nothing about the silhouette changes -- which matters when the
	-- outline is the only thing telling the teams apart. ps_empty_hands stays a shop item;
	-- a player holding one simply cannot tag, the same trade the reference gamemode makes.
	pl:StripWeapons()
	pl:StripAmmo()
	pl:Give("has_hands")
	pl:SelectWeapon("has_hands")
end

function GM:PlayerSetModel(pl)
	pl:OnPlayerModel()
end

function GM:PlayerSetHandsModel(ply, ent)
	local simple = player_manager.TranslateToPlayerModelName(ply:GetModel())
	local info   = player_manager.TranslatePlayerHands(simple)
	if info then
		ent:SetModel(info.model)
		ent:SetSkin(info.skin)
		ent:SetBodyGroups(info.body)
	end
end

function GM:PlayerDeathThink(ply)
	local t = ply:Team()

	-- The conversion branch that used to live here is gone. It caught a dead hider,
	-- flipped them to the seeker team, respawned them and teleported them back to where
	-- they fell -- the whole catch mechanic, expressed as a death. PLAYER:Caught does it
	-- directly now and nobody dies, so this hook never sees a catch.
	--
	-- Death is still possible even with god mode on, because Kill() bypasses it: a map
	-- hazard that is meant to count, an admin slay, a console `kill`.
	--
	-- A dead HIDER has to leave the hider team, whatever killed them. Round end is "nobody
	-- is hiding", counted over living players on TEAM_HIDE -- so a hider who is dead and
	-- still on that team is counted as neither hiding nor found, and the round runs to the
	-- clock with no way to finish it. They convert, which is also the fairer reading: the
	-- map found you.
	if t == TEAM_HIDE and self:InRound() and SeekerChosen then
		COREFW:Dbg("ROUND", "Died rather than caught: " .. ply:Nick() .. " -> seeker")
		ply:SetTeam(TEAM_SEEK)
		ply:Spawn()
		self:CheckPlayerDeathRoundEnd()
		return
	end

	if t == TEAM_SEEK and self:InRound() then
		ply:Spawn(); return
	end

	-- Intermission: a dead seeker goes back to the hider team for the next round.
	if t == TEAM_SEEK and not self:InRound() and SeekerChosen then
		ply:SetTeam(TEAM_HIDE)
	end

	ply.DeathTime = ply.DeathTime or CurTime()
	if self.DeathLingerTime > 0 and CurTime() - ply.DeathTime > self.DeathLingerTime then
		local mode = ply:GetObserverMode()
		if mode == OBS_MODE_FREEZECAM or mode == OBS_MODE_DEATHCAM then
			self:BecomeObserver(ply)
		end
	end
end

function GM:PostPlayerDeath(ply)
	if self.BaseClass and self.BaseClass.PostPlayerDeath then
		self.BaseClass:PostPlayerDeath(ply)
	end
	if ply:GetObserverMode() == OBS_MODE_NONE then
		ply:Spectate(OBS_MODE_DEATHCAM)
	end
	ply:OnDeath()
end

function GM:DoPlayerDeath(ply, attacker, dmg)
	COREFW:Dbg("DEATH", ply:Nick() .. " killed by " .. (IsValid(attacker) and attacker:GetClass() or "unknown") .. " team=" .. ply:Team())

	-- Store death position for infection respawn-at-death
	ply._InfectDeathPos = ply:GetPos()

	ply:CallClassFunction("OnDeath", attacker, dmg)
	ply:CreateRagdoll()
	ply:AddDeaths(1)

	if IsValid(attacker) and attacker:IsPlayer() then
		if attacker == ply then
			if self.TakeFragOnSuicide then
				attacker:AddFrags(-1)
				if self.TeamBased and self.AddFragsToTeamScore then team.AddScore(attacker:Team(), -1) end
			end
		else
			attacker:AddFrags(1)
			if self.TeamBased and self.AddFragsToTeamScore then team.AddScore(attacker:Team(), 1) end
		end
	end

	-- The survival payout and the last-hider check used to live here, because being caught
	-- WAS a death. They moved to PLAYER:Caught with the mechanic. What reaches this function
	-- now is a genuine death -- a map hazard, or an admin slay -- which is rare enough that
	-- the round check below handles it rather than a branch of its own.
	if SeekerChosen and ply:Team() == TEAM_HIDE then
		ply._HiddenSince = nil
		self:CheckLastHider(ply)
	end

	if self.EnableFreezeCam and IsValid(attacker) and attacker ~= ply then
		ply:SpectateEntity(attacker)
		ply:Spectate(OBS_MODE_FREEZECAM)
	end
end

-- Falling hurts, without doing damage.
--
-- Ported whole from light_hide_and_seek. Nobody in this gamemode takes damage -- everyone
-- is in god mode and being caught is a team change -- so a fall cannot cost health. What it
-- costs instead is mobility: a hard landing drops your jump power for a few seconds, and a
-- very hard one takes a bite out of your stamina.
--
-- That is why it is part of the flow rather than flavour. A hider who throws themselves off
-- a gantry to break line of sight arrives slower and cannot jump their way out of the next
-- corner, so height becomes a decision instead of a free escape. It works on seekers the
-- same way, which keeps a chase honest.
--
-- The gendered voice lines from the reference are not ported: it picks a male or female
-- pain sound from a per-player cvar, and this gamemode has one shared model.
local FALL_HURT   = 600   -- below this, a landing costs nothing
local FALL_WINDED = 650   -- above this, it costs stamina as well
local FALL_JUMP   = 85    -- jump power while limping

function GM:GetFallDamage(ply, speed)
	-- Not during the hiding window: the seeker is blind and stationary, and hiders dropping
	-- into position should not be limping before anyone is even looking for them.
	if not self:InRound() or HAS.SeekerBlind() then return 0 end
	if speed < FALL_HURT then return 0 end

	-- How long the limp lasts, scaled by how far they fell.
	local time = math.Round(speed / 666, 1)

	ply:EmitSound("player/pl_fleshbreak.wav")
	ply:ViewPunch(Angle(0, math.random(-speed / 45, speed / 45), 0))

	ply:SetJumpPower(FALL_JUMP)
	timer.Create("HAS_FallRestore_" .. ply:EntIndex(), time, 1, function()
		if not IsValid(ply) or ply:Team() == TEAM_SPECTATOR then return end
		-- Back to the live value, not the config one. Jump power is owner-tunable at
		-- runtime, so reading HASCFG here would quietly undo a change made in the panel
		-- every time somebody landed badly.
		ply:SetJumpPower(PS.Movement and PS.Movement.Get("JumpPower") or HASCFG.JumpPower)
	end)

	-- Either way the landing interrupts stamina regen; a bad enough one also spends it.
	ply._StaminaNextRegen = CurTime() + 2

	if speed >= FALL_WINDED then
		ply:EmitSound("physics/cardboard/cardboard_box_strain1.wav")
		ply.BurgerStamina = math.max((ply.BurgerStamina or 0) - time * 20, 0)
	end

	hook.Run("HASPlayerFallDamage", ply, speed)

	-- Zero damage returned deliberately. God mode would eat it anyway, and returning a
	-- number here would make this look like it still deals damage to anyone reading it.
	return 0
end

function GM:PlayerShouldTakeDamage(ply, attacker)
	if self.NoPlayerSelfDamage and IsValid(attacker) and ply == attacker then return false end
	if self.NoPlayerDamage then return false end
	if self.NoPlayerTeamDamage and IsValid(attacker) and attacker.Team and ply:Team() == attacker:Team() and ply ~= attacker then return false end
	if IsValid(attacker) and attacker:IsPlayer() and self.NoPlayerPlayerDamage then return false end
	if IsValid(attacker) and not attacker:IsPlayer() and self.NoNonPlayerPlayerDamage then return false end
	return true
end

function GM:CanPlayerSuicide(ply)
	if ply:Team() == TEAM_UNASSIGNED or ply:Team() == TEAM_SPECTATOR then return false end

	-- The old guard stopping bears killing themselves out of a normal round is gone with
	-- the mode. It existed because normal-round bears did not respawn, so a suicide removed
	-- the last bear and handed the win to the victims. Seekers respawn on death in every
	-- round now, so there is nothing to protect against.

	return not self.NoPlayerSuicide
end

function GM:PlayerSwitchFlashlight(ply, on)
	if ply:Team() == TEAM_SPECTATOR or ply:Team() == TEAM_UNASSIGNED or ply:Team() == TEAM_CONNECTING then
		return not on
	end
	return ply:CanUseFlashlight()
end

-- ============================================================================
-- TEAM MANAGEMENT
-- ============================================================================

function GM:AutoTeam(pl)
	COREFW:Dbg("TEAM", "AutoTeam: " .. pl:Nick() .. " bot=" .. tostring(pl:IsBot()))
	if not self.AllowAutoTeam or not self.TeamBased then return end

	-- Reject mid-round team changes for anyone already playing. PlayerJoinTeam kills
	-- the player on the way out, so without this a bear can type "autoteam" (or
	-- "changeteam", which forwards to it) in console to kill themselves off the bear
	-- team — ending a normal round outright, since bears don't respawn there.
	-- Joining is still allowed for UNASSIGNED/CONNECTING players and between rounds.
	if self:InRound() and (pl:Team() == TEAM_SEEK or pl:Team() == TEAM_HIDE) then
		COREFW:Dbg("TEAM", "AutoTeam denied mid-round for " .. pl:Nick() .. " (team " .. pl:Team() .. ")")
		pl:ChatPrint("You can't switch teams during a round.")
		return
	end

	-- Bots always go to victims (they don't have client cvars)
	if pl:IsBot() then
		self:PlayerJoinTeam(pl, TEAM_HIDE)
		return
	end

	-- Respect bear_spectate cvar — if player chose spectate, put them there
	if pl:GetInfoNum("bear_spectate", 0) == 1 then
		self:PlayerJoinTeam(pl, TEAM_SPECTATOR)
	else
		self:PlayerJoinTeam(pl, TEAM_HIDE)
	end
end

concommand.Add("autoteam", function(pl) hook.Call("AutoTeam", GAMEMODE, pl) end)

function GM:PlayerJoinTeam(ply, teamid)
	local old = ply:Team()
	COREFW:Dbg("TEAM", "PlayerJoinTeam: " .. ply:Nick() .. " old=" .. old .. " new=" .. teamid)

	if ply:Alive() then
		if old == TEAM_SPECTATOR or (old == TEAM_UNASSIGNED and self.TeamBased) then
			ply:KillSilent()
		else
			ply:Kill()
		end
	end

	ply:SetTeam(teamid)
	ply.LastTeamSwitch = RealTime()

	local classes = team.GetClass(teamid)
	if classes and #classes > 1 then
		self:PlayerRequestClass(ply, math.random(1, #classes))
	elseif not classes or #classes == 0 then
		ply:SetPlayerClass("Default")
	elseif classes and #classes == 1 then
		self:PlayerRequestClass(ply, 1)
	end

	gamemode.Call("OnPlayerChangedTeam", ply, old, teamid)
end

function GM:OnPlayerChangedTeam(ply, old, new)
	if new == TEAM_SPECTATOR then
		local pos = ply:EyePos()
		ply:Spawn()
		ply:SetPos(pos)
	elseif old == TEAM_SPECTATOR and not self.NoAutomaticSpawning then
		ply:Spawn()
	end

	net.Start("HAS_TeamChange")
		net.WriteEntity(ply)
		net.WriteUInt(old, 16)
		net.WriteUInt(new, 16)
	net.Broadcast()
end

function GM:PlayerRequestTeam(ply, teamid)
	if not self.TeamBased and self.AllowSpectating then
		if teamid == TEAM_SPECTATOR then self:StartSpectating(ply)
		else self:EndSpectating(ply) end
		return
	end
	if self:PlayerCanJoinTeam(ply, teamid) then
		self:PlayerJoinTeam(ply, teamid)
	end
end

function GM:PlayerRequestClass(ply, class, quiet)
	local classes = team.GetClass(ply:Team())
	if not classes then return end
	local req = classes[class]
	if not req then return end

	if ply:Alive() then
		if ply.m_SpawnAsClass == req then return end
		ply.m_SpawnAsClass = req
		if not quiet then
			ply:ChatPrint("Class changes to '" .. player_class.GetClassName(req) .. "' on respawn")
		end
	else
		ply:SetPlayerClass(req)
		ply.m_SpawnAsClass = nil
	end
end

function GM:StartSpectating(ply)
	ply:StripWeapons()
	self:PlayerJoinTeam(ply, TEAM_SPECTATOR)
	self:BecomeObserver(ply)
end

function GM:EndSpectating(ply)
	self:PlayerJoinTeam(ply, TEAM_UNASSIGNED)
	ply:KillSilent()
end

function GM:PlayerDisconnected(ply)
	HAS.Announce("player_left", ply:Name())

	-- No seeker replacement on disconnect. Bear Hunt refilled the bear slot because bears
	-- were a fixed draw made before the round: lose one and the round could be left with
	-- nobody hunting. Here the seekers are ex-hiders, so pulling a replacement out of the
	-- hider pool would drain the people the round is waiting on, one disconnect at a time.
	-- If the last seeker leaves, the round simply runs to the clock and the hiders win.

	-- FIX: ReconnectedPlayers was never consumed anywhere — removed dead code accumulation
	-- (was: table.insert(self.ReconnectedPlayers, ply:UniqueID()))
end

function GM:IsSpawnpointSuitable(ply, sp, bForce)
	if ply:Team() == TEAM_SPECTATOR or ply:Team() == TEAM_UNASSIGNED then return true end
	-- NOTE: renamed from "ents" to avoid shadowing the global ents library
	local nearby = ents.FindInBox(sp:GetPos() + Vector(-16,-16,0), sp:GetPos() + Vector(16,16,72))
	local blockers = 0
	for _, v in ipairs(nearby) do
		if IsValid(v) and v:GetClass() == "player" and v:Alive() then blockers = blockers + 1 end
	end
	return blockers == 0
end

-- ============================================================================
-- END OF GAME
-- ============================================================================

function GM:EndOfGame(bVote)
	if self.IsEndOfGame then return end
	self.IsEndOfGame = true
	SetGlobalBool("IsEndOfGame", true)

	for _, v in pairs(player.GetAll()) do
		v:Freeze(true)
		v:ConCommand("+showscores")
	end

	if bVote then
		timer.Simple(self.VotingDelay, function()
			if MapVote and MapVote.Start then pcall(function() MapVote:Start() end) end
		end)
	end
end

-- ============================================================================
-- ADMIN COMMANDS
-- ============================================================================

-- Admin commands migrated to ULX (see ulx/modules/sh/bear_hunt.lua)
-- Old chat command handler removed - now handled by ULX system

-- Server-side optimisation.
--
-- The RunConsoleCommand("fretta_voting", "0") that used to lead this block is gone. This
-- gamemode has not been built on Fretta for a long time and Fretta is not installed, so the
-- convar does not exist and the engine answered every boot with `Unknown command`. It was
-- disabling a vote system that was not there.
hook.Remove("PlayerTick", "TickWidgets")
if widgets then widgets.PlayerTick = function() end end
timer.Remove("CheckHookTimes")
