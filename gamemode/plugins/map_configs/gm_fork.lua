--[[
	map_configs/gm_fork.lua
	Per-map damage override for gm_fork.
	Loaded automatically by sv_map_cleanup.lua on InitPostEntity when this map is running.

	HOW TO USE:
	  Return a table with ONLY the BearCFG keys you want to override.
	  Any key not listed here falls back to sh_config.lua defaults.
	  Recognised keys (all match BearCFG field names in sh_config.lua):
	    SuppressFallDamage
	    SuppressTriggerHurt
	    SuppressFireDamage
	    SuppressExplosionDamage
	    SuppressDrownDamage
	    SuppressPoisonDamage
	    SuppressDoorCrush
	    SuppressWorldDamage
	    LogDamage

	EXAMPLE – gm_fork has a trigger_hurt kill-zone you WANT to keep lethal,
	          but otherwise inherits every other suppression from sh_config.lua:
]]
if not SERVER then return end

return {
	SuppressTriggerHurt = false,
}
