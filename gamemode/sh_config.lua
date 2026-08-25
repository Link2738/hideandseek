--[[
	Bear vs. Victims v2 - Game Configuration
	Edit these values to customise your server.
]]

BearCFG = BearCFG or {}

-- Debug mode (prints verbose info to console – set false for production)
BearCFG.Debug = true

-- Language
BearCFG.ServerDefaultLang = "english"

-- Round timings
BearCFG.BearStuckTime    = 20       -- seconds before Bear unfreezes
BearCFG.BearAFKtime      = 40       -- AFK timeout
BearCFG.RoundTime        = 60*4+30  -- round length (seconds)
BearCFG.RoundEndsTime    = 5        -- seconds to show win text
BearCFG.RoundLimit       = 8        -- rounds before mapvote
BearCFG.GameLength        = 40      -- total game length (minutes)

-- Models
BearCFG.VictimModel      = "models/gemboi/pokemon/zinnia/zinnia.mdl"
BearCFG.BearModel        = "models/gemboi/ssbu/ice_climbers/polar_bear.mdl"
-- Movement
BearCFG.StepSize                  = 48    -- engine step-up height (default 18); higher = easier to walk over ledges/rough geo
BearCFG.AirAccelerate             = 500    -- sv_airaccelerate (default 10); 800 = proper surf feel
BearCFG.Gravity                   = 525    -- sv_gravity (default 600); lower = stay on ramps longer

-- Physics
BearCFG.RealisticFallDamage = false
BearCFG.FreezeCam        = true
BearCFG.FreezeCamTime    = 5
-- Player-vs-player physical interaction. Both default OFF.
--
-- Bears kill any victim they touch, so cross-team collision has no gameplay role, and
-- same-team collision is actively harmful — people body-block doorways and shove each
-- other off ledges. Kept as config rather than hardcoded so it can be turned back on for
-- a specific mechanic later without unpicking anything.
--
-- PlayerCollision  -- whether two players' hulls block each other at all
-- PlayerPushApart  -- the engine's SetAvoidPlayers separation force. This is NOT collision:
--                     it applies an impulse to shove overlapping players apart, and it is
--                     the more likely source of "players pushing each other" of the two.
--
-- All-or-nothing. A round that wants collision calls Bear.SetPlayerCollision(true), which
-- overrides this for the round and is cleared at round end. See PLAYER:ApplyCollisionRules
-- in shared.lua.
BearCFG.PlayerCollision = false
BearCFG.PlayerPushApart = false
BearCFG.SpectateOnlyOwnTeam = true
BearCFG.DisableSplashScreen = false

-- Player speeds
BearCFG.VictimsSpeed     = 240
BearCFG.VictimsRunSpeed  = 300
BearCFG.VictimsDuckSpeed = 0.2
BearCFG.JumpPower        = 250
BearCFG.BearSpeed        = 240
BearCFG.BearRunSpeed     = 320
BearCFG.BearDuckSpeed    = 0.2

-- Big map list (maps that get extra bears)
BearCFG.BigMaps = { "big_map", "another_big_map" }

-- Taunts
BearCFG.Taunts     = true
BearCFG.TauntsDir  = "bear/taunts"

-- HUD images (set false if you don't have custom materials)
BearCFG.HudImages     = true
BearCFG.EndRoundMusic = false

-- Stamina system (integrated BurgerStamina)
BearCFG.StaminaEnabled   = true       -- false to disable sprint stamina entirely
BearCFG.StaminaMax       = 100        -- max stamina pool
BearCFG.StaminaDecayMul  = 0.5        -- how fast stamina drains while sprinting
BearCFG.StaminaRegenMul  = 1          -- how fast stamina regenerates
BearCFG.StaminaRegenDelay = 1.25      -- seconds after sprinting before regen starts

-- Pointshop integration
BearCFG.TauntPoints      = true
BearCFG.ShortTauntPoints  = 5
BearCFG.LongTauntPoints   = 10
BearCFG.PSkey             = KEY_F8

-- Round shape
BearCFG.HideTime              = 12      -- seconds everyone gets to hide before the seeker is picked
BearCFG.InfectionConvertHP    = 100     -- seeker health
BearCFG.InfectionConvertSpeed = 300     -- seeker run speed
BearCFG.InfectionConvertDelay = 3       -- seconds before a newly-caught seeker can catch

-- Last Hider
BearCFG.InfectionLMSBonus     = 400     -- bonus points for being the last hider at the buzzer
BearCFG.InfectionLMSPerBear   = 15      -- additional bonus points per alive seeker when it triggers
BearCFG.InfectionLMSSpeedBoost = 40      -- extra run speed for the last hider
BearCFG.InfectionLMSHP         = 200     -- health given to the last hider
BearCFG.InfectionLMSRegen      = 3       -- HP regen per second for the last hider
BearCFG.InfectionLMSRegenCap   = 200     -- max HP the regen can reach

-- Survivor rewards: points for staying hidden
BearCFG.SurvivorPointsPerSec   = 1       -- points per second spent hidden
BearCFG.SurvivorFullRoundBonus = 300     -- bonus for lasting the whole round


-- Weapon whitelist: SWEPs that bypass pickup restrictions (e.g. pointshop items)
-- Add classnames like "weapon_myswep" here. Anything prefixed "ps_" is auto-allowed.
BearCFG.WeaponWhitelist = {


}

-- Non-player damage suppression (map trigger_hurt, env_fire, world, etc.)
-- Set true to BLOCK that damage type from all non-player sources.
BearCFG.SuppressFallDamage        = false  -- fall damage (overrides RealisticFallDamage when true)
BearCFG.SuppressTriggerHurt       = true   -- trigger_hurt brush zones (incl. water kill zones)
BearCFG.SuppressFireDamage        = true   -- env_fire / ignite
BearCFG.SuppressExplosionDamage   = false  -- explosion damage from non-player sources
BearCFG.SuppressDrownDamage       = false   -- drowning underwater
BearCFG.SuppressPoisonDamage      = true   -- poison/radiation
BearCFG.SuppressDoorCrush         = true   -- func_door / func_door_rotating crush
BearCFG.SuppressWorldDamage       = true   -- generic world crush (not doors)

-- Permissions
CORE = CORE or {}
CORE.VIP_Groups   = { "vip", "vipmax", "megadonator", "trialmod_vip", "trialmod_vipmax", "trialmod_megadonator", 
                      "mod_vip", "mod_vipmax", "mod_megadonator", "headmod", "admin", "owner" }
CORE.ADMIN_Groups = { "trialmod", "trialmod_vip", "trialmod_vipmax", "trialmod_megadonator",
                      "mod", "mod_vip", "mod_vipmax", "mod_megadonator", 
                      "headmod", "admin", "owner" }
