--[[
	Hide and Seek - PointShop module

	Read by the PointShop, not by the gamemode, and before the gamemode loads: plain values at
	the top level only. The contract is GAMEMODE_MODULES.md in the PointShop addon.
]]

return {
	-- Roles are ASSIGNED and CHURN. You start hiding, and the moment somebody touches you
	-- you are seeking, for the rest of the round.
	--
	-- Nothing can be gated on a team like that. Gating means the shop strips and swaps your
	-- model the instant your role changes, so getting caught would visibly transform you --
	-- and this gamemode's one rule is that being caught changes your role, not your body.
	teamGating = false,

	categories = {
		-- Seeker models are Bear Hunt content: they exist so a bear is recognisable on
		-- sight, which is a job the outline does here instead. Registering them would put
		-- a category in the shop whose entire purpose this gamemode has already solved
		-- another way, and would let a hider buy the thing that used to mean "hunting you".
		playermodels_bears = false,
	},

	-- GM:PlayerSpawn calls PS:PlayerReady once the player is set up. Being caught is a team
	-- change in place, with nothing to re-apply: no gating, so the same items stay legal.
	readySignal = true,

	-- Round rewards. Worded in lang/<code>/cl_*.lua.
	messages = {
		["has.stayed_hidden"]  = { "u", "s" },       -- points, trail message
		["has.everyone_found"] = {},
		["has.caught_payout"]  = { "u", "u", "s" },  -- seconds hidden, points, trail message
	},
}
