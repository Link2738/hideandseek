--[[
	Bear vs. Victims v2 - Client Stamina (display only)

	The server now owns and enforces stamina (see sv_stamina.lua). This file just
	receives the synced value and exposes it for the HUD bar (cl_hud.lua reads
	ply.BurgerStamina / ply.BurgerMaxStamina). No movement enforcement happens here,
	so a client that skips this code gains nothing — the server still blocks sprint.

	Controlled by BearCFG.StaminaEnabled.
]]

if not CLIENT then return end
if not BearCFG.StaminaEnabled then return end

-- Sensible defaults until the first server sync arrives.
local ply = LocalPlayer()
if IsValid(ply) then
	ply.BurgerStamina    = ply.BurgerStamina or BearCFG.StaminaMax
	ply.BurgerMaxStamina = ply.BurgerMaxStamina or BearCFG.StaminaMax
end

-- Config / max for the HUD bar.
net.Receive("BearStamina_Sync", function()
	local lp = LocalPlayer()
	if not IsValid(lp) then return end
	lp.BurgerMaxStamina = net.ReadFloat()
	lp.BurgerRegenMul   = net.ReadFloat()
	lp.BurgerDecayMul   = net.ReadFloat()
	COREFW:Dbg("STAMINA", "Received config: max=" .. tostring(lp.BurgerMaxStamina))
end)

-- Live value from the authoritative server simulation.
net.Receive("BearStamina_Update", function()
	local lp = LocalPlayer()
	if not IsValid(lp) then return end
	lp.BurgerStamina = net.ReadFloat()
end)

COREFW:Good("Stamina system loaded (client, display only)")
