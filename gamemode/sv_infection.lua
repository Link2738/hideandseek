--[[
	Bear vs. Victims v2 - Infection System
	Split out of init.lua. The self-contained infection functions live here; the
	lifecycle hooks that reference infection (OnPreRoundStart, OnRoundEnd, PlayerSpawn,
	PlayerDeathThink, DoPlayerDeath, RoundTimerEnd, CheckPlayerDeathRoundEnd) stay in
	init.lua and read/write the shared infection globals declared below.

	SecondWindActive / SecondWindBaseHP were promoted from file-locals to globals so the
	lifecycle code in init.lua can still see them across the include boundary.
]]

-- These are GLOBAL so init.lua's lifecycle hooks and the ULX bear_hunt module
-- (ulx.resetinfection) can access them. Do NOT make these local.
Infection = false                      -- true when an infection round is actively running
InfectionroundActive = false           -- mirrors Infection (used by some client checks)
InfectionRoundsSinceLast = 0           -- rounds since last infection (for guarantee timer)
LastInfectionRound = 0                 -- round number of the last infection round
LMSTriggered = false                   -- has Last Man Standing been announced this round
InfectionUsedThisMap = false           -- once-per-map limiter (infection only fires once per map)
ForceNextInfection = false             -- admin override: force next round to be infection
SecondWindActive = false               -- second wind state for current round (read in init.lua too)
SecondWindBaseHP = {}                  -- tracks each bear's max HP before second wind (read in init.lua too)
local InfectionStartTime = 0           -- CurTime() when infection activated (for survivor rewards)

-- Give infection weapons to all living victims (called when infection activates mid-round)
local function GiveInfectionLoadouts()
	timer.Simple(0.5, function()
		for _, pl in ipairs(team.GetPlayers(TEAM_VICTIMS)) do
			if IsValid(pl) and pl:Alive() then
				pl:StripWeapons()
				pl:StripAmmo()
				pl:Give("weapon_smg1")
				pl:Give("weapon_shotgun")
				pl:GiveAmmo(BearCFG.InfectionSMGAmmo or 120, "SMG1")
				pl:GiveAmmo(BearCFG.InfectionShotgunAmmo or 32, "Buckshot")
				pl:SelectWeapon("weapon_smg1")
				-- Re-equip any PS SWEPs the player had equipped (strip wiped them)
				if pl.PS_Items and PS and PS.Items then
					for item_id, item in pairs(pl.PS_Items) do
						local ITEM = PS.Items[item_id]
						if ITEM and item.Equipped and ITEM.TYPE == "swep" and ITEM.ClassName then
							pl:Give(ITEM.ClassName)
						end
					end
				end
				COREFW:Dbg("INFECT", "Gave infection loadout to " .. pl:Nick())
			end
		end
	end)
end

-- Decide if this round will be an infection round (called during PreRoundStart, before bear selection)
function InfectionPreRoll()
	local roundNum = GetGlobalInt("RoundNumber", 1)
	local chance   = BearCFG.InfectionChance or 25
	local cooldown = BearCFG.InfectionCooldown or 1
	local guarantee = BearCFG.InfectionGuarantee or 4

	InfectionRoundsSinceLast = InfectionRoundsSinceLast + 1

	-- Admin force override
	if ForceNextInfection then
		ForceNextInfection = false
		InfectionRoundsSinceLast = 0
		LastInfectionRound = roundNum
		InfectionUsedThisMap = true
		COREFW:Dbg("INFECT", "Infection PRE-ROLLED: FORCE by admin")
		return true
	end

	-- Once-per-map check
	if InfectionUsedThisMap then
		COREFW:Dbg("INFECT", "Infection pre-roll: already used this map, skipping")
		return false
	end

	-- Cooldown check
	local cooldownOK = (roundNum - LastInfectionRound) > cooldown

	-- Guarantee check
	local forced = guarantee > 0 and InfectionRoundsSinceLast >= guarantee

	-- Roll
	local roll = math.random(1, 100)
	local triggered = forced or (cooldownOK and roll <= chance)

	COREFW:Dbg("INFECT", "Infection pre-roll: roll=" .. roll .. "/" .. chance .. "% cooldownOK=" .. tostring(cooldownOK) .. " forced=" .. tostring(forced) .. " triggered=" .. tostring(triggered))

	if triggered then
		InfectionRoundsSinceLast = 0
		LastInfectionRound = roundNum
		InfectionUsedThisMap = true
		return true
	end

	return false
