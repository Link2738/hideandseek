--[[
	sh_crouch_climb.lua
	Two movement helpers:
	  1. StepSize — lets players walk over ledges taller than default 18u
	  2. Crouch slope climb — when crouching into a steep slope (>46°),
	     nudge the player up+forward so they can inch over it.

	The slope climb runs in FinishMove (predicted/shared) — NO server guard.
	Both client and server must agree on the position change or rubberbanding occurs.
]]

-- =========================================================================
-- 1. STEP SIZE + AIR ACCELERATION  (server-only)
-- =========================================================================
if SERVER then
	hook.Add("InitPostEntity", "BearHuntMovementCVars", function()
		game.ConsoleCommand("sv_airaccelerate " .. (BearCFG.AirAccelerate or 800) .. "\n")
		game.ConsoleCommand("sv_gravity "        .. (BearCFG.Gravity        or 525) .. "\n")
		print("[BearHunt] sv_airaccelerate=" .. (BearCFG.AirAccelerate or 800) .. " sv_gravity=" .. (BearCFG.Gravity or 525))
	end)

	hook.Add("PlayerSpawn", "BearHuntApplyStepSize", function(ply)
		ply:SetStepSize(BearCFG.StepSize or 24)
	end)
end

-- =========================================================================
-- 2. SLOPE CLIMB  (shared — predicted on both client and server)
-- Holding jump while in the air nudges the player upward, letting them
-- inch up slopes and angled geometry.  Runs in Move (predicted) so
-- client and server stay in sync — no rubberbanding.
-- =========================================================================
hook.Add("Move", "BearHuntSlopeClimb", function(ply, mv)
	if not ply:Alive() then return end
	if ply:GetMoveType() ~= MOVETYPE_WALK then return end
	if bit.band(mv:GetButtons(), IN_JUMP) == 0 then return end
	if ply:OnGround() then return end

	mv:SetVelocity(mv:GetVelocity() + Vector(0, 0, 100) * FrameTime())
end)

print("[BearHunt] sh_crouch_climb loaded (" .. (SERVER and "SERVER" or "CLIENT") .. ")")