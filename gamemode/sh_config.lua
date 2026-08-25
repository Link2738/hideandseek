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

-- Infection system
BearCFG.InfectionChance       = 25      -- % chance each round is an infection round (1-100)
BearCFG.InfectionCooldown     = 1       -- minimum rounds between infection rounds (0 = can happen back-to-back)
BearCFG.InfectionGuarantee    = 4       -- guarantee an infection round every N rounds (0 = never force)
BearCFG.InfectionAlphaHP      = 200     -- Alpha infected (original bear) health
BearCFG.InfectionAlphaSpeed   = 350     -- Alpha infected run speed
BearCFG.InfectionAlphaScale        = 1.25 -- alpha model scale before its first kill
BearCFG.InfectionAlphaScaleShrunk  = 1.0  -- alpha model scale after first blood (= normal bear)
BearCFG.InfectionAlphaShrinkTime   = 0.5  -- seconds the shrink lerp takes
BearCFG.InfectionConvertHP    = 100     -- Converted infected health
BearCFG.InfectionConvertSpeed = 300     -- Converted infected run speed
BearCFG.InfectionConvertDelay = 3       -- seconds before a newly-converted infected can catch
BearCFG.InfectionAlphaDelay   = 12      -- seconds into the round before alpha emerges from the crowd
BearCFG.InfectionLMSBonus     = 400     -- bonus points for Last Man Standing
BearCFG.InfectionLMSPerBear   = 15      -- additional bonus points per alive bear when LMS triggers
BearCFG.InfectionLMSSpeedBoost = 40      -- extra run speed for LMS
BearCFG.InfectionLMSHP         = 200     -- health given to LMS
BearCFG.InfectionLMSRegen      = 3       -- HP regen per second for LMS
BearCFG.InfectionLMSRegenCap   = 200     -- max HP the regen can reach
BearCFG.InfectionDamageMul    = 2.0     -- damage multiplier for victim weapons during infection
BearCFG.InfectionSMGAmmo      = 60      -- starting SMG ammo for victims in infection
BearCFG.InfectionShotgunAmmo  = 32      -- starting shotgun ammo for victims in infection
BearCFG.InfectionSMGDropChance = 35     -- % chance a bear death drops SMG ammo (0-100)

-- Survivor rewards: points for lasting during infection
BearCFG.SurvivorPointsPerSec   = 1       -- points per second survived during infection
BearCFG.SurvivorFullRoundBonus = 300     -- bonus for surviving the FULL infection round
BearCFG.SurvivorKillPoints     = 25      -- bonus for each bear kill during infection

-- Second Wind: bears get a buff in the last minute if they're outnumbered
BearCFG.SecondWindTime         = 60     -- seconds before round end to check for second wind
BearCFG.SecondWindRatio        = 0.4    -- bear ratio threshold (bears/total alive). Below this = triggered
BearCFG.SecondWindSpeedBoost   = 50     -- extra run speed added to all bears
BearCFG.SecondWindHPRegen      = 5      -- HP regenerated per second during second wind
BearCFG.SecondWindMaxHP        = 50     -- max bonus HP bears can regen above their class HP

-- Bear abilities
BearCFG.BearLeapForce          = 200    -- upward + forward launch force for leap
BearCFG.BearLeapCooldown       = 8      -- seconds between leaps
BearCFG.BearRoarCooldown       = 15     -- seconds between roars
BearCFG.BearRoarRadius         = 2000   -- units: reveals victims within this range
                                        -- 800 was roughly a large room; 2000 covers most
                                        -- of a mid-size map from a central position.
BearCFG.BearRoarRevealTime     = 4      -- seconds victims are highlighted after roar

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
