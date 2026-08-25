--[[
	Bear Player Class (unified)
	Handles alpha bear, normal bear, and infected converts.
	Branches behaviour in OnSpawn based on team and infection state.
]]

local CLASS = {}

-- Applies the alpha's model scale from its persistent state. Non-alphas are forced
-- back to 1 so a stale scale can't survive a team change or a SetModel reset.
-- Shared by the class OnSpawn, the first-kill shrink, and the ModelFix timer.
local PlayerMeta = FindMetaTable("Player")

function PlayerMeta:ApplyAlphaScale(instant)
	if not self._IsAlpha then
		self:SetModelScale(1, 0)
		return
	end

	local scale = self._AlphaHasKilled
		and (BearCFG.InfectionAlphaScaleShrunk or 1)
		or  (BearCFG.InfectionAlphaScale or 1.25)

	self:SetModelScale(scale, instant and 0 or (BearCFG.InfectionAlphaShrinkTime or 0.5))
end

CLASS.DisplayName       = "Bear"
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

	-- =============================================
	-- INFECTED CONVERT (bear during infection, not the alpha)
	-- =============================================
	if InfectionroundActive and not pl._IsAlpha then
		pl:SetMaxHealth(BearCFG.InfectionConvertHP or 100)
		pl:SetHealth(BearCFG.InfectionConvertHP or 100)
		pl:SetRunSpeed(BearCFG.InfectionConvertSpeed or BearCFG.BearRunSpeed)

		pl.BearCanCatch = false
		pl:SetCustomCollisionCheck(true)
		pl:SetNWBool("IsAlpha", false)
		pl:SetModelScale(1, 0)

		-- Catch delay for converts
		local unlock_time = math.Clamp(
			BearCFG.BearStuckTime - (CurTime() - GetGlobalFloat("RoundStartTime", 0)),
			0, BearCFG.BearStuckTime
		)
		local catchDelay = BearCFG.InfectionConvertDelay or 3

		if unlock_time > 2 then
			timer.Simple(0.1, function()
				if IsValid(pl) then pl:Lock() end
			end)
			timer.Simple(unlock_time, function()
				if IsValid(pl) then
					pl:UnLock()
					local remaining = catchDelay - unlock_time
					if remaining > 0 then
						timer.Simple(remaining, function()
							if IsValid(pl) then pl.BearCanCatch = true end
						end)
					else
						pl.BearCanCatch = true
					end
				end
			end)
		else
			timer.Simple(catchDelay, function()
				if IsValid(pl) then pl.BearCanCatch = true end
			end)
		end
		return
	end

	-- =============================================
	-- ALPHA BEAR (the original convert, during infection)
	-- =============================================
	if InfectionroundActive then
		pl:SetMaxHealth(BearCFG.InfectionAlphaHP or 200)
		pl:SetHealth(BearCFG.InfectionAlphaHP or 200)
		pl:SetRunSpeed(BearCFG.InfectionAlphaSpeed or BearCFG.BearRunSpeed)
		pl:SetNWBool("IsAlpha", true)

		-- Size is read from the persistent flag rather than set once, because dead
		-- bears respawn every tick during infection (init.lua PlayerDeathThink) and
		-- that re-runs this branch — a one-shot shrink would be undone on next death.
		pl:ApplyAlphaScale()

		pl.BearCanCatch = true
		pl:SetCustomCollisionCheck(true)
		return
	end

	-- =============================================
	-- NORMAL BEAR (non-infection round)
	-- =============================================
	pl._IsAlpha = false
	pl:SetNWBool("IsAlpha", false)
	pl:SetModelScale(1, 0)

	local unlock_time = math.Clamp(
		BearCFG.BearStuckTime - (CurTime() - GetGlobalFloat("RoundStartTime", 0)),
		0, BearCFG.BearStuckTime
	)

	if unlock_time > 2 then
		timer.Simple(2, function()
			if IsValid(pl) then pl:Lock() end
		end)
		timer.Simple(unlock_time, function()
			if IsValid(pl) then
				pl:UnLock()
				pl.BearCanCatch = true
				pl:SetCustomCollisionCheck(true)
			end
		end)
	else
		pl.BearCanCatch = true
		pl:SetCustomCollisionCheck(true)
	end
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

-- No explosion/fall damage for any bear team from non-player sources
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
