--[[
	Hide and Seek - Round System

	This was Bear Hunt's *infection* system: a special round type that fired on a random
	roll, in which a hidden alpha emerged from the crowd and every victim it caught joined
	its side. It ran maybe one round in four.

	In Hide and Seek that is the whole game, so it stops being a mode. There is no pre-roll,
	no cooldown, no once-per-map limiter and no "normal round" to fall back to. Every round:
	everyone hides, one seeker is picked after a delay, and whoever is caught seeks with them
	until nobody is left hiding or the clock runs out.

	The old pair of mode globals is now one, SeekerChosen. The rename is not cosmetic. As a
	mode flag it answered "is this round special", but every read of it was really asking
	"does a seeker exist yet" — which the hiding window at the top of each round keeps as a
	genuine question even with the mode gone. Same value, honest name, and every guard that
	depends on it works unchanged.
]]

-- GLOBAL so init.lua's lifecycle hooks can see them across the include boundary.
-- Do NOT make these local.
SeekerChosen = false                   -- true once a seeker exists; false during the hiding window
LMSTriggered = false                   -- has Last Hider been announced this round
SecondWindActive = false               -- second wind state for current round (read in init.lua too)
SecondWindBaseHP = {}                  -- tracks each seeker's max HP before second wind (read in init.lua too)
local RoundLiveTime = 0                -- CurTime() when the seeker was picked (for survivor rewards)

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

-- Pick the round's seeker out of the hiders, in place, once the hiding window is up.
--
-- Exactly one, always. Bear Hunt scaled its bear count with the playercount because bears
-- were drawn before the round started and had to hold a whole map on their own. Here the
-- seeker pool grows by itself every time somebody is caught, so seeding more than one only
-- shortens the round.
function InfectionActivate()
	SeekerChosen = true
	LMSTriggered = false

	COREFW:Dbg("INFECT", "Hiding window over - picking the seeker...")

	-- Pick a random living hider to become the seeker
	local candidates = {}
	for _, p in ipairs(team.GetPlayers(TEAM_VICTIMS)) do
		if IsValid(p) and p:Alive() then
			table.insert(candidates, p)
		end
	end

	if #candidates == 0 then
		COREFW:Dbg("INFECT", "ERROR: No living hiders to pick as seeker!")
		SeekerChosen = false
		net.Start("InfectionClientHud") net.WriteBool(false) net.Broadcast()

		-- Nobody to promote, so the round would run to the timer with no seeker at all and
		-- nobody able to catch anyone. Kick the round-end check instead of stranding it.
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
	PrintMessage(HUD_PRINTTALK, alpha:Nick() .. " is seeking! Anyone caught joins the hunt.")
	net.Start("InfectionClientHud") net.WriteBool(true) net.Broadcast()

	-- The seeker is immediately active (no freeze timer — they came out of the crowd)
	Bear.IsBearReleased = true

	-- Notify for alpha emergence effect
	net.Start("InfectionConvert")
		net.WriteEntity(alpha)
	net.Broadcast()

	-- Give weapons to remaining victims (short delay for spawn cycle to finish)
	GiveInfectionLoadouts()

	-- Schedule second wind check
	ScheduleSecondWindCheck()

	-- Mark the start of the hunt for survivor reward tracking
	RoundLiveTime = CurTime()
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
	COREFW:Dbg("LMS", ">>> CheckLastManStanding CALLED | SeekerChosen=" .. tostring(SeekerChosen) .. " LMSTriggered=" .. tostring(LMSTriggered) .. " exclude=" .. tostring(excludePlayer))
	if not SeekerChosen then COREFW:Dbg("LMS", "  EARLY EXIT: no seeker yet") return end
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
	if not SeekerChosen or SecondWindActive then return end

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
		if not SeekerChosen or not SecondWindActive then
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
