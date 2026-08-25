--[[
	sh_bear_traitor.lua
	Makes the bear count as a traitor for TTT map entities (traitor buttons/traps).
	Runs shared so both server and client prediction agree.
	Patches:
	  Player:IsTraitor()  — most TTT entities use this
	  Player:GetRole()    — ttt_filter_role and ttt_logic_role use this directly
	  GetRoundState()     — TTT global called before GetRole(); stub so it doesn't error
	  ROUND_PREP          — TTT constant used alongside GetRoundState()
]]

-- ROLE_TRAITOR may not exist in bear_hunt base — define a fallback
local TRAITOR_ROLE = (ROLE_TRAITOR ~= nil) and ROLE_TRAITOR or 1

-- ttt_filter_role / ttt_logic_role call GetRoundState() == ROUND_PREP before GetRole().
-- If these TTT globals are nil the entity errors silently and always returns false.
-- Stub them so execution reaches GetRole().
if ROUND_PREP == nil then
	ROUND_PREP    = 1
	ROUND_ACTIVE  = 2
	ROUND_POST    = 3
end
if GetRoundState == nil then
	-- bear_hunt is never in "prep" from TTT's perspective — always return active
	GetRoundState = function() return ROUND_ACTIVE end
end

local meta = FindMetaTable("Player")

-- Patch IsTraitor / GetTraitor
local origIsTraitor = meta.IsTraitor
if origIsTraitor then
	meta.IsTraitor = function(self)
		if self:Team() == TEAM_BEAR then return true end
		return origIsTraitor(self)
	end
else
	meta.IsTraitor = function(self)
		return self:Team() == TEAM_BEAR
	end
end
meta.GetTraitor = meta.IsTraitor

-- Patch IsActiveTraitor — bypasses IsTerror()/TEAM_TERROR check which bears never pass
local origIsActiveTraitor = meta.IsActiveTraitor
if origIsActiveTraitor then
	meta.IsActiveTraitor = function(self)
		if self:Team() == TEAM_BEAR then return true end
		return origIsActiveTraitor(self)
	end
else
	meta.IsActiveTraitor = function(self)
		return self:Team() == TEAM_BEAR
	end
end

-- Patch GetRole so ttt_filter_role / ttt_logic_role comparisons work
local origGetRole = meta.GetRole
if origGetRole then
	meta.GetRole = function(self)
		if self:Team() == TEAM_BEAR then
			return TRAITOR_ROLE
		end
		return origGetRole(self)
	end
else
	meta.GetRole = function(self)
		if self:Team() == TEAM_BEAR then
			return TRAITOR_ROLE
		end
		return ROLE_INNOCENT or 0
	end
end

print("[BearHunt] Bear traitor patch applied (" .. (SERVER and "SERVER" or "CLIENT") .. ")")

-- =========================================================================
-- SERVER: concommand handler (mirrors ttt_traitor_button/init.lua's handler
-- but without the IsActiveTraitor guard since that code may not load)
-- =========================================================================
-- =========================================================================
-- Register ttt_traitor_button entity so it spawns in non-TTT gamemodes.
-- The entity code lives in the terrortown gamemode folder and never loads
-- in bear_hunt — so we define a minimal version here.
-- =========================================================================
local TBUTTON_REGISTERED = scripted_ents.GetStored("ttt_traitor_button") ~= nil
if not TBUTTON_REGISTERED then
	local ENT = {}
	ENT.Type        = "anim"
	ENT.Base        = "base_entity"
	ENT.PrintName   = "Traitor Button"
	ENT.Spawnable   = false

	function ENT:Initialize()
		self:SetNoDraw(true)
		self:SetSolid(SOLID_NONE)
		self:SetMoveType(MOVETYPE_NONE)
		self.RawDelay       = self.RawDelay or 1
		self.RemoveOnPress  = self.RemoveOnPress or false
		self.RawDescription = self.RawDescription or "Traitor Button"
		self.UsableRange    = self.UsableRange or 1024
		self._nextUse       = 0
	end

	function ENT:UpdateTransmitState() return TRANSMIT_ALWAYS end

	function ENT:KeyValue(key, value)
		if key == "OnPressed" then
			self:StoreOutput(key, value)
		elseif key == "wait" then
			self.RawDelay = tonumber(value) or 1
		elseif key == "description" then
			self.RawDescription = tostring(value)
		elseif key == "RemoveOnPress" then
			self.RemoveOnPress = tobool(value)
		elseif key == "UsableRange" then
			self.UsableRange = tonumber(value) or 1024
		end
	end

	function ENT:GetDescription() return self.RawDescription or "Traitor Button" end
	function ENT:GetUsableRange() return self.UsableRange or 1024 end
	function ENT:IsUsable() return CurTime() >= (self._nextUse or 0) end

	function ENT:TraitorUse(ply)
		if not IsValid(ply) then return false end
		if ply:Team() ~= TEAM_BEAR then return false end
		if not self:IsUsable() then return false end
		if self:GetPos():Distance(ply:GetPos()) > self:GetUsableRange() then return false end

		self:TriggerOutput("OnPressed", ply)

		if self.RemoveOnPress then
			self:Remove()
		else
			self._nextUse = CurTime() + math.max(self.RawDelay or 1, 0)
		end
		return true
	end

	scripted_ents.Register(ENT, "ttt_traitor_button")
	print("[BearHunt] Registered ttt_traitor_button entity")
