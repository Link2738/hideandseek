--[[
	Seeker Player Class

	Was three classes wearing one file: an alpha bear with a size and HP buff, a normal
	bear drawn before the round, and an infected convert on a catch delay. Hide and Seek
	has one kind of seeker, so OnSpawn has one branch.
]]

local CLASS = {}

CLASS.DisplayName       = "Seekers"
CLASS.WalkSpeed         = BearCFG.BearSpeed
CLASS.CrouchedWalkSpeed = BearCFG.BearDuckSpeed
CLASS.RunSpeed          = BearCFG.BearRunSpeed
CLASS.DuckSpeed         = BearCFG.BearDuckSpeed
CLASS.JumpPower         = BearCFG.JumpPower
CLASS.PlayerModel       = BearCFG.BearModel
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

	pl:SetMaxHealth(BearCFG.InfectionConvertHP or 100)
	pl:SetHealth(BearCFG.InfectionConvertHP or 100)
	pl:SetRunSpeed(BearCFG.InfectionConvertSpeed or BearCFG.BearRunSpeed)
	pl:SetCustomCollisionCheck(true)

	-- Every seeker gets the same grace period before they can catch, the round's first
	-- included. Bear Hunt gave the alpha none, because the alpha was a surprise and the
	-- point was that it could take someone standing next to it; here the seeker is
	-- announced, so a moment to get clear of whoever was beside you is what stops a catch
	-- from being decided by where the crowd happened to be standing.
	--
	-- The Lock/UnLock dance around BearStuckTime is gone with the pre-round freeze. Nobody
	-- is frozen at the top of a round any more, so there was no lock left to wait out.
	pl.BearCanCatch = false
	timer.Simple(BearCFG.InfectionConvertDelay or 3, function()
		if IsValid(pl) then pl.BearCanCatch = true end
	end)
end

local CATCH_RANGE_SQR = 65 * 65

-- liveVictims is built once per tick by GM:Think and shared by every bear, so this
-- no longer allocates or rescans per bear. DistToSqr avoids a square root per check.
function CLASS:Think(pl, liveVictims)
	if not SERVER then return end
	if not Bear.IsBearReleased then return end
	-- Removed: `if not GetGlobalFloat("RoundEndTime") then return end`. The value was
	-- fetched per bear per tick, tested for nil, and never used — and GetGlobalFloat with
	-- no default returns 0 rather than nil when unset, so the guard could never fire
	-- anyway. This function reads no round timing at all.
	if not pl.BearCanCatch then return end
	if not pl:Alive() then return end
	if not liveVictims then return end

	local myPos = pl:GetPos()
	for i = 1, #liveVictims do
		local vict = liveVictims[i]
		if IsValid(vict) and vict ~= pl and myPos:DistToSqr(vict:GetPos()) < CATCH_RANGE_SQR then
			local d = DamageInfo()
			d:SetAttacker(pl)
			-- Fixed lethal amount rather than exactly Health(), so armour or a damage
			-- scaling hook can't leave the victim alive at 1hp.
			d:SetDamage(10000)
			d:SetDamageType(DMG_GENERIC)
			vict:TakeDamageInfo(d)
		end
	end
end

function CLASS:OnDeath(pl, attacker, dmginfo) end

function CLASS:ShouldDrawLocalPlayer(pl)
	return false
end

player_class.Register("Bear", CLASS)

-- No explosion/fall damage for seekers from non-player sources
hook.Add("EntityTakeDamage", "BearNomiscDamage", function(ent, dmginfo)
	if not ent:IsPlayer() then return end
	if ent:Team() ~= TEAM_BEAR then return end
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
	-- Fall damage for bears is handled globally by sv_map_cleanup.lua (SuppressFallDamage toggle)
end)
