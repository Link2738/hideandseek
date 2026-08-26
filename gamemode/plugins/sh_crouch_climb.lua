--[[
	sh_crouch_climb.lua
	Two movement helpers:
	  1. StepSize and air control — MOVED to sv_movement.lua, see below
	  2. Crouch slope climb — when crouching into a steep slope (>46°),
	     nudge the player up+forward so they can inch over it.

	The slope climb runs in FinishMove (predicted/shared) — NO server guard.
	Both client and server must agree on the position change or rubberbanding occurs.
]]

-- =========================================================================
-- 1. STEP SIZE + AIR ACCELERATION  --  MOVED
--
-- These lived here and read HASCFG at spawn and at InitPostEntity. They are owner-tunable
-- in game now, so sv_movement.lua owns them: it holds the live values, applies them to
-- everyone on change, and persists them. HASCFG is still the shipped fallback for a server
-- that has never opened the panel.
--
-- Leaving a copy here would have meant two writers for one setting, with the winner
-- decided by hook order.
-- =========================================================================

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