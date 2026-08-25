//Nightvision SWEP.

-- Variables that are used on both client and server

SWEP.UseHands			= true

SWEP.ViewModel = Model( "models/weapons/c_arms_animations.mdl" )
SWEP.WorldModel = Model( "models/MaxOfS2D/camera.mdl" )

SWEP.Primary.ClipSize		= -1
SWEP.Primary.DefaultClip	= -1
SWEP.Primary.Automatic		= false
SWEP.Primary.Ammo			= "none"

SWEP.Secondary.ClipSize		= -1
SWEP.Secondary.DefaultClip	= -1
SWEP.Secondary.Automatic	= false
SWEP.Secondary.Ammo			= "none"

SWEP.Weight				= 0
SWEP.AutoSwitchTo		= false
SWEP.AutoSwitchFrom		= false

SWEP.PrintName			= "Ночное Зрение"			
SWEP.Slot				= 3
SWEP.SlotPos			= 1
SWEP.DrawAmmo			= false
SWEP.DrawCrosshair		= true
SWEP.UseHands			= true

--[[---------------------------------------------------------
	Reload does nothing
-----------------------------------------------------------]]
function SWEP:Reload()
end

--[[---------------------------------------------------------
   Think does nothing
-----------------------------------------------------------]]
function SWEP:Think()	
end

--[[---------------------------------------------------------
	PrimaryAttack
-----------------------------------------------------------]]
function SWEP:PrimaryAttack()
	self:EmitSound( Sound("Weapon_StunStick.Activate") )
	if CLIENT then
		hook.Add( "PreRender", "fullbright", function()
			render.SetLightingMode( 1 )
			render.SuppressEngineLighting( true )
			LightingModeChanged = true
		end)

		hook.Add( "PostRender", "fullbright", EndOfLightingMod )
		hook.Add( "PreDrawHUD", "fullbright", EndOfLightingMod )
	end
end

--[[---------------------------------------------------------
	SecondaryAttack
-----------------------------------------------------------]]
function SWEP:SecondaryAttack()
	self:EmitSound( Sound("Weapon_StunStick.Deactivate") )
	if CLIENT then
		hook.Remove( "PreRender", "fullbright" )
		hook.Remove( "PostRender", "fullbright" )
		hook.Remove( "PreDrawHUD", "fullbright" )
		EndOfLightingMod()
	end
end


--[[---------------------------------------------------------
   Name: ShouldDropOnDie
   Desc: Should this weapon be dropped when its owner dies?
-----------------------------------------------------------]]
function SWEP:ShouldDropOnDie()
	return false
end
