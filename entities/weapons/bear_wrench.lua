AddCSLuaFile()

//local SWEP = SWEP
local Model = Model

-- Variables that are used on both client and server
SWEP.UseHands			= true

SWEP.ViewModel = Model( "models/weapons/v_hammer/v_hammer.mdl" )
SWEP.WorldModel = Model( "models/weapons/w_hammer.mdl" )

SWEP.Primary.ClipSize		= -1
SWEP.Primary.DefaultClip	= -1
SWEP.Primary.Automatic		= true
SWEP.Primary.Ammo			= "none"

SWEP.Secondary.ClipSize		= -1
SWEP.Secondary.DefaultClip	= -1
SWEP.Secondary.Automatic	= false
SWEP.Secondary.Ammo			= "none"

SWEP.Weight				= 0
SWEP.AutoSwitchTo		= false
SWEP.AutoSwitchFrom		= false

SWEP.PrintName			= "Гаечный Ключ"
SWEP.Slot				= 1
SWEP.SlotPos			= 2
SWEP.DrawAmmo			= false
SWEP.DrawCrosshair		= true
SWEP.UseHands			= true

SWEP.Purpose = [[В отличие от молотка, Гаечный Ключ чинит
баррикады без ограничений и в 2 раза быстрее.]]

SWEP.HealAmount = 4

SWEP.Instructions = [[Основная Атака (ЛКМ) - чинить предмет
Вторичная Атака (ПКМ) - заморозить предмет
Действие (англ. E) - взять предмет любого веса]]


local IsValid = IsValid
local CLIENT = CLIENT
local random = math.random
local timerSimple = timer.Simple
local Sound = Sound
local hookAdd = hook.Add
local EffectData = EffectData
local utilEffect = util.Effect

function SWEP:Initialize()
	self:SetWeaponHoldType( "grenade" )
end

local function spdHealEffect(ent)
	local entPos = ent:GetPos()

	local effect = EffectData()
	effect:SetStart(entPos)
	effect:SetOrigin(entPos)
	effect:SetEntity(ent)
	utilEffect("phys_freeze", effect)

	local effect2 = EffectData()
	effect2:SetStart(entPos)
	effect2:SetOrigin(entPos)
	effect2:SetEntity(ent)
	utilEffect("phys_unfreeze", effect)
end

function SWEP:PrimaryAttack()
	local owner = self.Owner
	local reloadtime = 2
	owner:LagCompensation( true )

	local trace = owner:GetEyeTrace()
	local ent = trace.Entity

	self:SendWeaponAnim( ACT_HL2MP_GESTURE_RANGE_ATTACK_MELEE )
	owner:SetAnimation( PLAYER_ATTACK1 )

	if IsValid(ent) then
		if !IsValid( ent:GetPhysicsObject() ) or ent:GetClass() == "player" then
			self:EmitSound( Sound( "Weapon_Crowbar.Single" ) )
			self:SetNextPrimaryFire( CurTime() + reloadtime )
			owner:LagCompensation( false )
			return
		end

		ent.BarricadeOwner = ply

		if CLIENT then return end

		local healamount
		if ent:GetNW2Float( "spdPropHP" ) > ent:GetNW2Float( "MaxPropHP" ) then
			reloadtime = 4
			healamount = 1
		else
			healamount = self.HealAmount
		end

		spdHealEffect(ent)
		spdForceAddHealth( ent, healamount )
		self:EmitSound("weapons/melee/crowbar/crowbar_hit-"..random(4)..".ogg", 75, random(110, 115))
		ent:EmitSound("npc/dog/dog_servo"..random(7, 8)..".wav", 70, random(100, 105))
	else
		self:EmitSound( Sound( "Weapon_Crowbar.Single" ) )
	end
	self:SetNextPrimaryFire( CurTime() + reloadtime )
	owner:LagCompensation( false )
end


function SWEP:SecondaryAttack()
	local owner = self.Owner

	owner:LagCompensation( true )

	local trace = owner:GetEyeTrace()
	local ent = trace.Entity

	self:SendWeaponAnim( ACT_HL2MP_GESTURE_RANGE_ATTACK_MELEE )
	owner:SetAnimation( PLAYER_ATTACK1 )

	if IsValid(ent) and IsValid(ent:GetPhysicsObject()) or ent:GetClass() == "player" then
		ent.BarricadeOwner = ply
		local physobj = ent:GetPhysicsObject()
		if !physobj or !physobj:IsValid() then
			self:EmitSound( Sound( "Weapon_Crowbar.Single" ) )
			self:SetNextSecondaryFire( CurTime() + 0.5 )
			owner:LagCompensation( false )
			return
		end
		self:EmitSound("weapons/melee/crowbar/crowbar_hit-"..random(4)..".ogg", 75, random(110, 115))
		owner:AddFrozenPhysicsObject( ent, physobj )
		physobj:EnableMotion( !physobj:IsMotionEnabled() )
	else
		self:EmitSound( Sound( "Weapon_Crowbar.Single" ) )
	end
	self:SetNextSecondaryFire( CurTime() + 0.5 )
	owner:LagCompensation( false )
end


