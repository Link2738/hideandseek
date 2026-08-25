--[[
	bear_hands.lua — LEGACY WEAPON (DEPRECATED)
	
	This weapon is given to bears as an invisible "fist" placeholder.
	Its original BearsToeten() catch system is NON-FUNCTIONAL because:
	  • `range` is hardcoded to 0, so traces are zero-length
	  • References undefined global `RundeAn` (always nil), so kills never fire
	
	The ACTUAL catch mechanic lives in player_class/bear.lua → CLASS:Think(pl)
	which uses distance-based checks (BearCFG.BearCatchRange, default 65 units).
	
	This SWEP remains only to:
	  1. Hide the viewmodel/worldmodel so bears appear unarmed
	  2. Block primary/secondary fire input
	  3. Satisfy GMod's "must have weapon" requirement
	
	DO NOT remove without verifying bear.lua's Think fully covers catch behavior.
	If you're adding bear abilities (swipe, slam, etc.), add them here.
--]]

if SERVER then
	AddCSLuaFile("bear_hands.lua")
end

-- ─── Client display settings ────────────────────────────────────────────────
if CLIENT then
	SWEP.PrintName    = "Bear"
	SWEP.Slot         = 1
	SWEP.SlotPos      = 1
	SWEP.DrawAmmo     = false
	SWEP.DrawCrosshair = true
	SWEP.FrameVisible = false
end

-- ─── SWEP base properties ───────────────────────────────────────────────────
SWEP.Author         = ""
SWEP.Instructions   = ""
SWEP.Contact        = ""
SWEP.Purpose        = ""
SWEP.IconLetter     = ""
SWEP.ViewModelFOV   = 62
SWEP.ViewModelFlip  = false
SWEP.AnimPrefix     = "rpg"
SWEP.Spawnable      = false
SWEP.AdminSpawnable = true

SWEP.Primary.ClipSize    = -1
SWEP.Primary.DefaultClip = 0
SWEP.Primary.Automatic   = false
SWEP.Primary.Ammo        = ""

SWEP.Secondary.ClipSize    = -1
SWEP.Secondary.DefaultClip = 0
SWEP.Secondary.Automatic   = false
SWEP.Secondary.Ammo        = ""

-- ─── Core methods ───────────────────────────────────────────────────────────
function SWEP:Initialize()
	self:SetWeaponHoldType("normal")
end

--- Hide the viewmodel and worldmodel so the bear appears empty-handed.
function SWEP:Deploy()
	if SERVER then
		self.Owner:DrawViewModel(false)
		self.Owner:DrawWorldModel(false)
	end
end

--- Think — intentionally empty. Catch logic is in bear.lua CLASS:Think.
function SWEP:Think()
	-- No-op.  The old BearsToeten() catch code has been removed.
	-- See player_class/bear.lua for the active touch-catch system.
end

--- Block primary fire (bears catch via proximity, not attacks).
function SWEP:PrimaryAttack()
	self.Weapon:SetNextPrimaryFire(CurTime() + 0.25)
	self.Weapon:SetNextSecondaryFire(CurTime() + 0.25)
end

--- Block secondary fire.
function SWEP:SecondaryAttack()
	self.Weapon:SetNextPrimaryFire(CurTime() + 0.25)
	self.Weapon:SetNextSecondaryFire(CurTime() + 0.25)
end

--- No reloading for bears.
function SWEP:Reload()
end