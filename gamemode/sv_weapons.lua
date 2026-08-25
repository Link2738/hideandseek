--[[
	Bear vs. Victims v2 - Weapon Pickup Rules
	Split out of init.lua (pure code-motion; no behaviour change).
	The whitelist locals live here with the function that uses them, so nothing crosses
	an include boundary.
]]

-- Static whitelist for SWEPs that aren't PointShop items (rarely needed)
local WeaponWhitelist = BearCFG.WeaponWhitelist or {}

local function IsWhitelistedWeapon(ply, class)
	-- 1. Static config whitelist
	for _, v in ipairs(WeaponWhitelist) do
		if class == v then return true end
	end
	-- 2. "ps_" prefix convention
	if string.sub(class, 1, 3) == "ps_" then return true end
	-- 3. Dynamic: any PointShop item this player has equipped with a matching ClassName
	if PS and ply.PS_Items then
		for item_id, item in pairs(ply.PS_Items) do
			if item.Equipped then
				local ITEM = PS.Items and PS.Items[item_id]
				if ITEM and ITEM.ClassName == class then return true end
			end
		end
	end
	return false
end

function GM:PlayerCanPickupWeapon(ply, wep)
	if not IsValid(ply) or not IsValid(wep) then return false end
	local class = wep:GetClass()
	local t = ply:Team()

	-- Allow any equipped PointShop SWEP (dynamic, no manual whitelist needed)
	if IsWhitelistedWeapon(ply, class) then return true end

	-- Bears/infected NEVER pick up weapons
	if t == TEAM_BEAR then return false end

	-- Normal rounds: victims can't pick up weapons
	if not SeekerChosen then return false end

	-- Infection rounds: victims can only pick up SMG, shotgun, and ammo entities
	if t == TEAM_VICTIMS then
		if class == "weapon_smg1" or class == "weapon_shotgun" then return true end
		return false
	end

	return false
end
