-- ps_empty_hands.lua
-- A do-nothing SWEP that makes the player appear unarmed (no held weapon).
-- Used as a PointShop cosmetic to simulate "no weapon" slot selection.

if SERVER then AddCSLuaFile() end

SWEP.PrintName          = "Empty Hands"
SWEP.Author             = ""
SWEP.Category           = "PointShop"
SWEP.Spawnable          = false
SWEP.AdminSpawnable     = false

SWEP.UseHands           = true
SWEP.ViewModel          = Model("models/weapons/c_arms_animations.mdl")
SWEP.WorldModel         = ""

SWEP.HoldType           = "normal"

SWEP.Primary.ClipSize   = -1
SWEP.Primary.DefaultClip= -1
SWEP.Primary.Automatic  = false
SWEP.Primary.Ammo       = "none"

SWEP.Secondary.ClipSize = -1
SWEP.Secondary.DefaultClip = -1
SWEP.Secondary.Automatic= false
SWEP.Secondary.Ammo     = "none"

SWEP.DrawAmmo           = false
SWEP.DrawCrosshair      = true
SWEP.AutoSwitchTo       = false
SWEP.AutoSwitchFrom     = false
SWEP.Weight             = 0

function SWEP:Initialize()
    self:SetWeaponHoldType("normal")
end

function SWEP:Deploy()
    -- Hide the world model so other players don't see a weapon being held
    if SERVER then
        self.Owner:DrawWorldModel(false)
    end
    return true
end

function SWEP:Holster()
    if SERVER then
        self.Owner:DrawWorldModel(true)
    end
    return true
end

function SWEP:PrimaryAttack()
    self.Weapon:SetNextPrimaryFire(CurTime() + 0.5)
end

function SWEP:SecondaryAttack()
    self.Weapon:SetNextSecondaryFire(CurTime() + 0.5)
end

function SWEP:Reload() end
function SWEP:Think() end
