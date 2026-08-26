--[[
	Bear vs. Victims v2 - Death Notices
	Split out of init.lua (pure code-motion; no behaviour change).
	Net strings (PlayerKilledByPlayer / PlayerKilledSelf / PlayerKilled) are still
	registered in init.lua's network-strings block.
]]

function GM:PlayerDeath(victim, inflictor, attacker)
	-- Send net messages for death notices
	if IsValid(attacker) and attacker:IsPlayer() then
		if attacker == victim then
			net.Start("PlayerKilledSelf")
				net.WriteEntity(victim)
			net.Broadcast()
		else
			net.Start("PlayerKilledByPlayer")
				net.WriteEntity(victim)
				net.WriteString(IsValid(inflictor) and inflictor:GetClass() or "")
				net.WriteEntity(attacker)
			net.Broadcast()
		end
	else
		net.Start("PlayerKilled")
			net.WriteEntity(victim)
			net.WriteString(IsValid(inflictor) and inflictor:GetClass() or "")
			net.WriteString(IsValid(attacker) and attacker:GetClass() or "worldspawn")
		net.Broadcast()
	end
end
