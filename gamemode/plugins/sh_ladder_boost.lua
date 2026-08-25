--[[
	sh_ladder_boost.lua
	Allows diagonal movement on ladders for faster climbing.
	Holding W+A, W+D, S+A, or S+D while on a ladder boosts climb speed.
	Uses Player:SetLadderClimbSpeed to directly set the engine climb rate.
]]

if not SERVER then return end

local BASE_SPEED     = 200   -- default Source ladder speed (u/s)
local DIAGONAL_SPEED = 282   -- sqrt(2) * 200, matches diagonal input vector magnitude

hook.Add("PlayerTick", "LadderDiagonalBoost", function(ply)
	if ply:GetMoveType() ~= MOVETYPE_LADDER then return end

	local cmd = ply:GetCurrentCommand()
	if not cmd then return end

	local buttons = cmd:GetButtons()
	local fwd   = bit.band(buttons, IN_FORWARD)   ~= 0
	local back  = bit.band(buttons, IN_BACK)      ~= 0
	local left  = bit.band(buttons, IN_MOVELEFT)  ~= 0
	local right = bit.band(buttons, IN_MOVERIGHT) ~= 0

	if (fwd or back) and (left or right) then
		ply:SetLadderClimbSpeed(DIAGONAL_SPEED)
	else
		ply:SetLadderClimbSpeed(BASE_SPEED)
	end
end)
