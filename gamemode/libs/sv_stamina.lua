--[[
	Bear vs. Victims v2 - Server Stamina System (authoritative)

	Rewritten from the original client-only BurgerStamina (which a cheater could just
	not run -> infinite sprint). The server now owns the stamina value and enforces
	exhaustion by stripping the sprint key from the usercmd; the client only displays
	the value (see cl_stamina.lua).

	Enforcement note: we strip IN_SPEED rather than clamping run speed on purpose, so
	this never fights the LMS / Second Wind SetRunSpeed buffs in init.lua.

	Controlled by BearCFG.StaminaEnabled.
]]

if not SERVER then return end
if not BearCFG.StaminaEnabled then return end

util.AddNetworkString("BearStamina_Sync")    -- config (max + tuning) -> client HUD
util.AddNetworkString("BearStamina_Update")  -- live value -> owning client HUD

local MAX         = BearCFG.StaminaMax or 100
local DECAY_MUL   = BearCFG.StaminaDecayMul or 0.5
local REGEN_MUL   = BearCFG.StaminaRegenMul or 1
local REGEN_DELAY = BearCFG.StaminaRegenDelay or 1.25

-- Rates chosen to match the original addon's feel (it used dt = FrameTime*5, draining
-- dt*decay and regenerating dt*0.5*regen per frame -> these per-second equivalents).
local DRAIN_PER_SEC = 5 * DECAY_MUL
local REGEN_PER_SEC = 2.5 * REGEN_MUL
-- Once exhausted, stamina must climb back past this before sprint re-enables (anti-flicker).
local RECOVER_THRESHOLD = MAX * 0.15

-- Send tuning/max to the client for the HUD bar.
local function SyncConfig(ply)
	if not IsValid(ply) then return end
	net.Start("BearStamina_Sync")
		net.WriteFloat(MAX)
		net.WriteFloat(REGEN_MUL)
		net.WriteFloat(DECAY_MUL)
	net.Send(ply)
end

hook.Add("PlayerSpawn", "BearStamina_Spawn", function(ply)
	if not IsValid(ply) then return end
	ply.BurgerStamina      = MAX
	ply._StaminaNextRegen  = 0
	ply._StaminaDepleted   = false
	timer.Simple(1, function() SyncConfig(ply) end)  -- small delay so the client is ready
end)

-- Authoritative simulation + enforcement. StartCommand runs server-side for each
-- player's command before movement is processed, so removing IN_SPEED here actually
-- prevents the sprint (the player falls back to walk speed).
hook.Add("StartCommand", "BearStamina_Enforce", function(ply, cmd)
	if not IsValid(ply) or not ply:Alive() then return end
	if ply.BurgerStamina == nil then ply.BurgerStamina = MAX end

	local dt        = FrameTime()
	local sprinting = cmd:KeyDown(IN_SPEED)
	local moving    = cmd:KeyDown(IN_FORWARD) or cmd:KeyDown(IN_BACK)
	                  or cmd:KeyDown(IN_MOVELEFT) or cmd:KeyDown(IN_MOVERIGHT)
	local grounded  = ply:OnGround() or ply:WaterLevel() ~= 0
	local fast      = ply:GetVelocity():Length() > 100

	-- Drain while actively sprinting on the ground.
	if sprinting and moving and fast and grounded and not ply:InVehicle() then
		if ply.BurgerStamina > 0 then
			ply.BurgerStamina = math.Clamp(ply.BurgerStamina - dt * DRAIN_PER_SEC, 0, MAX)
			ply._StaminaNextRegen = CurTime() + REGEN_DELAY
		end
	end

	-- Underwater always delays regen.
	if ply:WaterLevel() == 3 then
		ply._StaminaNextRegen = CurTime() + REGEN_DELAY
	end

	-- Regenerate after the delay (continues even while holding sprint once exhausted,
	-- since sprint is blocked below anyway).
	if ply._StaminaNextRegen and CurTime() > ply._StaminaNextRegen then
		ply.BurgerStamina = math.Clamp(ply.BurgerStamina + dt * REGEN_PER_SEC, 0, MAX)
	end

	-- Enforce: latch "depleted" at 0, block sprint until recovered past the threshold.
	if ply.BurgerStamina <= 0 then ply._StaminaDepleted = true end
	if ply._StaminaDepleted then
		if ply.BurgerStamina >= RECOVER_THRESHOLD then
			ply._StaminaDepleted = false
		else
			cmd:RemoveKey(IN_SPEED)
		end
	end
end)

-- Throttled HUD sync to each owning client (~10 Hz; the HUD lerps so this looks smooth).
-- Only sends when the value actually moved, and skips anyone who has no bar to look at.
-- Previously this pushed to every player unconditionally — 320 messages/sec on a full
-- server, nearly all of them carrying an unchanged number.
timer.Create("BearStamina_HUDSync", 0.1, 0, function()
	for _, ply in ipairs(player.GetAll()) do
		if IsValid(ply) and ply.BurgerStamina and ply:Alive() and not ply:IsObserver() then
			local v = math.Round(ply.BurgerStamina, 1)
			if ply._StaminaLastSent ~= v then
				ply._StaminaLastSent = v
				net.Start("BearStamina_Update")
					net.WriteFloat(ply.BurgerStamina)
				net.Send(ply)
			end
		end
	end
end)

COREFW:Good("Stamina system loaded (server, authoritative)")
