--[[
	Bear vs. Victims v2 - Shared Component
	A clean standalone gamemode (no Fretta dependency)
	------------------------------------------------------
]]

AddCSLuaFile()

-- ============================================================================
-- CORE FRAMEWORK (COREFW)
-- ============================================================================

COREFW = COREFW or {}
COREFW.loglvl = 4

-- Shared color definitions
color_red    = Color(255, 0, 0)
color_yellow = Color(255, 255, 0)
color_green  = Color(0, 255, 0)
color_blue   = Color(0, 100, 255)
color_pink   = Color(255, 0, 255)

function COREFW:Print(msg, clr)
	clr = clr or color_white
	if type(msg) == "table" then msg = table.concat(msg, " ") end
	if type(msg) ~= "string" or msg == "" then return end
	MsgC(Color(13, 86, 166), "[HAS] ", clr, msg .. "\n")
end

function COREFW:Good(msg)  if self.loglvl >= 3 then self:Print(msg, color_green)  end end
function COREFW:Warn(msg)  if self.loglvl >= 2 then self:Print(msg, color_yellow) end end
function COREFW:Error(msg) if self.loglvl >= 1 then self:Print(msg, color_red)    end end
function COREFW:Dev(msg)   if self.loglvl >= 4 then self:Print(msg, color_pink)   end end

-- ============================================================================
-- DEBUG LOG DUMP
--
-- Everything that goes through COREFW:Dbg is also appended to a file under
-- data/bear_debug/, so a session can be read back after the fact instead of relying on
-- someone having the console open at the right moment. Server and client write
-- separate files (the client's lands in that player's own data folder).
--
-- Writes are buffered and flushed on a timer — file.Append per line would hammer the
-- disk at debug volume.
-- ============================================================================

COREFW.LogDir      = "bear_debug"
COREFW.LogMaxBytes = 8 * 1024 * 1024   -- rotate past this so a long session can't fill the disk

local logBuffer, logBufferLines = {}, 0

function COREFW:LogFileName()
	local realm = SERVER and "sv" or "cl"
	return string.format("%s/%s_%s.txt", self.LogDir, realm, os.date("%Y-%m-%d"))
end

function COREFW:LogFlush()
	if logBufferLines == 0 then return end

	local chunk = table.concat(logBuffer)
	logBuffer, logBufferLines = {}, 0

	if not file.IsDir(self.LogDir, "DATA") then file.CreateDir(self.LogDir) end

	local path = self:LogFileName()

	-- Rotate rather than grow without bound.
	local existing = file.Size(path, "DATA")
	if existing and existing > self.LogMaxBytes then
		file.Write(path .. ".old", file.Read(path, "DATA") or "")
		file.Write(path, "")
	end

	file.Append(path, chunk)
end

