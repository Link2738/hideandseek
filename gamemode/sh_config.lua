--[[
	Bear vs. Victims v2 - Game Configuration
	Edit these values to customise your server.
]]

HASCFG = HASCFG or {}

-- Debug mode (prints verbose info to console – set false for production)
HASCFG.Debug = true

-- Language
HASCFG.ServerDefaultLang = "english"

-- Round timings
HASCFG.HideTime    = 20       -- seconds before HAS unfreezes
HASCFG.SeekerAFKtime      = 40       -- AFK timeout
HASCFG.RoundTime        = 60*4+30  -- round length (seconds)
HASCFG.RoundEndsTime    = 5        -- seconds to show win text
HASCFG.RoundLimit       = 8        -- rounds before mapvote
HASCFG.GameLength        = 40      -- total game length (minutes)

-- Models
HASCFG.HiderModel      = "models/gemboi/pokemon/zinnia/zinnia.mdl"
HASCFG.SeekerModel        = "models/gemboi/ssbu/ice_climbers/polar_bear.mdl"
-- Movement
HASCFG.StepSize                  = 48    -- engine step-up height (default 18); higher = easier to walk over ledges/rough geo
HASCFG.AirAccelerate             = 500    -- sv_airaccelerate (default 10); 800 = proper surf feel
HASCFG.Gravity                   = 525    -- sv_gravity (default 600); lower = stay on ramps longer

-- Physics
HASCFG.RealisticFallDamage = false
HASCFG.FreezeCam        = true
HASCFG.FreezeCamTime    = 5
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
-- All-or-nothing. A round that wants collision calls HAS.SetPlayerCollision(true), which
-- overrides this for the round and is cleared at round end. See PLAYER:ApplyCollisionRules
-- in shared.lua.
HASCFG.PlayerCollision = false
HASCFG.PlayerPushApart = false
HASCFG.SpectateOnlyOwnTeam = true
HASCFG.DisableSplashScreen = false

-- Player speeds. Kept per team on purpose: appearance is shared between the two, but a
-- seeker moving differently from a hider is the point.
HASCFG.HiderSpeed       = 240
HASCFG.HiderRunSpeed    = 300
HASCFG.HiderDuckSpeed   = 0.2
HASCFG.JumpPower        = 250
HASCFG.SeekerWalkSpeed  = 240
HASCFG.SeekerRunSpeed   = 320
HASCFG.SeekerDuckSpeed  = 0.2

-- Taunts
HASCFG.Taunts     = true
HASCFG.TauntsDir  = "bear/taunts"

-- HUD images (set false if you don't have custom materials)
HASCFG.HudImages     = true
HASCFG.EndRoundMusic = false

-- Stamina system (integrated BurgerStamina)
HASCFG.StaminaEnabled   = true       -- false to disable sprint stamina entirely
HASCFG.StaminaMax       = 100        -- max stamina pool
HASCFG.StaminaDecayMul  = 0.5        -- how fast stamina drains while sprinting
HASCFG.StaminaRegenMul  = 1          -- how fast stamina regenerates
HASCFG.StaminaRegenDelay = 1.25      -- seconds after sprinting before regen starts

-- Pointshop integration
HASCFG.TauntPoints      = true
HASCFG.ShortTauntPoints  = 5
HASCFG.LongTauntPoints   = 10
HASCFG.PSkey             = KEY_F8

-- Round shape
HASCFG.HideTime          = 20      -- seconds the seeker is blind while everyone hides
HASCFG.FirstCaughtSeeks  = true    -- the round's first catch seeks the next round
HASCFG.SeekerHP    = 100     -- seeker health
HASCFG.SeekerSpeed = 300     -- seeker run speed
HASCFG.SeekerCatchDelay = 3       -- seconds before a newly-caught seeker can catch

-- Last Hider
HASCFG.LastHiderBonus     = 400     -- bonus points for being the last hider at the buzzer
HASCFG.LastHiderPerBear   = 15      -- additional bonus points per alive seeker when it triggers
HASCFG.LastHiderSpeedBoost = 40      -- extra run speed for the last hider
HASCFG.LastHiderHP         = 200     -- health given to the last hider
HASCFG.LastHiderRegen      = 3       -- HP regen per second for the last hider
HASCFG.LastHiderRegenCap   = 200     -- max HP the regen can reach

-- Survivor rewards: points for staying hidden
HASCFG.SurvivorPointsPerSec   = 1       -- points per second spent hidden
HASCFG.SurvivorFullRoundBonus = 300     -- bonus for lasting the whole round


-- Weapon whitelist: SWEPs that bypass pickup restrictions (e.g. pointshop items)
-- Add classnames like "weapon_myswep" here. Anything prefixed "ps_" is auto-allowed.
HASCFG.WeaponWhitelist = {


}

-- Non-player damage suppression (map trigger_hurt, env_fire, world, etc.)
-- Set true to BLOCK that damage type from all non-player sources.
HASCFG.SuppressFallDamage        = false  -- fall damage (overrides RealisticFallDamage when true)
HASCFG.SuppressTriggerHurt       = true   -- trigger_hurt brush zones (incl. water kill zones)
HASCFG.SuppressFireDamage        = true   -- env_fire / ignite
HASCFG.SuppressExplosionDamage   = false  -- explosion damage from non-player sources
HASCFG.SuppressDrownDamage       = false   -- drowning underwater
HASCFG.SuppressPoisonDamage      = true   -- poison/radiation
HASCFG.SuppressDoorCrush         = true   -- func_door / func_door_rotating crush
HASCFG.SuppressWorldDamage       = true   -- generic world crush (not doors)

-- Permissions
CORE = CORE or {}
CORE.VIP_Groups   = { "vip", "vipmax", "megadonator", "trialmod_vip", "trialmod_vipmax", "trialmod_megadonator", 
                      "mod_vip", "mod_vipmax", "mod_megadonator", "headmod", "admin", "owner" }
CORE.ADMIN_Groups = { "trialmod", "trialmod_vip", "trialmod_vipmax", "trialmod_megadonator",
                      "mod", "mod_vip", "mod_vipmax", "mod_megadonator", 
                      "headmod", "admin", "owner" }