end

-- Activate infection mid-round: pick alpha from victims, convert at their position
function InfectionActivate()
	Infection = true
	InfectionroundActive = true
	LMSTriggered = false

	COREFW:Dbg("INFECT", "INFECTION ACTIVATING - picking alpha from victims...")

	-- Pick a random living victim to become alpha bear
	local candidates = {}
	for _, p in ipairs(team.GetPlayers(TEAM_VICTIMS)) do
		if IsValid(p) and p:Alive() then
			table.insert(candidates, p)
		end
	end

	if #candidates == 0 then
		COREFW:Dbg("INFECT", "ERROR: No living victims to pick as alpha!")
		Infection = false
		InfectionroundActive = false
		PrintMessage(HUD_PRINTTALK, "Normal Round")
		net.Start("InfectionClientHud") net.WriteBool(false) net.Broadcast()

		-- No bears were chosen at pre-round for an infection round, and now there's
		-- nobody to promote — so the round would run to the timer with no bears at all
		-- and nobody able to catch anyone. Kick the round-end check instead of stranding it.
		timer.Simple(0.1, function()
			if GAMEMODE and GAMEMODE:InRound() then
				GAMEMODE:CheckPlayerDeathRoundEnd()
			end
		end)
		return
	end

	local alpha = candidates[math.random(#candidates)]
	local alphaPos = alpha:GetPos()
	local alphaAng = alpha:EyeAngles()

	COREFW:Dbg("INFECT", "Alpha chosen: " .. alpha:Nick() .. " at " .. tostring(alphaPos))

	-- Convert to Bear. _IsAlpha must be set before Spawn() — the Bear class reads it
	-- in OnSpawn to pick the alpha branch, and _AlphaHasKilled starts clear so the
	-- alpha spawns at full size until it draws first blood.
	alpha._IsAlpha = true
	alpha._AlphaHasKilled = false
	alpha:SetTeam(TEAM_BEAR)
	alpha:Spawn()

	-- Teleport back to where they were standing (among the victims)
	timer.Simple(0, function()
		if IsValid(alpha) then
			alpha:SetPos(alphaPos)
			alpha:SetEyeAngles(alphaAng)
		end
	end)

	-- Announce
	PrintMessage(HUD_PRINTTALK, "INFECTION ROUND - " .. alpha:Nick() .. " has turned! Dead victims become Infected Bears!")
	net.Start("InfectionClientHud") net.WriteBool(true) net.Broadcast()

	-- The bear is immediately active (no freeze timer — they emerged from the crowd)
	Bear.IsBearReleased = true

	-- Notify for alpha emergence effect
	net.Start("InfectionConvert")
		net.WriteEntity(alpha)
	net.Broadcast()

	-- Give weapons to remaining victims (short delay for spawn cycle to finish)
	GiveInfectionLoadouts()

	-- Schedule second wind check
	ScheduleSecondWindCheck()

	-- Mark infection start for survivor reward tracking
	InfectionStartTime = CurTime()
	for _, v in ipairs(team.GetPlayers(TEAM_VICTIMS)) do
		if IsValid(v) and v:Alive() then
			v._InfectionSurviveStart = CurTime()
			v._InfectionKills = 0
		end
	end

	-- Check LMS immediately after alpha chosen (handles 2-player edge case)
	timer.Simple(0.5, function()
		if GAMEMODE then
			COREFW:Dbg("LMS", "[InfectionActivate] calling CheckLastManStanding (post-alpha 0.5s)")
			GAMEMODE:CheckLastManStanding()
		end
	end)
end

-- Check if only 1 victim remains (Last Man Standing)
-- excludePlayer: optional player to exclude from count (the one dying/converting)
function GM:CheckLastManStanding(excludePlayer)
	COREFW:Dbg("LMS", ">>> CheckLastManStanding CALLED | Infection=" .. tostring(Infection) .. " LMSTriggered=" .. tostring(LMSTriggered) .. " exclude=" .. tostring(excludePlayer))
	if not Infection then COREFW:Dbg("LMS", "  EARLY EXIT: not infection round") return end
	if LMSTriggered then COREFW:Dbg("LMS", "  EARLY EXIT: LMS already triggered") return end

	local victims = team.GetPlayers(TEAM_VICTIMS)
	local alive = {}
	for _, v in ipairs(victims) do
		local isExcluded = (v == excludePlayer)
		local isAlive = v:Alive()
		local isObserver = v:IsObserver()
		COREFW:Dbg("LMS", "  victim: " .. v:Nick() .. " alive=" .. tostring(isAlive) .. " observer=" .. tostring(isObserver) .. " excluded=" .. tostring(isExcluded) .. " team=" .. v:Team())
		if not isExcluded and isAlive and not isObserver then table.insert(alive, v) end
	end
	COREFW:Dbg("LMS", "  RESULT: " .. #alive .. " alive victims after filtering")

	if #alive == 1 then
		local lms = alive[1]
		LMSTriggered = true
		COREFW:Dbg("INFECT", "LAST MAN STANDING: " .. lms:Nick())

		-- Notify all clients
		net.Start("InfectionLMS")
			net.WriteEntity(lms)
		net.Broadcast()

		-- === LMS HERO BUFF ===
		-- Full health
		local lmsHP = BearCFG.InfectionLMSHP or 200
		lms:SetMaxHealth(lmsHP)
		lms:SetHealth(lmsHP)

		-- Speed boost
		local lmsSpeed = BearCFG.InfectionLMSSpeedBoost or 40
		lms:SetRunSpeed(lms:GetRunSpeed() + lmsSpeed)
		lms:SetWalkSpeed(lms:GetWalkSpeed() + math.floor(lmsSpeed * 0.5))

		-- Ammo resupply
		lms:GiveAmmo(BearCFG.InfectionSMGAmmo or 60, "SMG1")
		lms:GiveAmmo(BearCFG.InfectionShotgunAmmo or 32, "Buckshot")

		-- Mark as LMS (for client wallhack rendering)
		lms:SetNWBool("IsLMS", true)

		-- Adrenaline HP regen (ticks every second)
		timer.Create("LMSRegen", 1, 0, function()
			if not IsValid(lms) or not lms:Alive() or lms:Team() ~= TEAM_VICTIMS then
				timer.Remove("LMSRegen")
				return
			end
			local regen = BearCFG.InfectionLMSRegen or 3
			local cap = BearCFG.InfectionLMSRegenCap or 200
			if lms:Health() < cap then
				lms:SetHealth(math.min(lms:Health() + regen, cap))
			end
		end)

		PrintMessage(HUD_PRINTTALK, lms:Nick() .. " is the LAST MAN STANDING! Adrenaline surge!")

		-- Award LMS bonus immediately (bear count bonus)
		local bearCount = 0
		for _, p in ipairs(player.GetAll()) do
			if IsValid(p) and p:Alive() and (p:Team() == TEAM_BEAR) then
				bearCount = bearCount + 1
			end
		end
		local perBear
		if bearCount >= 20 then
			perBear = 20000
		else
			perBear = (BearCFG.InfectionLMSPerBear or 15) * bearCount
		end
		if lms.PS_GivePoints and perBear > 0 then
			lms:PS_GivePoints(perBear)
			if bearCount >= 20 then
				lms:PS_Notify("LMS vs " .. bearCount .. " bears! JACKPOT +20,000 points!")
			else
				lms:PS_Notify("LMS vs " .. bearCount .. " bears! +" .. perBear .. " bonus points")
			end
		end

		COREFW:Dbg("INFECT", "LMS buffs applied: HP=" .. lmsHP .. " speed+=" .. lmsSpeed .. " regen=" .. (BearCFG.InfectionLMSRegen or 3) .. "/s wallhacks=ON bearBonus=" .. perBear)
	end
end

-- Check if bears are outnumbered enough to trigger Second Wind
function GM:CheckSecondWind()
	if not Infection or SecondWindActive then return end

	local bears = {}
	for _, p in ipairs(team.GetPlayers(TEAM_BEAR)) do
		if p:Alive() then table.insert(bears, p) end
	end

	local victims = {}
	for _, p in ipairs(team.GetPlayers(TEAM_VICTIMS)) do
		if p:Alive() then table.insert(victims, p) end
	end

	-- No bears means ratio 0, which would sail under the threshold and "activate"
	-- Second Wind with nobody to buff — announcement and all.
	if #bears == 0 then return end

	local totalAlive = #bears + #victims
	if totalAlive < 2 then return end

	local ratio = #bears / totalAlive
	local threshold = BearCFG.SecondWindRatio or 0.4

	COREFW:Dbg("INFECT", "Second Wind check: bears=" .. #bears .. " victims=" .. #victims .. " ratio=" .. string.format("%.2f", ratio) .. " threshold=" .. threshold)

	if ratio >= threshold then return end -- bears aren't outnumbered enough

	-- ACTIVATE SECOND WIND
	SecondWindActive = true
	local speedBoost = BearCFG.SecondWindSpeedBoost or 50

	COREFW:Dbg("INFECT", "SECOND WIND ACTIVATED! Bears get +" .. speedBoost .. " speed + HP regen")
	PrintMessage(HUD_PRINTTALK, "SECOND WIND! The bears are surging with rage!")

	-- Apply speed boost to all living bears
	for _, bear in ipairs(bears) do
		SecondWindBaseHP[bear:SteamID()] = bear:GetMaxHealth()
		bear:SetRunSpeed(bear:GetRunSpeed() + speedBoost)
	end

	-- Start HP regen timer (ticks every second)
	local regenRate = BearCFG.SecondWindHPRegen or 5
	local bonusCap = BearCFG.SecondWindMaxHP or 50
	timer.Create("InfectionSecondWindRegen", 1, 0, function()
		if not Infection or not SecondWindActive then
			timer.Remove("InfectionSecondWindRegen")
			return
		end
		for _, p in ipairs(player.GetAll()) do
			if (p:Team() == TEAM_BEAR) and p:Alive() then
				local baseHP = SecondWindBaseHP[p:SteamID()] or p:GetMaxHealth()
				local maxHP = baseHP + bonusCap
				local newHP = math.min(p:Health() + regenRate, maxHP)
				p:SetHealth(newHP)
			end
		end
	end)

	-- Notify clients for visual effect
	net.Start("InfectionSecondWind")
	net.Broadcast()
end

-- Schedule Second Wind check timer when infection activates
function ScheduleSecondWindCheck()
	SecondWindActive = false
	SecondWindBaseHP = {}
	timer.Remove("InfectionSecondWindCheck")
	timer.Remove("InfectionSecondWindRegen")

	local roundEnd = GetGlobalFloat("RoundEndTime", 0)
	local checkTime = BearCFG.SecondWindTime or 60
	local triggerAt = roundEnd - checkTime

	local delay = triggerAt - CurTime()
	if delay < 1 then delay = 1 end -- if round is short, check soon

	COREFW:Dbg("INFECT", "Second Wind check scheduled in " .. string.format("%.1f", delay) .. "s")

	timer.Create("InfectionSecondWindCheck", delay, 1, function()
		if GAMEMODE and GAMEMODE.CheckSecondWind then
			GAMEMODE:CheckSecondWind()
		end
	end)
end
