if not SERVER then return end

return {
	SuppressFallDamage      = false,  -- health damage from a fall
	SuppressTriggerHurt     = false,  -- trigger_hurt brush zones (incl. water kill zones)
	SuppressFireDamage      = false,   -- env_fire / ignite
	SuppressExplosionDamage = false,  -- explosion damage from non-player sources
	SuppressDrownDamage     = false,  -- drowning underwater
	SuppressPoisonDamage    = true,   -- poison/radiation
	SuppressDoorCrush       = true,   -- func_door / func_door_rotating crush
	SuppressWorldDamage     = true,   -- generic world crush (not doors)
}
