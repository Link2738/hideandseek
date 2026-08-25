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
include("sv_infection.lua")    -- infection state globals + alpha/LMS/Second Wind logic
include("sv_spectator.lua")    -- spectator system + BearSpectatorFix hook
include("sv_deathnotice.lua")  -- GM:PlayerDeath net death notices
include("sv_abilities.lua")    -- bear Leap + Roar abilities
include("sv_weapons.lua")      -- weapon pickup rules + whitelist
include("sv_commands.lua")     -- ULX admin commands

COREFW:Dbg("INIT", "init.lua loaded, setting up network strings")

-- ============================================================================
-- NETWORK STRINGS
-- ============================================================================

util.AddNetworkString("fretta_teamchange")
util.AddNetworkString("RoundAddedTime")
util.AddNetworkString("InfectionClientHud")
util.AddNetworkString("InfectionConvert")
util.AddNetworkString("InfectionLMS")
util.AddNetworkString("InfectionSecondWind")
util.AddNetworkString("BearRoarReveal")
util.AddNetworkString("PlayerKilledByPlayer")
util.AddNetworkString("PlayerKilledSelf")
util.AddNetworkString("PlayerKilled")

-- ============================================================================
-- SERVER CONVARS
-- ============================================================================

CreateConVar("bear_require_minplayers", "1", FCVAR_ARCHIVE, "Require minimum players to start rounds")
CreateConVar("bear_min_players", "2", FCVAR_ARCHIVE, "Minimum non-spectator players required")

-- Infection system lives in sv_infection.lua (included at the top of this file).
-- It owns the infection state globals (Infection, LMSTriggered, SecondWindActive, ...)
-- which the round/player lifecycle hooks below read and write.

-- ============================================================================
-- BEAR HELPERS
-- ============================================================================

function Bear.IsBigMap()
	local map = game.GetMap()
	for _, v in ipairs(BearCFG.BigMaps) do
		if map == v then return true end
	end
	return false
end

function Bear.ChooseBears(num)
	local victs = team.GetPlayers(TEAM_VICTIMS)
	
	-- Filter out any invalid/disconnected players
	local validVicts = {}
	for _, v in ipairs(victs) do
		if IsValid(v) and v:IsPlayer() then
			table.insert(validVicts, v)
		end
	end
	
	if #validVicts == 0 then
		COREFW:Dbg("BEAR", "ChooseBears: No valid victims available!")
		return
	end
	
	for i = 1, num do
		if #validVicts == 0 then break end
		
		local pick = COREFW:tblRandom(validVicts, "BearChoose")
		if pick and IsValid(pick) then
			pick:SetTeam(TEAM_BEAR)
			pick:SetModel(BearCFG.BearModel)  -- override any victim PS model immediately
			table.RemoveByValue(validVicts, pick)
			COREFW:Dbg("BEAR", "Chose bear #" .. i .. ": " .. pick:Nick())
		end
	end
end

-- Model fix (ensure correct models at all times)
-- Runs on a 0.5s timer instead of Think (every frame) for performance.
-- Respects PointShop-equipped playermodels (_PS_ActivePlayerModel flag)
-- FIX: Skip iteration entirely when not in a round — saves 64 string compares/sec between rounds.
timer.Create("ModelFix", 0.5, 0, function()
	if not GAMEMODE:InRound() then return end
	for _, ply in ipairs(player.GetAll()) do
		if ply:Team() == TEAM_VICTIMS and ply:GetModel() ~= BearCFG.VictimModel then
			-- Symmetric with the bear branch below: anything that is not the team model and
			-- is not a PointShop model the player actually has equipped gets corrected.
			--
			-- This used to test only for the bear model specifically, so team-disguise was
			-- caught but any OTHER wrong model was left alone indefinitely — which is what a
			-- stale holster restore leaves behind.
			if not ply._PS_ActivePlayerModel or ply:GetModel() ~= ply._PS_ActivePlayerModel then
				ply:SetModel(BearCFG.VictimModel)
			end
		elseif (ply:Team() == TEAM_BEAR) and ply:GetModel() ~= BearCFG.BearModel then
			-- Bears keep their PointShop-equipped playermodel if they equipped it while already a bear.
			-- A victim's carried PS model gets overridden immediately in ChooseBears/PlayerDisconnected,
			-- so _PS_ActivePlayerModel here only reflects intentional bear-team equips.
			if not ply._PS_ActivePlayerModel or ply:GetModel() ~= ply._PS_ActivePlayerModel then
				ply:SetModel(BearCFG.BearModel)
				-- SetModel resets model scale to 1, so restore the alpha's size.
				ply:ApplyAlphaScale(true)
			end
		end
	end
end)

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
	SetGlobalString("RRText", tostring(txt))
