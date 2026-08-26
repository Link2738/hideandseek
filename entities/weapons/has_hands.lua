--[[
	has_hands.lua — the tag SWEP

	Replaces bear_hands.lua, which was a documented-dead placeholder: its catch code had a
	hardcoded range of 0 and referenced an undefined global, so it never fired. The real
	catch lived in the seeker class Think as an automatic proximity check.

	Catching is now an aimed click, ported from light_hide_and_seek. The difference in feel
	is the whole point: a proximity catch cannot be missed and cannot be aimed, so a seeker
	only has to touch you and every doorway is lethal. This one you can miss, which means
	hiders can dodge and a bad swing costs the seeker something.

	Deliberately invisible. The player appears empty-handed, exactly as ps_empty_hands did,
	so nothing about the silhouette changes -- which matters here because both teams wear
	the same model and the outline is the only thing separating them.
]]

if SERVER then AddCSLuaFile() end

if CLIENT then
	SWEP.PrintName     = "Hands"
	SWEP.Slot          = 0
	SWEP.SlotPos       = 1
	SWEP.DrawAmmo      = false
	SWEP.DrawCrosshair = true
end

-- Explicit. A single-file SWEP with no Base does not reliably inherit weapon_base's
-- deploy and think plumbing, which is the difference between a weapon that exists and one
-- that is merely registered.
SWEP.Base           = "weapon_base"

SWEP.Author         = ""
SWEP.Category       = "Hide and Seek"
SWEP.Spawnable      = false
SWEP.AdminSpawnable = false

SWEP.ViewModel      = ""
SWEP.WorldModel     = ""
SWEP.UseHands       = false
SWEP.HoldType       = "normal"
SWEP.AnimPrefix     = "rpg"

SWEP.Primary.ClipSize      = -1
SWEP.Primary.DefaultClip   = 0
SWEP.Primary.Automatic     = false
SWEP.Primary.Ammo          = ""
SWEP.Secondary.ClipSize    = -1
SWEP.Secondary.DefaultClip = 0
SWEP.Secondary.Automatic   = false
SWEP.Secondary.Ammo        = ""

function SWEP:Initialize()
	self:SetWeaponHoldType("normal")
end

function SWEP:Deploy()
	local owner = self:GetOwner()
	if IsValid(owner) then
		owner:DrawViewModel(false)
		owner:DrawWorldModel(false)
	end
	return true
end

-- No attack functions, on purpose. This weapon's whole job is to make the player look
-- empty-handed.
--
-- Tagging is a rule of the gamemode, not a property of a weapon, and it lives in
-- sv_rounds.lua. That is not only tidiness: PointShop re-gives a player's equipped SWEPs a
-- second after spawn and Give switches the active weapon, so a player who owns any shop
-- weapon is not holding this one. A tag that lived in here would work only for players who
-- had bought nothing.
--
-- No reload, no ammo, nothing to drop.
function SWEP:Reload() end
function SWEP:ShouldDropOnDie() return false end
