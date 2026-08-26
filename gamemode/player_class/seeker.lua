--[[
	Seeker Player Class

	Was three classes wearing one file: an alpha bear with a size and HP buff, a normal
	bear drawn before the round, and an infected convert on a catch delay. Hide and Seek
	has one kind of seeker, so OnSpawn has one branch.

	No CLASS.PlayerModel, deliberately. Conversion swaps the class, so a class that owned a
	model would swap the model on every catch -- which is the one thing this gamemode says
	it does not do. Speeds stay per-class: appearance is shared between the teams, but a
	seeker moving differently from a hider is the point.
]]

local CLASS = {}

CLASS.DisplayName       = "Seekers"
CLASS.WalkSpeed         = HASCFG.SeekerWalkSpeed
CLASS.CrouchedWalkSpeed = HASCFG.SeekerDuckSpeed
CLASS.RunSpeed          = HASCFG.SeekerRunSpeed
CLASS.DuckSpeed         = HASCFG.SeekerDuckSpeed
CLASS.JumpPower         = HASCFG.JumpPower
CLASS.DrawViewModel     = true
CLASS.CanUseFlashlight  = true
CLASS.MaxHealth         = 100
CLASS.StartHealth       = 100
CLASS.StartArmor        = 0
CLASS.RespawnTime       = 0
CLASS.DropWeaponOnDie   = true
CLASS.Selectable        = false
CLASS.FullRotation      = false

function CLASS:OnSpawn(pl)
	if not IsValid(pl) then return end

	-- No SetRunSpeed / SetHealth here any more. They came from Bear Hunt, where converts and
	-- drawn bears were different kinds of bear with different numbers, so the class fields
	-- above were a default this branch deliberately overrode.
	--
	-- With one kind of seeker that stopped being an override and became a conflict, and the
	-- wrong side was winning: meta:OnSpawn applies CLASS.RunSpeed (SeekerRunSpeed, 320) and
	-- then calls this, which set it back to SeekerSpeed (300). Hiders run at 300 too, so
	-- seekers had exactly no speed advantage and could not catch anybody who simply ran.
	--
	-- The class fields at the top are the single source now.
	pl:SetCustomCollisionCheck(true)

	-- Every seeker gets the same grace period before they can catch, the round's first
	-- included. Bear Hunt gave the alpha none, because the alpha was a surprise and the
	-- point was that it could take someone standing next to it; here the seeker is
	-- announced, so a moment to get clear of whoever was beside you is what stops a catch
	-- from being decided by where the crowd happened to be standing.
	--
	-- The Lock/UnLock dance around HideTime is gone with the pre-round freeze. Nobody
	-- is frozen at the top of a round any more, so there was no lock left to wait out.
	pl.CanCatch = false
	timer.Simple(HASCFG.SeekerCatchDelay or 3, function()
		if IsValid(pl) then pl.CanCatch = true end
	end)
end

-- No Think. The catch used to live here: an automatic proximity check, run every tick per
-- seeker, dealing lethal damage to any hider within 65 units.
--
-- It is now an aimed click in entities/weapons/has_hands.lua. That is a change in feel
-- rather than a bug fix -- a proximity catch cannot be missed and cannot be aimed, so a
-- seeker only had to touch you and every doorway was lethal.
--
-- It also removes the per-tick cost entirely, along with the liveHiders list GM:Think built
-- to feed it.

function CLASS:OnDeath(pl, attacker, dmginfo) end

function CLASS:ShouldDrawLocalPlayer(pl)
	return false
end

player_class.Register("Seeker", CLASS)

-- No explosion/fall damage for seekers from non-player sources
hook.Add("EntityTakeDamage", "SeekerNoMiscDamage", function(ent, dmginfo)
	if not ent:IsPlayer() then return end
	if ent:Team() ~= TEAM_SEEK then return end
	if dmginfo:IsExplosionDamage() then
		local attacker  = dmginfo:GetAttacker()
		local inflictor = dmginfo:GetInflictor()
		local atkOwner  = IsValid(inflictor) and inflictor:GetOwner() or nil
		if (IsValid(attacker) and attacker:IsPlayer()) or
		   (IsValid(atkOwner) and atkOwner:IsPlayer()) then
			return  -- let player explosions through
		end
		dmginfo:ScaleDamage(0)
	end
	-- Fall damage for seekers is handled globally by sv_map_cleanup.lua (SuppressFallDamage toggle)
end)
