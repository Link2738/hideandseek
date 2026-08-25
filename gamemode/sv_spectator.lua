--[[
	Bear vs. Victims v2 - Spectator System
	Split out of init.lua (pure code-motion; no behaviour change).
	All functions are GM methods / concommands, so they resolve at runtime regardless
	of include order.
]]

function GM:IsValidSpectator(pl)
	if not IsValid(pl) then return false end
	return pl:Team() == TEAM_SPECTATOR or pl:IsObserver()
end

function GM:IsValidSpectatorTarget(pl, ent)
	if not IsValid(ent) or ent == pl then return false end
	if not ent:IsPlayer() then return false end
	if not ent:Alive() or ent:IsObserver() then return false end
	if pl:Team() ~= TEAM_SPECTATOR and self.CanOnlySpectateOwnTeam and pl:Team() ~= ent:Team() then return false end
	return true
end

function GM:GetSpectatorTargets(pl)
	local t = {}
	for _, v in pairs(player.GetAll()) do
		if self:IsValidSpectatorTarget(pl, v) then table.insert(t, v) end
	end
	return t
end

function GM:SpectateNext(pl)
	if not self:IsValidSpectator(pl) then return end
	local targets = self:GetSpectatorTargets(pl)
	if #targets == 0 then return end
	local cur = pl:GetObserverTarget()
	local nxt = table.FindNext(targets, cur)
	if IsValid(nxt) then pl:SpectateEntity(nxt) end
end

function GM:SpectatePrev(pl)
	if not self:IsValidSpectator(pl) then return end
	local targets = self:GetSpectatorTargets(pl)
	if #targets == 0 then return end
	local cur = pl:GetObserverTarget()
	local prv = table.FindPrev(targets, cur)
	if IsValid(prv) then pl:SpectateEntity(prv) end
end

function GM:BecomeObserver(pl)
	if pl:Alive() then
		pl:KillSilent()
	end
	pl:Spectate(OBS_MODE_ROAMING)

	local targets = self:GetSpectatorTargets(pl)
	local target = #targets > 0 and table.Random(targets) or nil
	if IsValid(target) then
		pl:SpectateEntity(target)
		pl:SetPos(target:GetPos())
	end
end

concommand.Add("spec_mode", function(pl)
	if not GAMEMODE:IsValidSpectator(pl) then return end
	local modes = GAMEMODE.ValidSpectatorModes
	local cur   = pl:GetObserverMode()
	local nxt   = table.FindNext(modes, cur)
	if nxt then pl:Spectate(nxt) end
end)

concommand.Add("spec_next", function(pl) GAMEMODE:SpectateNext(pl) end)
concommand.Add("spec_prev", function(pl) GAMEMODE:SpectatePrev(pl) end)

-- Kill players who somehow spawn on spectator/unassigned so they enter observer cleanly.
hook.Add("PlayerSpawn", "BearSpectatorFix", function(ply)
	if ply:Team() == TEAM_SPECTATOR or ply:Team() == TEAM_UNASSIGNED then
		ply:KillSilent()
	end
end)