end

if SERVER then
	concommand.Add("bearhunt_use_tbutton", function(ply, cmd, args)
		if not IsValid(ply) then return end
		if ply:Team() ~= TEAM_BEAR then return end

		local idx = tonumber(args[1])
		if not idx then return end

		local ent = Entity(idx)
		if not IsValid(ent) then return end
		if ent:GetClass() ~= "ttt_traitor_button" then return end

		if ent.TraitorUse then
			ent:TraitorUse(ply)
		else
			ent:TriggerOutput("OnPressed", ply)
		end
	end)
end

-- =========================================================================
-- CLIENT: detect nearby ttt_traitor_button entities and show use prompt
-- =========================================================================
if CLIENT then
	local USE_RANGE  = 1024
	local focusEnt = nil

	-- FIX: Cache traitor button entities — was calling ents.FindByClass every frame.
	-- Buttons don't spawn/despawn during gameplay, so refresh every 2 seconds.
	local cachedButtons = {}
	local buttonCacheTime = 0

	hook.Add("HUDPaint", "BearTraitorButtonHUD", function()
		local ply = LocalPlayer()
		if not IsValid(ply) then return end
		if ply:Team() ~= TEAM_BEAR then return end
		if not ply:Alive() then return end

		local now = CurTime()
		if now - buttonCacheTime > 2 then
			cachedButtons = ents.FindByClass("ttt_traitor_button")
			buttonCacheTime = now
		end

		local plypos   = ply:GetPos()
		local midX     = ScrW() / 2
		local midY     = ScrH() / 2
		focusEnt = nil

		for _, ent in ipairs(cachedButtons) do
			if not IsValid(ent) then continue end
			local range = ent.GetUsableRange and ent:GetUsableRange() or USE_RANGE
			if plypos:Distance(ent:GetPos()) > range then continue end
			if ent.IsUsable and not ent:IsUsable() then continue end

			local scrpos = ent:GetPos():ToScreen()
			if scrpos.visible == false then continue end

			local dx = math.abs(scrpos.x - midX)
			local dy = math.abs(scrpos.y - midY)
			if dx < 80 and dy < 80 then
				focusEnt = ent
			end

			-- Draw icon
			draw.SimpleText("▼", "DermaLarge", scrpos.x, scrpos.y, Color(255, 50, 50, 200), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end

		if IsValid(focusEnt) then
			local desc = focusEnt.GetDescription and focusEnt:GetDescription() or "Traitor Button"
			draw.SimpleText(desc, "DermaDefault", midX, midY + 40, Color(255, 50, 50, 255), TEXT_ALIGN_CENTER)
			draw.SimpleText("[E] Use", "DermaDefault", midX, midY + 56, Color(255, 255, 255, 200), TEXT_ALIGN_CENTER)
		end
	end)

	hook.Add("PlayerButtonDown", "BearTraitorButtonUse", function(ply, btn)
		if btn ~= KEY_E then return end
		if not IsValid(focusEnt) then return end
		if ply:Team() ~= TEAM_BEAR then return end

		RunConsoleCommand("bearhunt_use_tbutton", tostring(focusEnt:EntIndex()))
	end)
end