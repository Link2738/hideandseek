--[[
	Bear vs. Victims v2 - Bear Abilities: Leap + Roar
	Split out of init.lua (pure code-motion; no behaviour change).
	Net string BearRoarReveal is still registered in init.lua's network-strings block.
]]

-- LEAP: +attack2 (right click) launches the bear forward+up
hook.Add("KeyPress", "BearLeap", function(ply, key)
	if key ~= IN_ATTACK2 then return end
	if not InfectionroundActive then return end
	if not ply:Alive() then return end
	if ply:Team() ~= TEAM_BEAR then return end
	if not ply.BearCanCatch then return end

	local cd = BearCFG.BearLeapCooldown or 8
	if (ply._NextLeap or 0) > CurTime() then return end

	ply._NextLeap = CurTime() + cd

	local force = BearCFG.BearLeapForce or 600
	local dir = ply:GetAimVector()
	local vel = dir * force + Vector(0, 0, force * 0.6)

	-- DELIBERATE: Entity:SetVelocity ADDS to current velocity rather than replacing it,
	-- so a leap chained off a sprint or an existing jump goes much further than one from
	-- standstill. That's kept on purpose — it gives bears movement tech worth learning.
	-- Do NOT "fix" this by zeroing velocity first or switching to SetLocalVelocity.
	ply:SetVelocity(vel)

	-- Leap sound
	ply:EmitSound("npc/zombie/zombie_alert" .. math.random(1, 3) .. ".wav", 75, math.random(90, 110))
	COREFW:Dbg("ABILITY", ply:Nick() .. " used LEAP")
end)

-- ROAR: +use (E key) reveals nearby victims through walls for a few seconds
hook.Add("KeyPress", "BearRoar", function(ply, key)
	if key ~= IN_USE then return end
	if not InfectionroundActive then return end
	if not ply:Alive() then return end
	if ply:Team() ~= TEAM_BEAR then return end
	if not ply.BearCanCatch then return end

	local cd = BearCFG.BearRoarCooldown or 15
	if (ply._NextRoar or 0) > CurTime() then return end

	ply._NextRoar = CurTime() + cd

	local radius = BearCFG.BearRoarRadius or 800
	local revealTime = BearCFG.BearRoarRevealTime or 4
	local myPos = ply:GetPos()

	-- Find victims in range
	local revealed = {}
	for _, v in ipairs(team.GetPlayers(TEAM_VICTIMS)) do
		if IsValid(v) and v:Alive() and v:GetPos():Distance(myPos) <= radius then
			table.insert(revealed, v)
		end
	end

	if #revealed > 0 then
		-- Send reveal data to the roaring bear
		net.Start("BearRoarReveal")
			net.WriteFloat(revealTime)
			net.WriteUInt(#revealed, 8)
			for _, v in ipairs(revealed) do
				net.WriteEntity(v)
			end
		net.Send(ply)
	end

	-- Roar sound (everyone nearby hears it)
	ply:EmitSound("npc/zombie/zombie_voice_idle" .. math.random(1, 14) .. ".wav", 100, math.random(70, 90))
	COREFW:Dbg("ABILITY", ply:Nick() .. " used ROAR, revealed " .. #revealed .. " victims")
end)
