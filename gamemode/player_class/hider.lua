--[[
	Hider Player Class
	Everyone starts here. Caught players move to the Seeker class.

	No CLASS.PlayerModel -- see the note in seeker.lua. Both classes leave the model to
	meta:OnPlayerModel, which is what keeps a catch from changing how you look.
]]

local CLASS = {}

CLASS.DisplayName       = "Hiders"
CLASS.WalkSpeed         = HASCFG.HiderSpeed
CLASS.CrouchedWalkSpeed = HASCFG.HiderDuckSpeed
CLASS.RunSpeed          = HASCFG.HiderRunSpeed
CLASS.DuckSpeed         = HASCFG.HiderDuckSpeed
CLASS.JumpPower         = HASCFG.JumpPower
-- FALSE, and explicitly so. meta:OnSpawn treats nil as true (see shared.lua), so this
-- cannot simply be deleted.
--
-- Nobody in this gamemode holds a weapon worth looking at, and the class is what gets the
-- last word: PlayerLoadout gives has_hands, whose Deploy turns the viewmodel off, and then
-- OnSpawn runs afterwards and turned it straight back on. That is the HEV arms doing their
-- suit-up animation on spawn.
CLASS.DrawViewModel     = false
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
	-- Silent during the hiding window. Nobody can be caught yet, so a death here is a fall
	-- or a map hazard, and the caught sound would announce something that did not happen.
	if GetGlobalFloat("RoundStartTime", CurTime()) + HASCFG.HideTime > CurTime() then
		return
	end

	pl:EmitSound("bear/victim_dies.mp3", 140)

	-- NOTE: the move onto the seeker team is handled by init.lua:PlayerDeathThink.
	-- Do NOT set team here — it would fire before DoPlayerDeath's last-hider check, so the
	-- player being caught would already count as a seeker when CheckLastHider runs.
end

function CLASS:Think(pl) end

function CLASS:ShouldDrawLocalPlayer(pl)
	return false
end

player_class.Register("Hider", CLASS)

-- No explosion damage for hiders from non-player sources
hook.Add("EntityTakeDamage", "HiderNoMiscDamage", function(ent, dmginfo)
	if not ent:IsPlayer() then return end
	if ent:Team() ~= TEAM_HIDE then return end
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
	-- Fall damage for hiders is handled globally by sv_map_cleanup.lua (SuppressFallDamage toggle)
end)
