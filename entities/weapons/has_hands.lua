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

function SWEP:PrimaryAttack()
	self:SetNextPrimaryFire(CurTime() + 0.25)
	self:SetNextSecondaryFire(CurTime() + 0.25)

	local owner = self:GetOwner()
	if not IsValid(owner) then return end

	-- Predicted on the client for the swing feel; the tag itself is server-only.
	owner:ViewPunch(Angle(-1, 0, 0))
	if CLIENT then return end

	if not GAMEMODE:InRound() then return end
	if owner:Team() ~= TEAM_SEEK then return end

	-- A blind seeker swinging is a blind seeker swinging. They cannot see who is in front
	-- of them, so letting the swing land would make the hiding window a lottery for anyone
	-- who happened to walk past.
	if HAS.SeekerBlind() then return end

	-- The grace period a freshly-caught seeker serves before they can catch in turn.
	if not owner.CanCatch then return end

	local tr = owner:GetEyeTrace()
	local ent = tr.Entity
	if not IsValid(ent) or not ent:IsPlayer() then return end
	if ent:Team() ~= TEAM_HIDE then return end

	-- Squared, against the squared range: the trace can report a hit well beyond arm's
	-- reach, so the distance is what actually bounds the tag rather than the trace.
	local range = HASCFG.ClickRange or 100
	if tr.StartPos:DistToSqr(tr.HitPos) > range * range then return end

	ent:ViewPunch(Angle(8, math.random(-16, 16), 0))
	ent:Caught(owner)
end

SWEP.SecondaryAttack = SWEP.PrimaryAttack

-- No reload, no ammo, nothing to drop.
function SWEP:Reload() end
function SWEP:ShouldDropOnDie() return false end
