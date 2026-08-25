--[[
	Hide and Seek - Weapon Pickup Rules

	Nobody picks up a gun. The only weapons in play are the hands SWEP and whatever
	PointShop SWEPs a player owns, so the whitelist below is the entire rule: if it is a
	shop item or a ps_ SWEP it is allowed, and everything else is refused whatever team
	asks. The map's own weapon spawns are removed at round start anyway; this is what stops
	a stray one being picked up in between.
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

	-- Allow any equipped PointShop SWEP (dynamic, no manual whitelist needed)
	if IsWhitelistedWeapon(ply, class) then return true end

	return false
end