end

function GM:SetRoundResult(i, txt)
	SetGlobalInt("RoundResult", i)
	SetGlobalString("RRText", tostring(txt))
end

function GM:ClearRoundResult()
	SetGlobalEntity("RoundWinner", NULL)
	SetGlobalInt("RoundResult", 0)
	SetGlobalString("RRText", "")
end

function GM:SetInRound(b)
	SetGlobalBool("InRound", b)
end

function GM:GetRoundTime(iNum)
	return self.RoundLength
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
	if BearCFG.RoundLimit > 0 and iNum > BearCFG.RoundLimit then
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

	-- Reset infection state for this round
	Infection = false
	InfectionroundActive = false
	LMSTriggered = false

	-- Remove loose weapons
	for _, v in ipairs(ents.FindByClass("weapon_*")) do v:Remove() end

	-- Move everyone to Victims (except human spectators)
	local pool = table.Add(team.GetPlayers(TEAM_BEAR), team.GetPlayers(TEAM_UNASSIGNED))
	table.Add(pool, team.GetPlayers(TEAM_SPECTATOR))

	for _, ply in ipairs(pool) do
		if IsValid(ply) then
			-- Bots always go to victims
			if ply:IsBot() then
				ply:SetTeam(TEAM_VICTIMS)
			elseif ply:GetInfoNum("bear_spectate", 0) == 1 then
				ply:SetTeam(TEAM_SPECTATOR)
			else
				ply:SetTeam(TEAM_VICTIMS)
			end
		end
	end

	-- Pre-roll infection BEFORE choosing bears
	local isInfection = InfectionPreRoll()
	self._InfectionQueued = isInfection

	if isInfection then
		-- INFECTION: No bears chosen — everyone starts as victims
		COREFW:Dbg("ROUND", "Infection round queued - skipping bear selection, all players are victims")
		PrintMessage(HUD_PRINTTALK, "Normal Round")  -- lie to build suspense
		net.Start("InfectionClientHud") net.WriteBool(false) net.Broadcast()
	else
		-- NORMAL: Choose bears as usual
		local bears = 1
		local plys  = #player.GetAll()
		local big   = Bear.IsBigMap()

		if plys > 12 and big then         bears = 3
		elseif (plys > 8 and big) or (plys > 10 and not big) then bears = 2 end

		COREFW:Dbg("ROUND", "Choosing " .. bears .. " bear(s) from " .. plys .. " players, bigmap=" .. tostring(big))
		Bear.ChooseBears(bears)

		for _, p in ipairs(team.GetPlayers(TEAM_BEAR)) do
			COREFW:Dbg("ROUND", "Bear chosen: " .. p:Nick())
		end

		PrintMessage(HUD_PRINTTALK, "Normal Round")
		net.Start("InfectionClientHud") net.WriteBool(false) net.Broadcast()
	end

	UTIL_StripAllPlayers()
	UTIL_SpawnAllPlayers()
	UTIL_FreezeAllPlayers()

	COREFW:Dbg("ROUND", "All players stripped/spawned/frozen")
	Bear.IsBearReleased = false

	hook.Call("OnPreRoundStart", nil, num)
	BroadcastLua("hook.Call('OnPreRoundStart', nil, " .. num .. ")")
end

