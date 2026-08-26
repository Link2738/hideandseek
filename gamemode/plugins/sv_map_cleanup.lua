--[[
	sv_map_cleanup.lua
	Removes common map-embedded HUD text entities on load.
	Handles point_message, env_message, and game_text without needing to decompile the map.
	Also suppresses all non-player damage sources (triggers, world, fire, etc.)
]]

if not SERVER then return end

-- The gamemode's folder name, captured NOW rather than read when the hook below fires.
--
-- GM only exists while gamemode files are being loaded, which is when this file is
-- included -- by the time InitPostEntity runs, the table is GAMEMODE and GM is nil. Reading
-- it down there errored the whole hook, taking the map-text cleanup and the damage
-- suppression with it.
--
-- GAMEMODE.FolderName would also work at call time, but capturing at load time is what the
-- rest of the gamemode does and it cannot go stale.
local FOLDER = GM and GM.FolderName or "hideandseek"

-- Damage source log: fires only when damage actually lands on a player (post-suppression).
-- Toggle with HASCFG.LogDamage in sh_config.lua.
hook.Add("PlayerHurt", "DamageSourceLog", function(victim, attacker, healthRemaining, damageTaken)
	if not HASCFG.LogDamage then return end
	local atkName = IsValid(attacker) and
		(attacker:IsPlayer() and attacker:Nick() or attacker:GetClass()) or "world"
	print(string.format("[DMGLOG] %s hurt by %s | dmg=%.1f | hp_left=%.1f",
		victim:Nick(), atkName, damageTaken, healthRemaining))
end)

hook.Add("InitPostEntity", "RemoveMapTextEntities", function()
	-- -------------------------------------------------------------------------
	-- Per-map damage overrides
	-- Looks for map_configs/<mapname>.lua; if found, its returned table is
	-- shallow-merged onto HASCFG, overriding only the keys it defines.
	-- Any key not present falls back to sh_config.lua defaults.
	-- -------------------------------------------------------------------------
	local mapName    = game.GetMap()
	local fullPath   = "gamemodes/" .. FOLDER .. "/gamemode/plugins/map_configs/" .. mapName .. ".lua"
	if file.Exists(fullPath, "GAME") then
		local src = file.Read(fullPath, "GAME")
		local chunk = src and CompileString(src, fullPath, false)
		local overrides = (type(chunk) == "function") and chunk()
		if type(overrides) == "table" then
			local count = 0
			for k, v in pairs(overrides) do
				HASCFG[k] = v
				count = count + 1
			end
			print(string.format("[HAS] Loaded map config for '%s' (%d override(s))", mapName, count))
		else
			print(string.format("[HAS] map_configs/%s.lua did not return a table - ignored", mapName))
		end
	else
		print(string.format("[HAS] No map config for '%s', using sh_config.lua defaults", mapName))
	end

	-- -------------------------------------------------------------------------
	-- Remove common map-embedded HUD text entities
	-- -------------------------------------------------------------------------
	local classes = { "point_message", "env_message", "game_text" }
	for _, class in ipairs(classes) do
		for _, ent in pairs(ents.FindByClass(class)) do
			if IsValid(ent) then
				ent:Remove()
			end
		end
	end
end)

-- Block non-player damage sources individually based on HASCFG toggles.
hook.Add("EntityTakeDamage", "SuppressMapDamage", function(target, dmginfo)
	if not IsValid(target) or not target:IsPlayer() then return end

	local attacker  = dmginfo:GetAttacker()
	local inflictor = dmginfo:GetInflictor()
	local dt        = dmginfo:GetDamageType()
	local inflClass = IsValid(inflictor) and inflictor:GetClass() or ""
	local atkClass  = IsValid(attacker)  and attacker:GetClass()  or ""

	-- trigger_hurt: check BOTH inflictor and attacker class because some maps set the
	-- trigger's activating player as the attacker, which would fool an early player-bail.
	if HASCFG.SuppressTriggerHurt and (inflClass == "trigger_hurt" or atkClass == "trigger_hurt") then
		dmginfo:SetDamage(0) return
	end

	-- Fall damage (no entity source; handled before the player-bail below).
	--
	-- This is health damage from a fall, and it belongs here with the rest of the map
	-- hazards. It is NOT the gamemode's fall mechanic -- the limp and the stamina hit in
	-- GM:GetFallDamage always apply and are not switchable per map.
	--
	-- Currently moot, because god mode means nothing takes health at all. It stays wired
	-- because it is correct where it sits, and because god mode is one line away from being
	-- something a future round type turns off.
	if bit.band(dt, DMG_FALL) ~= 0 then
		if HASCFG.SuppressFallDamage then
			dmginfo:SetDamage(0)
		end
		return  -- never hit by further checks regardless
	end

	-- For everything below, skip if a real player is the attacker (bear/weapon damage)
	if IsValid(attacker) and attacker:IsPlayer() then return end

	-- Fire / burn
	if HASCFG.SuppressFireDamage and bit.band(dt, DMG_BURN) ~= 0 then
		dmginfo:SetDamage(0) return
	end

	-- Explosion
	if HASCFG.SuppressExplosionDamage and bit.band(dt, DMG_BLAST) ~= 0 then
		dmginfo:SetDamage(0) return
	end

	-- Drowning
	if HASCFG.SuppressDrownDamage and bit.band(dt, DMG_DROWN) ~= 0 then
		dmginfo:SetDamage(0) return
	end

	-- Poison / radiation
	if HASCFG.SuppressPoisonDamage and (bit.band(dt, DMG_POISON) ~= 0 or bit.band(dt, DMG_RADIATION) ~= 0) then
		dmginfo:SetDamage(0) return
	end

	-- Door crush: check by entity class regardless of damage type, because
	-- doors can send DMG_GENERIC (0) instead of DMG_CRUSH on some maps.
	local doorClasses = {
		func_door = true, func_door_rotating = true,
		func_rotating_door = true,
		prop_door_rotating = true,
		func_movelinear = true, func_tracktrain = true,
	}
	if doorClasses[inflClass] or doorClasses[atkClass] then
		if HASCFG.SuppressDoorCrush then dmginfo:SetDamage(0) end
		return
	end

	-- Generic world crush (non-door)
	if HASCFG.SuppressWorldDamage and bit.band(dt, DMG_CRUSH) ~= 0 then
		dmginfo:SetDamage(0) return
	end
end)
