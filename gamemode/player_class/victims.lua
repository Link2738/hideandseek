--[[
	Victims Player Class
	Players who run and hide from Bear.
]]

local CLASS = {}

CLASS.DisplayName       = "Victims"
CLASS.WalkSpeed         = BearCFG.VictimsSpeed
CLASS.CrouchedWalkSpeed = BearCFG.VictimsDuckSpeed
CLASS.RunSpeed          = BearCFG.VictimsRunSpeed
CLASS.DuckSpeed         = BearCFG.VictimsDuckSpeed
CLASS.JumpPower         = BearCFG.JumpPower
CLASS.PlayerModel       = BearCFG.VictimModel
CLASS.DrawViewModel     = true
CLASS.CanUseFlashlight  = true
CLASS.MaxHealth         = 100
CLASS.StartHealth       = 100
CLASS.StartArmor        = 0
CLASS.RespawnTime       = 0
CLASS.DropWeaponOnDie   = false
CLASS.Selectable        = false
CLASS.FullRotation      = false

-- No CLASS:OnSpawn. It existed only to set a collision group, which was also being set in
-- PlayerSpawn — PLAYER:ApplyCollisionRules in shared.lua owns that now and runs before the
-- class hook would. An empty stub would still be dispatched on every spawn.

function CLASS:OnDeath(pl, attacker, dmginfo)
	-- Don't process during freeze period
	if GetGlobalFloat("RoundStartTime", CurTime()) + BearCFG.BearStuckTime > CurTime() then
		return
	end

	pl:EmitSound("bear/victim_dies.mp3", 140)

	-- NOTE: Team conversion during infection is handled by init.lua:PlayerDeathThink.
	-- Do NOT set team here — it would fire before DoPlayerDeath's LMS check, causing
	-- the dying player to already be on TEAM_BEAR when CheckLastManStanding runs.
end

function CLASS:Think(pl) end

function CLASS:ShouldDrawLocalPlayer(pl)
	return false
end

player_class.Register("Victims", CLASS)

-- No explosion damage for victims from non-player sources
hook.Add("EntityTakeDamage", "VictimsNomiscDamage", function(ent, dmginfo)
	if not ent:IsPlayer() then return end
	if ent:Team() ~= TEAM_VICTIMS then return end
	if dmginfo:IsExplosionDamage() then
		-- Allow player-sourced explosions (grenades, RPGs) — check attacker and projectile owner
		local attacker = dmginfo:GetAttacker()
		local inflictor = dmginfo:GetInflictor()
		local atkOwner  = IsValid(inflictor) and inflictor:GetOwner() or nil
		if (IsValid(attacker) and attacker:IsPlayer()) or
		   (IsValid(atkOwner) and atkOwner:IsPlayer()) then
			return  -- let it through
		end
		dmginfo:ScaleDamage(0)
	end
	-- Fall damage for victims is handled globally by sv_map_cleanup.lua (SuppressFallDamage toggle)
end)