function COREFW:LogWrite(line)
	logBuffer[#logBuffer + 1] = os.date("[%H:%M:%S] ") .. line .. "\n"
	logBufferLines = logBufferLines + 1
	-- Flush early if a burst comes through, so a crash doesn't lose the tail.
	if logBufferLines >= 200 then self:LogFlush() end
end

timer.Create("COREFW_LogFlush", 2, 0, function() COREFW:LogFlush() end)

-- Debug print: only fires when HASCFG.Debug is true
-- Tag format: [DBG:SV] or [DBG:CL] + category
function COREFW:Dbg(category, msg)
	if not HASCFG or not HASCFG.Debug then return end
	local realm = SERVER and "SV" or "CL"
	local prefix = "[DBG:" .. realm .. "] "
	local cat = category and ("[" .. category .. "] ") or ""
	MsgC(Color(255, 165, 0), prefix, Color(200, 200, 255), cat, color_white, tostring(msg) .. "\n")
	self:LogWrite(prefix .. cat .. tostring(msg))
end

-- Where is the dump? Run on either realm.
concommand.Add("bear_debug_path", function()
	COREFW:LogFlush()
	local path = COREFW:LogFileName()
	local size = file.Size(path, "DATA") or 0
	MsgC(Color(100, 180, 255), "[HAS] ", color_white,
		string.format("debug dump: garrysmod/data/%s  (%.1f KB)\n", path, size / 1024))
end)

-- Flush on the way out so the tail of a session isn't lost.
hook.Add("ShutDown", "COREFW_LogFlushShutdown", function() COREFW:LogFlush() end)

-- Smart include helper (auto AddCSLuaFile for cl/sh files)
function COREFW:Include(path, dev)
	local is_cl = string.find(path, "cl_")
	local is_sh = string.find(path, "sh_") or string.find(path, "shared.lua")
	local is_sv = string.find(path, "sv_")

	if is_sv and not SERVER then return end
	if SERVER and (is_sh or is_cl) then AddCSLuaFile(path) end
	if (SERVER and not is_cl) or (CLIENT and not is_sv) then
		include(path)
	elseif SERVER and is_cl then
		if dev then self:Dev("AddCSLua " .. path) else self:Good("AddCSLua " .. path) end
	end
end

function COREFW:IncludeDir(dir, dev)
	self:Dev("Including dir " .. dir)
	if string.sub(dir, -1) ~= "/" then dir = dir .. "/" end
	local files = file.Find(dir .. "*.lua", "LUA")
	for _, v in ipairs(files) do
		if dev then self:Dev(v) else self:Good(v) end
		self:Include(dir .. v, dev)
	end
end

-- Random with repeat-prevention
function COREFW:Random(id, high, low)
	low = low or 1
	local r = math.random(low, high)
	if id then
		if type(id) ~= "table" then id = {id} end
		if r == id.prevrandom then r = (r + 1 > high) and low or (r + 1) end
		id.prevrandom = r
	end
	return r
end

function COREFW:tblRandom(tbl, id)
	return tbl[self:Random(id or tbl, #tbl)]
end

-- Find player by partial name / SteamID / index
function COREFW:Findply(data)
	if type(data) == "string" then
		local lower = string.lower(data)
		-- GetAll, not GetHumans: the numeric branch below indexes GetAll, so searching
		-- only humans by name meant bots were findable by index but not by name.
		for _, v in ipairs(player.GetAll()) do
			if string.find(string.lower(v:Nick()), lower, 1, true) then return v end
			if string.find(string.lower(v:SteamID()), lower, 1, true) then return v end
		end
	elseif type(data) == "number" then
		local plys = player.GetAll()
		if IsValid(plys[data]) then return plys[data] end
	end
end

CFW = COREFW -- Alias

-- ============================================================================
-- LOAD CONFIG EARLY (needed by COREFW:Dbg and other functions)
-- ============================================================================
include("sh_config.lua")

-- Client appearance settings, and the Appearance-menu section that edits them.
--
-- Must load before cl_init.lua, which reads HASClientCFG colours at file scope. cl_init
-- includes this file first, so that ordering holds.
--
-- cl_appearance.lua only registers a hook. If the pointshop addon is not installed the hook
-- never fires and the settings simply have no UI — the gamemode does not depend on the shop
-- being there, which is the whole point of going through a hook rather than calling into it.
if CLIENT then
	include("cl_config.lua")
	include("cl_appearance.lua")
end

-- ============================================================================
-- PLAYER CLASS SYSTEM
-- ============================================================================

player_class = player_class or {}
local ClassTables = {}

function player_class.Register(name, tbl)
	COREFW:Dbg("CLASS", "Registered player class: " .. name)
	ClassTables[name] = tbl
	ClassTables[name].m_HasBeenSetup = false
end

function player_class.Get(name)
	if not ClassTables[name] then return {} end
	if not ClassTables[name].m_HasBeenSetup then
		ClassTables[name].m_HasBeenSetup = true
		local base = ClassTables[name].Base
		if base and ClassTables[base] then
			ClassTables[name] = table.Inherit(ClassTables[name], player_class.Get(base))
			ClassTables[name].BaseClass = player_class.Get(base)
		end
	end
	return ClassTables[name]
end

function player_class.GetClassName(name)
	local c = player_class.Get(name)
	return c and c.DisplayName or name
end

-- ============================================================================
-- PLAYER META EXTENSIONS
-- ============================================================================

local meta = FindMetaTable("Player")
if not meta then return end

function meta:SetPlayerClass(name)
	self:SetNWString("Class", name)
end

function meta:GetPlayerClassName()
	return self:GetNWString("Class", "Default")
end

function meta:GetPlayerClass()
	local c = player_class.Get(self:GetPlayerClassName())
	if c and c.DisplayName then return c end

	-- The middle branch here used to be player_class.Get(self:Team()) -- a team NUMBER
	-- handed to a lookup keyed by class NAME. ClassTables[2] has never existed, so it
	-- returned an empty table every time and fell straight through to Default. It read like
	-- a per-team fallback and was nothing of the kind. Inherited from Fretta.
	return player_class.Get("Default")
end

function meta:SetRandomClass()
	local classes = team.GetClass(self:Team())
	if classes then self:SetPlayerClass(table.Random(classes)) end
end

function meta:CheckPlayerClassOnSpawn()
	local classes = team.GetClass(self:Team())
	if self.m_SpawnAsClass then
		self:SetPlayerClass(self.m_SpawnAsClass)
		self.m_SpawnAsClass = nil
	end
	if classes and #classes > 0 and not table.HasValue(classes, self:GetPlayerClassName()) then
		self:SetRandomClass()
	end
	if classes and #classes == 1 then self:SetPlayerClass(classes[1]) end
	if not classes or #classes == 0 then self:SetPlayerClass("Default") end
end

function meta:OnSpawn()
	local C = self:GetPlayerClass()
	if not C then return end

	if C.DuckSpeed          then self:SetDuckSpeed(C.DuckSpeed) end
	if C.WalkSpeed          then self:SetWalkSpeed(C.WalkSpeed) end
	if C.RunSpeed           then self:SetRunSpeed(C.RunSpeed) end
	if C.CrouchedWalkSpeed  then self:SetCrouchedWalkSpeed(C.CrouchedWalkSpeed) end
	if C.JumpPower          then self:SetJumpPower(C.JumpPower) end
	if C.DrawViewModel == false then self:DrawViewModel(false) else self:DrawViewModel(true) end
	if C.CanUseFlashlight ~= nil then self:AllowFlashlight(C.CanUseFlashlight) end
	if C.StartHealth        then self:SetHealth(C.StartHealth) end
	if C.MaxHealth          then self:SetMaxHealth(C.MaxHealth) end
	if C.StartArmor         then self:SetArmor(C.StartArmor) end
	if C.RespawnTime        then self:SetRespawnTime(C.RespawnTime) end
	if C.DropWeaponOnDie ~= nil then self:ShouldDropWeapon(C.DropWeaponOnDie) end
	if C.FullRotation ~= nil then self:SetAllowFullRotation(C.FullRotation) end

	-- Collision and separation come from config, not from per-class fields. The old
	-- TeammateNoCollide / AvoidPlayers class values were removed: they conflicted with the
	-- collision group PlayerSpawn forced, so the teammate exemption never took effect.
	self:ApplyCollisionRules()

	self:CallClassFunction("OnSpawn")
end

-- Applies the player-vs-player collision and separation rules.
--
-- Single owner for both, and callable at any time — not just on spawn — so a mechanic that
-- wants collision temporarily flips the override and re-runs this, rather than poking
-- collision groups directly and fighting whatever set them last.
--
-- Two independent mechanisms, which is why this used to be confusing:
--
--   collision group   whether the hulls block each other. COLLISION_GROUP_WEAPON does not
--                     collide with the PLAYER group, but two WEAPON-group entities still
--                     collide with EACH OTHER — so forcing every player into WEAPON, as
--                     PlayerSpawn did, made everyone collide with everyone while also
--                     bypassing the engine's teammate exemption (which only applies within
--                     COLLISION_GROUP_PLAYER).
--
--   SetAvoidPlayers   not collision at all. An impulse that shoves overlapping players
--                     apart. It was on for both classes, and it pushes even when collision
--                     is fully disabled — the likelier cause of players shoving each other.
-- Player collision is all-or-nothing. Two levels, both global:
--
--   HAS.ForcePlayerCollision   runtime override for a round or mode. nil = not overriding.
--                               Set via HAS.SetPlayerCollision; cleared at round end.
--   HASCFG.PlayerCollision     static default, off.
--
-- Checked with ~= nil rather than truthiness so a round can force collision OFF as
-- explicitly as it can force it on.
function meta:ApplyCollisionRules()
	local collide = HAS and HAS.ForcePlayerCollision
	if collide == nil then collide = HASCFG.PlayerCollision or false end

	if collide then
		-- Everyone solid, teammates included. The only thing that turns collision on is a
		-- round that wants players able to push each other, and exempting teammates from
		-- that would make it work for half the pairs on the map.
		self:SetCollisionGroup(COLLISION_GROUP_PLAYER)
		self:SetNoCollideWithTeammates(false)
	else
		-- Nothing player-shaped blocks anything player-shaped. World and props are
		-- unaffected, so barricades and physics still behave.
		self:SetCollisionGroup(COLLISION_GROUP_WEAPON)
		self:SetNoCollideWithTeammates(true)
	end

	self:SetAvoidPlayers(HASCFG.PlayerPushApart and true or false)
end

function meta:CallClassFunction(name, ...)
	local C = self:GetPlayerClass()
	if C and C[name] then return C[name](C, self, ...) end
end

function meta:OnLoadout()          self:CallClassFunction("Loadout") end
function meta:OnDeath()            end

-- The model of last resort.
--
-- Reached only when nothing else has answered: PS_ResolvePlayerModel runs first and an
-- equipped shop model wins outright, so this is what a player with nothing equipped wears.
--
-- The player class branch is still here because the base gamemode's Default and Spectator
-- classes are entitled to use it. Neither Hider nor Seeker sets PlayerModel, on purpose --
-- a catch swaps the class, so a class-owned model would swap the model on every catch, and
-- looking exactly the same after being caught is the rule the whole gamemode is built on.
--
-- HASCFG.DefaultModel rather than the player's own cl_playermodel: everyone starts the
-- round identical, and picking a body is what the shop is for. Falling through to
-- cl_playermodel would hand a free permanent disguise to anyone who set it in the main
-- menu, which in a game about telling people apart is not a small thing.
function meta:OnPlayerModel()
	local C = self:GetPlayerClass()
	if C and C.PlayerModel then
		local mdl = C.PlayerModel
		if type(mdl) == "table" then mdl = table.Random(mdl) end
		util.PrecacheModel(mdl)
		self:SetModel(mdl)
		return
	end

	local mdl = HASCFG.DefaultModel or "models/player/kleiner.mdl"
	util.PrecacheModel(mdl)
	self:SetModel(mdl)
end

function meta:AllowFlashlight(b)     self.m_bFlashlight = b end
function meta:CanUseFlashlight()     return self.m_bFlashlight == nil or self.m_bFlashlight end
function meta:SetRespawnTime(n)      self.m_iSpawnTime = n end
function meta:GetRespawnTime()       return self.m_iSpawnTime or 0 end
function meta:DisableRespawn()       self.m_bCanRespawn = false end
function meta:EnableRespawn()        self.m_bCanRespawn = true end
function meta:CanRespawn()           return self.m_bCanRespawn == nil or self.m_bCanRespawn end

function meta:IsObserver()
	return self:IsValid() and self:GetObserverMode() > OBS_MODE_NONE
end

function meta:Frags()
	return self:GetDTInt(14)
end

local OldSetFrags = meta.SetFrags
function meta:SetFrags(frags)
	OldSetFrags(self, frags)
	self:SetDTInt(14, frags)
end

function meta:AddFrags(frags)
	self:SetFrags(self:Frags() + frags)
end

-- VIP / Admin helpers
function meta:IsVIPorAdmin()
	for _, g in ipairs(CORE and CORE.VIP_Groups or {}) do
		if self:IsUserGroup(g) then return true end
	end
	for _, g in ipairs(CORE and CORE.ADMIN_Groups or {}) do
		if self:IsUserGroup(g) then return true end
	end
	return false
end

function meta:IsVIP()
	for _, g in ipairs(CORE and CORE.VIP_Groups or {}) do
		if self:IsUserGroup(g) then return true end
	end
	return false
end

function meta:UpdateNameColor()
	-- No color selection in this gamemode
end

-- ============================================================================
-- INCLUDE LANG
-- ============================================================================

include("sh_lang.lua")
include("sh_messages.lua")  -- announcements and the round result banner, worded from the lang files

-- ============================================================================
-- BEAR NAMESPACE
-- ============================================================================

HAS = HAS or {}
HAS.SeekerReleased = false

-- Is the round's seeker currently blind?
--
-- Derived from one networked float rather than a flag pushed over the wire, so server and
-- client cannot disagree about it and a player who joins mid-window gets the right answer
-- for free. The reference gamemode this idea comes from recomputed a boolean every Tick on
-- both realms and had to keep them in step; a deadline needs neither.
--
-- Reads false between rounds because OnRoundEnd zeroes the deadline.
function HAS.SeekerBlind()
	local endTime = GetGlobalFloat("BlindEndTime", 0)
	return endTime > 0 and CurTime() < endTime
end

-- Is a seeker loose and hunting right now?
--
-- Derived, like SeekerBlind, rather than mirrored from a net message. There WAS a mirror --
-- HAS.SeekerChosen, set by the HAS_SeekerState handler -- and it was observed sitting false
-- on a client for a whole round while a seeker was plainly active, which silently hid the
-- survivor counter and froze the round badge. Both read the mirror.
--
-- Rather than chase why one broadcast went astray, the readers now compute the answer from
-- networked globals that cannot desync: the round is live, and the hiding window is over.
-- A net message is the right tool for an EVENT (the flash and the sound when the seeker is
-- picked, which HAS_SeekerState still drives) and the wrong tool for STATE, because a
-- message missed once is wrong until the next one.
function HAS.SeekerLoose()
	return GetGlobalBool("InRound", false) and not HAS.SeekerBlind()
end

-- Seconds of blind left, for the countdown on the HUD. Never negative.
function HAS.BlindTimeLeft()
	local endTime = GetGlobalFloat("BlindEndTime", 0)
	if endTime <= 0 then return 0 end
	return math.max(0, endTime - CurTime())
end

-- Movement lock for a blinded seeker.
--
-- Blinding without this is worse than not blinding at all: the player still has a mouse and
-- a keyboard, so they walk off into the map they cannot see and spend the round stuck in
-- geometry or drowned. Attack and score are left through so they are not fighting a dead
-- input device for the whole countdown.
local BLIND_ALLOWED = { IN_ATTACK, IN_ATTACK2, IN_RELOAD, IN_SCORE }

function GM:StartCommand(ply, cmd)
	if ply:Team() ~= TEAM_SEEK then return end
	if not HAS.SeekerBlind() then return end

	local buttons = cmd:GetButtons()
	cmd:ClearMovement()
	cmd:ClearButtons()

	local keep = 0
	for _, b in ipairs(BLIND_ALLOWED) do
		if bit.band(buttons, b) ~= 0 then keep = bit.bor(keep, b) end
	end
	cmd:SetButtons(keep)
end

function HAS:Print(msg, clr) COREFW:Print(msg, clr) end
function HAS:Good(msg)       COREFW:Good(msg)       end
function HAS:Warn(msg)       COREFW:Warn(msg)       end
function HAS:Error(msg)      COREFW:Error(msg)      end
function HAS:Dev(msg)        COREFW:Dev(msg)        end

-- ============================================================================
-- GAMEMODE SETTINGS
-- ============================================================================

GM.Name     = "Hide and Seek"
GM.Author   = "HoloRu"
GM.Email    = ""
GM.Website  = ""
GM.Help     = HASLang.gmhelp

-- Core flags
GM.TeamBased            = true
GM.AllowAutoTeam        = true
GM.AllowSpectating      = true
GM.SecondsBetweenTeamSwitches = 0
GM.GameLength           = HASCFG.GameLength   -- minutes
GM.RoundLimit           = HASCFG.RoundLimit
GM.VotingDelay          = 5
GM.ShowTeamName         = true

-- Damage flags
GM.NoPlayerSuicide          = false
GM.NoPlayerDamage           = false
GM.NoPlayerSelfDamage       = false
GM.NoPlayerTeamDamage       = true
GM.NoPlayerPlayerDamage     = false
GM.NoNonPlayerPlayerDamage  = false
GM.NoPlayerFootsteps        = false
GM.PlayerCanNoClip          = false
GM.TakeFragOnSuicide        = false

-- Spawn / round flags
GM.MaximumDeathLength       = 0
GM.MinimumDeathLength       = 0
GM.AutomaticTeamBalance     = false
GM.ForceJoinBalancedTeams   = false
GM.AddFragsToTeamScore      = false

GM.NoAutomaticSpawning      = true
GM.RoundBased               = true
GM.RoundLength              = HASCFG.RoundTime
GM.RoundPreStartTime        = 0
GM.RoundPostLength          = HASCFG.RoundEndsTime
-- NOTE: no RoundEndsWhenOneTeamAlive flag here. It used to be set to true but nothing
-- ever read it, so flipping it did nothing. Round end is decided entirely by
-- GM:CheckPlayerDeathRoundEnd in init.lua.

GM.EnableFreezeCam          = HASCFG.FreezeCam
GM.DeathLingerTime          = HASCFG.FreezeCamTime

GM.SelectModel              = false
GM.SelectColor              = false

GM.PlayerRingSize           = 48
GM.SuicideString            = GM.SuicideString or "gave themselves up."  -- the language file sets it first
GM.DeathNoticeDefaultColor  = Color(255, 128, 0)
GM.DeathNoticeTextColor     = color_white

GM.ValidSpectatorModes    = {OBS_MODE_CHASE, OBS_MODE_IN_EYE, OBS_MODE_ROAMING}
GM.ValidSpectatorEntities = {"player"}
GM.CanOnlySpectateOwnTeam = HASCFG.SpectateOnlyOwnTeam

GM.Data                   = {}

-- ============================================================================
-- TEAM DEFINITIONS
-- ============================================================================

TEAM_HIDE = 1
TEAM_SEEK = 2
TEAM_SPEC = TEAM_SPECTATOR

-- Kept pointing at the same two numbers on purpose, not left behind by the rename.
--
-- Addons on this server read the team globals by their Bear Hunt names: the ULX forceteam
-- and spawn modules both do, and PointShop category files carry raw AllowedTeams numbers
-- with "-- TEAM_BEAR" written beside them. None of those are in this repo, and the ones
-- that are shared with the Bear Hunt server cannot be edited to suit this gamemode without
-- breaking that one. Two aliases are cheaper than a fork of every addon.
TEAM_VICTIMS = TEAM_HIDE
TEAM_BEAR    = TEAM_SEEK

function GM:CreateTeams()
	if not self.TeamBased then return end

	local spawnPoints = {
		"info_player_deathmatch", "info_player_combine", "info_player_rebel",
		"info_player_counterterrorist", "info_player_terrorist",
		"info_player_axis", "info_player_allies", "gmod_player_start",
		"info_player_teamspawn", "info_player_human", "info_player_redeemed",
		"aoc_spawnpoint", "diprip_start_team_blue", "info_player_blue",
		"dys_spawn_point", "info_player_coop", "info_player_knight",
		"info_player_pirate", "info_player_viking", "info_spawnpoint", "ins_spawnpoint",
	}

	local seekSpawns = table.Copy(spawnPoints)
	table.Add(seekSpawns, {
		"info_player_zombie", "info_player_undead", "info_zombiespawn",
		"info_player_zombiemaster", "diprip_start_team_red", "info_player_red",
	})

	COREFW:Dbg("TEAMS", "CreateTeams() called")

	team.SetUp(TEAM_HIDE, HASLang.HidersTeamName, Color(52, 152, 219), true)
	team.SetClass(TEAM_HIDE, {"Hider"})
	team.SetSpawnPoint(TEAM_HIDE, spawnPoints)

	team.SetUp(TEAM_SEEK, HASLang.SeekersTeamName, Color(231, 76, 60), false)
	team.SetClass(TEAM_SEEK, {"Seeker"})
	team.SetSpawnPoint(TEAM_SEEK, seekSpawns)

	team.SetUp(TEAM_SPECTATOR, "Spectators", Color(200, 200, 200), true)

	COREFW:Dbg("TEAMS", "Teams created: HIDE=" .. TEAM_HIDE .. " SEEK=" .. TEAM_SEEK)
end

-- ============================================================================
-- SHARED GAMEMODE FUNCTIONS
-- ============================================================================

function GM:InGamemodeVote() return GetGlobalBool("InGamemodeVote", false) end
function GM:InRound()        return GetGlobalBool("InRound", false) end

function GM:PlayerCanJoinTeam(ply, teamid)
	if self.ForceJoinBalancedTeams then
		local count = team.NumPlayers(teamid)
		for id, _ in pairs(team.GetAllTeams()) do
			if id > 0 and id < 1000 and team.NumPlayers(id) < count and team.Joinable(id) then
				ply:ChatPrint("That team is full!")
				return false
			end
		end
	end
	return true
end

function GM:Move(ply, mv)
	if ply:CallClassFunction("Move", mv) then return true end
end

function GM:KeyPress(ply, key)
	if ply:CallClassFunction("OnKeyPress", key) then return true end
end

function GM:KeyRelease(ply, key)
	if ply:CallClassFunction("OnKeyRelease", key) then return true end
end

function GM:PlayerFootstep(ply, pos, foot, sound, volume, rf)
	if self.NoPlayerFootsteps or not ply:Alive() or ply:Team() == TEAM_SPECTATOR or ply:IsObserver() then
		return true
	end
	local C = ply:GetPlayerClass()
	if not C then return end
	if C.DisableFootsteps then return true end
	if C.Footstep then return C:Footstep(ply, pos, foot, sound, volume, rf) end
end

function GM:CalcView(ply, origin, angles, fov)
	local view = ply:CallClassFunction("CalcView", origin, angles, fov) or {
		origin = origin, angles = angles, fov = fov,
	}
	origin = view.origin or origin
	angles = view.angles or angles
	fov    = view.fov or fov

	local wep = ply:GetActiveWeapon()
	if IsValid(wep) then
		if wep.GetViewModelPosition then
			view.vm_origin, view.vm_angles = wep:GetViewModelPosition(origin * 1, angles * 1)
		end
		if wep.CalcView then
			view.origin, view.angles, view.fov = wep:CalcView(ply, origin * 1, angles * 1, fov)
		end
	end
	return view
end

function GM:GetTimeLimit()
	if self.GameLength > 0 then return self.GameLength * 60 end
	return -1
end

function GM:GetGameTimeLeft()
	local t = self:GetTimeLimit()
	if t == -1 then return -1 end
	return t - CurTime()
end

function GM:GetRoundLimit()
	return HASCFG.RoundLimit or 4
end

function GM:PlayerNoClip(pl, on)
	if self.PlayerCanNoClip or game.SinglePlayer() or GetConVar("sv_cheats"):GetBool() then
		return true
	end
	return false
end

-- ============================================================================
-- UTILITY FUNCTIONS
-- ============================================================================

function util.ToMinutesSeconds(seconds)
	local m = math.floor(seconds / 60)
	local s = seconds - m * 60
	return string.format("%02d:%02d", m, math.floor(s))
end

function util.ToMinutesSecondsMilliseconds(seconds)
	local m = math.floor(seconds / 60)
	seconds = seconds - m * 60
	local ms = math.floor(seconds % 1 * 100)
	return string.format("%02d:%02d.%02d", m, math.floor(seconds), ms)
end

-- ============================================================================
-- DEFAULT PLAYER CLASSES
-- ============================================================================

local DEFAULT = {}
DEFAULT.DisplayName        = "Default Class"
DEFAULT.WalkSpeed          = 400
DEFAULT.CrouchedWalkSpeed  = 0.2
DEFAULT.RunSpeed           = 600
DEFAULT.DuckSpeed          = 0.2
DEFAULT.JumpPower          = 200
DEFAULT.PlayerModel        = "models/player.mdl"
DEFAULT.DrawViewModel      = true
DEFAULT.CanUseFlashlight   = true
DEFAULT.MaxHealth          = 100
DEFAULT.StartHealth        = 100
DEFAULT.StartArmor         = 0
DEFAULT.RespawnTime        = 0
DEFAULT.DropWeaponOnDie    = false
DEFAULT.Selectable         = true
DEFAULT.FullRotation       = false

function DEFAULT:Loadout(pl) end
function DEFAULT:OnSpawn(pl) end
function DEFAULT:OnDeath(pl, attacker, dmg) end
function DEFAULT:Think(pl) end
function DEFAULT:Move(pl, mv) end
function DEFAULT:OnKeyPress(pl, key) end
function DEFAULT:OnKeyRelease(pl, key) end
function DEFAULT:ShouldDrawLocalPlayer(pl) return false end
function DEFAULT:CalcView(ply, origin, angles, fov) end

player_class.Register("Default", DEFAULT)

local SPEC = {}
SPEC.DisplayName  = "Spectator Class"

SPEC.PlayerModel  = "models/player.mdl"

-- Must be an explicit false, not merely absent. CheckPlayerClassOnSpawn tests
-- `C.DrawViewModel == false` and treats anything else — nil included — as true, so leaving
-- it off flagged spectators to draw a viewmodel.
--
-- This is the class players hold while UNASSIGNED, between map load and the auto-join
-- three seconds later, which is where the arms were showing up and playing their idle-in
-- animation before anyone had a team.
SPEC.DrawViewModel = false

player_class.Register("Spectator", SPEC)

-- ============================================================================
-- INCLUDE PLAYER CLASSES
-- ============================================================================

-- The gamemode's own folder name, derived rather than written down.
--
-- GM.Folder is "gamemodes/<name>", so stripping the prefix gives the name. Every path below
-- goes through this: the hardcoded "bear_hunt/..." strings that used to be here were the one
-- thing that made this gamemode impossible to fork without a find-and-replace, since a copy
-- under a new name silently loaded the original's libs, mapvote and plugins.
GM.FolderName = string.Replace(GM.Folder or "hideandseek", "gamemodes/", "")

local function IncludePlayerClasses()
	local folder = GM.FolderName
	for _, f in pairs(file.Find(folder .. "/gamemode/player_class/*.lua", "LUA")) do
		local path = folder .. "/gamemode/player_class/" .. f
		if SERVER then AddCSLuaFile(path) end
		include(path)
	end
end

IncludePlayerClasses()

-- ============================================================================
-- INCLUDE ADDITIONAL SYSTEMS
-- ============================================================================

-- Language files are already included by sh_lang.lua (server sends to clients)

-- Libs
COREFW:IncludeDir(GM.FolderName .. "/gamemode/libs", true)

-- MapVote System
local mvShared = GM.FolderName .. "/gamemode/mapvote/mapvote_shared.lua"
if file.Exists(mvShared, "LUA") then
	AddCSLuaFile("sh_mapvote_config.lua")
	include("sh_mapvote_config.lua")
	AddCSLuaFile("mapvote/mapvote_shared.lua")
	AddCSLuaFile("mapvote/cl_mapvote.lua")
	include("mapvote/mapvote_shared.lua")
	if SERVER then
		include("mapvote/sv_mapvote.lua")
	else
		include("mapvote/cl_mapvote.lua")
	end
end

-- Plugins
local pluginsPath = GM.FolderName .. "/gamemode/sh_plugins.lua"
if file.Exists(pluginsPath, "LUA") then
	include(pluginsPath)
	if SERVER then AddCSLuaFile(pluginsPath) end
end

-- Derive from base
DeriveGamemode("base")