function GM:OnRoundStart(num)
	COREFW:Dbg("ROUND", "OnRoundStart(" .. num .. ") - unfreezing all")
	UTIL_UnFreezeAllPlayers()

	if self._InfectionQueued then
		-- Infection: schedule the alpha emergence after delay
		self._InfectionPreAlpha = true
		local delay = BearCFG.InfectionAlphaDelay or 12
		COREFW:Dbg("INFECT", "Alpha will emerge from victims in " .. delay .. " seconds...")
		timer.Simple(delay, function()
			if GAMEMODE and GAMEMODE:InRound() then
				GAMEMODE._InfectionPreAlpha = false
				InfectionActivate()
			end
		end)
		self._InfectionQueued = false
	end

	hook.Call("OnRoundStart", nil, num)
	BroadcastLua("hook.Call('OnRoundStart', nil, " .. num .. ")")

	local unlock = math.Clamp(BearCFG.BearStuckTime - (CurTime() - GetGlobalFloat("RoundStartTime", 0)), 0, BearCFG.BearStuckTime)
	if unlock > 2 then
		timer.Simple(unlock + 2, function()
			Bear.IsBearReleased = true
			hook.Call("OnBearReleased")
			BroadcastLua("hook.Call('OnBearReleased')")
		end)
	end
end

function GM:OnRoundEnd(num)
	Bear.IsBearReleased = false  -- explicit false, not nil (prevents nil-comparison edge cases)
	SecondWindActive = false
	SecondWindBaseHP = {}
	self._InfectionQueued = false
	self._InfectionPreAlpha = false
	timer.Remove("InfectionSecondWindCheck")
	timer.Remove("InfectionSecondWindRegen")
	timer.Remove("LMSRegen")
	-- Clear per-round player state. IsAlpha previously leaked across rounds — a past
	-- alpha kept the flag while playing as a victim, and the client halo has no team
	-- gate, so they rendered with the bear aura.
	-- Any collision override a special round set is dropped here, before the per-player
	-- clear below, so the re-apply in that loop lands on the restored default rather than
	-- on the round's override. A round ending early or erroring partway cannot leak it.
	Bear.ForcePlayerCollision = nil

	for _, p in ipairs(player.GetAll()) do
		p:SetNWBool("IsLMS", false)
		p:SetNWBool("IsAlpha", false)
		p._IsAlpha = false
		p._AlphaHasKilled = false
		p:SetModelScale(1, 0)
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
		if ply:Team() == TEAM_VICTIMS and ply:Alive() then
			local pts = 100
			-- Infection survivor rewards
			if Infection then
				local survived = ply._InfectionSurviveStart and (CurTime() - ply._InfectionSurviveStart) or 0
				local timePts = math.floor(survived * (BearCFG.SurvivorPointsPerSec or 1))
				local killPts = (ply._InfectionKills or 0) * (BearCFG.SurvivorKillPoints or 25)
				local fullBonus = BearCFG.SurvivorFullRoundBonus or 300
				if LMSTriggered then
					pts = pts + (BearCFG.InfectionLMSBonus or 200)
				end
				pts = pts + timePts + killPts + fullBonus
			end
			if ply.PS_GivePoints then
				ply:PS_GivePoints(pts)
				ply:PS_Notify("You survived" .. (Infection and " the infection" or "") .. "! +" .. pts .. " points")
			end
		end
	end

	self:RoundEndWithResult(TEAM_VICTIMS, BearLang.VictimsWin)
	timer.Simple(1, killall)
end

