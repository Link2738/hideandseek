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

-- No PrimaryAttack. The tag used to live here and could not stay: PointShop re-gives a
-- player's equipped SWEPs one second after spawn, deliberately after the gamemode loadout,
-- and Give switches the active weapon. Anyone with ps_empty_hands or any other shop SWEP
-- equipped was holding that instead of this, so their clicks reached nothing.
--
-- Tagging is a rule of the gamemode, not a property of one weapon, so it moved to a
-- server-side hook (sv_rounds.lua) that fires on attack regardless of what is held.
--
-- No reload, no ammo, nothing to drop.
function SWEP:Reload() end
function SWEP:ShouldDropOnDie() return false end