function GM:CheckPlayerDeathRoundEnd()
	if not self:InRound() then return end

	-- Don't check during infection pre-alpha phase (everyone is victims, no bears yet)
	if self._InfectionPreAlpha then return end

	local Teams = self:GetTeamAliveCounts()
	local Count = table.Count(Teams)
	local first = table.GetFirstKey(Teams)
	COREFW:Dbg("ROUND", "CheckPlayerDeathRoundEnd: aliveTeams=" .. Count .. " infection=" .. tostring(Infection))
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

	-- INFECTION ROUND: only ends when ALL victims are dead (or timer)
	if Infection then
		local victimsAlive = Teams[TEAM_VICTIMS] or 0

		-- LMS check using the already-accurate alive counts
		if victimsAlive == 1 and not LMSTriggered then
			COREFW:Dbg("LMS", "[CheckPlayerDeathRoundEnd] victimsAlive=1, triggering LMS!")
			self:CheckLastManStanding()
		end

		if victimsAlive == 0 then
			-- All victims converted/dead - bears win
			SafeEnd(TEAM_BEAR, BearLang.BearWin .. " (Total Infection!)")
			for _, p in pairs(player.GetAll()) do
				if (p:Team() == TEAM_BEAR) and p.PS_GivePoints then
					p:PS_GivePoints(200); p:PS_Notify("Total infection! +200 points")
				end
			end
			timer.Simple(1, killall)
		end
		-- Bears dying does NOT end the round during infection
		return
	end

	-- NORMAL ROUND LOGIC
	if Count == 0 then
		SafeEnd(TEAM_VICTIMS, BearLang.DrawRnd)
		return
	end

	if Count == 1 then
		if first == TEAM_VICTIMS then
			SafeEnd(first, BearLang.VictimsWin)
			for _, p in pairs(player.GetAll()) do
				if p:Team() == TEAM_VICTIMS and p:Alive() and p.PS_GivePoints then
					p:PS_GivePoints(50); p:PS_Notify("Victims win! +50 points")
				end
			end
		else
			SafeEnd(first, BearLang.BearWin)
			for _, p in pairs(player.GetAll()) do
				if (p:Team() == TEAM_BEAR) and p:Alive() and p.PS_GivePoints then
					p:PS_GivePoints(150); p:PS_Notify("Bear wins! +150 points")
				end
			end
		end
		timer.Simple(1, killall)
		return
	end

	-- The old Count == 2 "Total domination" branch is gone. It only triggered when
	-- BEAR and INFTBEAR were two separate alive-team keys with no victims left; with
	-- one bear team that state is just Count == 1 with first ~= TEAM_VICTIMS, which
	-- the branch above already handles.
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

	-- FIX: Cache player.GetAll() once per tick (was allocating a new table every tick)
	local plys = player.GetAll()

	-- Build the living-victim list once per tick and hand it to the class Think.
	-- The Bear class used to call team.GetPlayers(TEAM_VICTIMS) itself, which meant one
	-- table allocation and a full scan *per bear* — during a late infection round with
	-- 28 bears that was ~28 allocations and 100+ distance checks every tick.
	--
	-- Gated on the same condition the consumer uses. CLASS:Think bails immediately unless
	-- Bear.IsBearReleased is set, which covers every pre-release tick of every round — the
	-- list was being built and trimmed for a reader that had already returned.
	local liveVictims = Bear._VictimScratch or {}
	Bear._VictimScratch = liveVictims

	if Bear.IsBearReleased then
		local n = 0
		for i = 1, #plys do
			local p = plys[i]
			if p:Team() == TEAM_VICTIMS and p:Alive() then
				n = n + 1
				liveVictims[n] = p
			end
		end
		for i = n + 1, #liveVictims do liveVictims[i] = nil end

		-- Dispatched to bears only. CLASS:Think is an empty function for Victims
		-- (player_class/victims.lua) and absent for Spectator, so every non-bear player was
		-- paying a CallClassFunction lookup and call per tick to reach a no-op.
		for i = 1, #plys do
			local p = plys[i]
			if p:Team() == TEAM_BEAR then
				p:CallClassFunction("Think", liveVictims)
			end
		end
	elseif liveVictims[1] ~= nil then
		-- Released flag just cleared (round end). Drop the stale references rather than
		-- pinning those player entities until the next round populates the list.
		for i = 1, #liveVictims do liveVictims[i] = nil end
	end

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
-- Sets the runtime override rather than BearCFG, deliberately: BearCFG is static config, so
-- writing to it from a round would persist past that round and quietly become the new
-- default. Bear.ForcePlayerCollision is cleared in OnRoundEnd, so a round that turns this
-- on cannot leak it into the next one even if it ends early or errors partway through.
--
--   Bear.SetPlayerCollision(true)   -- during the round
--   Bear.SetPlayerCollision(nil)    -- back to whatever BearCFG says
function Bear.SetPlayerCollision(enabled)
	Bear.ForcePlayerCollision = enabled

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
			self:PlayerJoinTeam(pl, TEAM_VICTIMS)
			COREFW:Dbg("TEAM", "Auto-join Victims: " .. pl:Nick())
		end

		-- Sync infection state to late-joiners so their HUD is correct
		if Infection then
			net.Start("InfectionClientHud") net.WriteBool(true) net.Send(pl)
			COREFW:Dbg("INFECT", "Synced infection state to late-joiner: " .. pl:Nick())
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
	hook.Call("PlayerLoadout", self, pl)
	hook.Call("PlayerSetModel", self, pl)
	pl:SetupHands()
	-- Collision group is no longer forced here. It is set by ApplyCollisionRules, which
	-- OnSpawn calls below — doing it here as well meant this ran BEFORE the teammate
	-- exemption was configured and silently disabled it.
	pl:OnSpawn()

	-- Apply Second Wind speed boost to bears spawning mid-second-wind
	if SecondWindActive and (pl:Team() == TEAM_BEAR) then
		local boost = BearCFG.SecondWindSpeedBoost or 50
		pl:SetRunSpeed(pl:GetRunSpeed() + boost)
		SecondWindBaseHP[pl:SteamID()] = pl:GetMaxHealth()
	end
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

	-- Bears/infected NEVER get weapons — strip as safety net
	if pl:Team() == TEAM_BEAR then
		pl:StripWeapons()
		pl:StripAmmo()
		pl:Give("ps_empty_hands")
		return
	end

	-- Normal rounds: victims get NO weapons (catch-only gamemode)
	if not Infection then
		pl:StripWeapons()
		pl:StripAmmo()
		pl:Give("ps_empty_hands")
		return
	end

	-- Infection round: give victims guns to fight back (delayed to avoid strip race)
	if pl:Team() == TEAM_VICTIMS then
		pl:StripWeapons()
		pl:StripAmmo()
		pl:Give("ps_empty_hands")
		timer.Simple(2, function()
			if not IsValid(pl) then return end
			if pl:Team() ~= TEAM_VICTIMS then return end
			if not pl:Alive() then return end
			pl:Give("weapon_smg1")
			pl:Give("weapon_shotgun")
			pl:GiveAmmo(BearCFG.InfectionSMGAmmo or 120, "SMG1")
			pl:GiveAmmo(BearCFG.InfectionShotgunAmmo or 32, "Buckshot")
			pl:SelectWeapon("weapon_smg1")
			COREFW:Dbg("INFECT", "Gave infection loadout to " .. pl:Nick())
		end)
		return
	end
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

	-- Infection respawning: victim -> infected bear at death location
	if t == TEAM_VICTIMS and self:InRound() and Infection then
		COREFW:Dbg("DEATH", "Infection convert: " .. ply:Nick() .. " -> INFTBEAR")

		-- Check LMS BEFORE changing team (exclude this player from count)
		COREFW:Dbg("LMS", "[PlayerDeathThink] calling CheckLastManStanding for convert: " .. ply:Nick() .. " team=" .. ply:Team() .. " alive=" .. tostring(ply:Alive()))
		self:CheckLastManStanding(ply)

		-- Store death position for respawn
		local deathPos = ply._InfectDeathPos

		-- Converts are never alphas. Must be set before Spawn() — the Bear class
		-- reads this in OnSpawn to pick the convert branch.
		ply._IsAlpha = false
		ply:SetTeam(TEAM_BEAR)
		ply:Spawn()

		-- Teleport to death position
		if deathPos then
			timer.Simple(0, function()
				if IsValid(ply) then
					ply:SetPos(deathPos)
				end
			end)
		end

		-- Notify clients for screen effect
		net.Start("InfectionConvert")
			net.WriteEntity(ply)
		net.Broadcast()

		return
	end

	-- Infected bears respawn during infection rounds
	if t == TEAM_BEAR and self:InRound() and Infection then
		ply:Spawn(); return
	end
	-- Post-infection intermission: send dead bears back to victims. Gated on Infection
	-- (still true until OnPreRoundStart clears it) so normal-round bears are untouched,
	-- which was the old TEAM_INFTBEAR-only behaviour.
	if t == TEAM_BEAR and not self:InRound() and Infection then
		ply._IsAlpha = false
		ply:SetTeam(TEAM_VICTIMS)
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

	-- INFECTION: Drop ammo pickup when a bear/infected dies
	if Infection and (ply:Team() == TEAM_BEAR) then
		-- Track kill for attacker's survivor rewards
		if IsValid(attacker) and attacker:IsPlayer() and attacker:Team() == TEAM_VICTIMS then
			attacker._InfectionKills = (attacker._InfectionKills or 0) + 1
		end

		local pos = ply:GetPos() + Vector(0, 0, 10)
		-- SMG ammo box (rare drop)
		local smgChance = BearCFG.InfectionSMGDropChance or 35
		if math.random(1, 100) <= smgChance then
			local smgAmmo = ents.Create("item_ammo_smg1")
			if IsValid(smgAmmo) then
				smgAmmo:SetPos(pos + Vector(math.random(-20, 20), math.random(-20, 20), 0))
				smgAmmo:Spawn()
				smgAmmo:Activate()
				timer.Simple(30, function() if IsValid(smgAmmo) then smgAmmo:Remove() end end)
			end
			COREFW:Dbg("INFECT", "SMG ammo dropped from " .. ply:Nick() .. "'s death")
		else
			COREFW:Dbg("INFECT", "No SMG ammo drop (roll failed) from " .. ply:Nick())
		end
		-- Shotgun ammo box (always drops)
		local sgAmmo = ents.Create("item_box_buckshot")
		if IsValid(sgAmmo) then
			sgAmmo:SetPos(pos + Vector(math.random(-20, 20), math.random(-20, 20), 0))
			sgAmmo:Spawn()
			sgAmmo:Activate()
			timer.Simple(30, function() if IsValid(sgAmmo) then sgAmmo:Remove() end end)
		end
		COREFW:Dbg("INFECT", "Shotgun ammo dropped at " .. tostring(pos))
	end

	-- INFECTION: Check Last Man Standing after a victim dies
	if Infection and ply:Team() == TEAM_VICTIMS then
		-- First blood: the alpha drops to normal bear size as soon as the horde starts.
		-- Keyed off any victim dying rather than the alpha landing the blow, so falls,
		-- drowning, traps and suicides all count — the alpha stops being the lone
		-- hunter the moment there is a second bear, however that happened.
		-- The flag persists so the shrink survives the instant respawns during infection.
		for _, p in ipairs(player.GetAll()) do
			if p._IsAlpha and not p._AlphaHasKilled then
				p._AlphaHasKilled = true
				if IsValid(p) then p:ApplyAlphaScale() end
				break
			end
		end

		-- Award partial survival points
		if ply._InfectionSurviveStart and ply.PS_GivePoints then
			local survived = CurTime() - ply._InfectionSurviveStart
			local timePts = math.floor(survived * (BearCFG.SurvivorPointsPerSec or 1))
			local killPts = (ply._InfectionKills or 0) * (BearCFG.SurvivorKillPoints or 25)
			local total = timePts + killPts
			if total > 0 then
				ply:PS_GivePoints(total)
				ply:PS_Notify("Survived " .. math.floor(survived) .. "s (+" .. timePts .. ") + " .. (ply._InfectionKills or 0) .. " kills (+" .. killPts .. ") = +" .. total .. " points")
			end
		end
		ply._InfectionSurviveStart = nil

		-- Immediate check excluding the dying player
		COREFW:Dbg("LMS", "[DoPlayerDeath] calling CheckLastManStanding (immediate) for: " .. ply:Nick() .. " team=" .. ply:Team() .. " alive=" .. tostring(ply:Alive()))
		self:CheckLastManStanding(ply)

		-- Delayed backup check (lets death fully process for edge cases like admin slay)
		timer.Simple(0.3, function()
			if GAMEMODE then
				COREFW:Dbg("LMS", "[DoPlayerDeath] calling CheckLastManStanding (delayed 0.3s backup)")
				GAMEMODE:CheckLastManStanding()
			end
		end)
	end

	if self.EnableFreezeCam and IsValid(attacker) and attacker ~= ply then
		ply:SpectateEntity(attacker)
		ply:Spectate(OBS_MODE_FREEZECAM)
	end
end

function GM:GetFallDamage(ply, speed)
	return self.RealisticFallDamage and speed / 8 or 10
end

-- Infection weapon damage: victims deal extra damage, shotgun has distance falloff
hook.Add("EntityTakeDamage", "InfectionDamageBuff", function(target, dmginfo)
	if not Infection then return end
	local attacker = dmginfo:GetAttacker()
	if not IsValid(attacker) or not attacker:IsPlayer() then return end
	if attacker:Team() ~= TEAM_VICTIMS then return end
	if not IsValid(target) or not target:IsPlayer() then return end
	if target:Team() ~= TEAM_BEAR then return end

	-- Shotgun distance falloff: full damage <=128u, drops to 15% at 1024u+
	local wep = attacker:GetActiveWeapon()
	if IsValid(wep) and wep:GetClass() == "weapon_shotgun" then
		local dist = attacker:GetPos():Distance(target:GetPos())
		local falloff = 1.0
		if dist > 128 then
			falloff = math.Clamp(1.0 - ((dist - 128) / 896), 0.15, 1.0)
		end
		dmginfo:ScaleDamage(falloff)
	end

	local mul = BearCFG.InfectionDamageMul or 2.0
	dmginfo:ScaleDamage(mul)
end)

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

	-- Bears can't suicide out of a normal round. They don't respawn there, so "kill"
	-- removes the last bear and hands the win to the victims. During infection it's
	-- harmless (bears respawn instantly), so it stays allowed.
	if ply:Team() == TEAM_BEAR and self:InRound() and not Infection then
		ply:ChatPrint("Bears can't suicide during a round.")
		return false
	end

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
	if self:InRound() and (pl:Team() == TEAM_BEAR or pl:Team() == TEAM_VICTIMS) then
		COREFW:Dbg("TEAM", "AutoTeam denied mid-round for " .. pl:Nick() .. " (team " .. pl:Team() .. ")")
		pl:ChatPrint("You can't switch teams during a round.")
		return
	end

	-- Bots always go to victims (they don't have client cvars)
	if pl:IsBot() then
		self:PlayerJoinTeam(pl, TEAM_VICTIMS)
		return
	end

	-- Respect bear_spectate cvar — if player chose spectate, put them there
	if pl:GetInfoNum("bear_spectate", 0) == 1 then
		self:PlayerJoinTeam(pl, TEAM_SPECTATOR)
	else
		self:PlayerJoinTeam(pl, TEAM_VICTIMS)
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

	net.Start("fretta_teamchange")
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
	PrintMessage(HUD_PRINTTALK, ply:Name() .. " has left the server.")

	-- Replace bear if they leave mid-round.
	-- Infection rounds are excluded: bears there are converted victims, so replacing
	-- each one that disconnects would drain the victim pool a player at a time.
	if IsValid(ply) and ply:Team() == TEAM_BEAR and not Infection then
		local v = team.GetPlayers(TEAM_VICTIMS) or {}
		if #v > 0 then
			local pick = COREFW:tblRandom(v, "BearChoose")
			if IsValid(pick) then
				pick._IsAlpha = false
				pick:SetTeam(TEAM_BEAR)
				pick:SetModel(BearCFG.BearModel)
				pick:Spawn()
				-- Round is already in progress — skip the stuck timer entirely
				pick:UnLock()
				pick.BearCanCatch = true
				pick:SetCustomCollisionCheck(true)
				PrintMessage(HUD_PRINTTALK, pick:Name() .. " is now Bear!")
			end
		end
	end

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

-- Disable fretta voting, optimize server
RunConsoleCommand("fretta_voting", "0")
hook.Remove("PlayerTick", "TickWidgets")
if widgets then widgets.PlayerTick = function() end end
timer.Remove("CheckHookTimes")
