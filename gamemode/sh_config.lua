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
-- An AFK seeker is a dead round: nobody hides from someone who is not looking, and the
-- clock runs out every time. Checked once, this many seconds after the blind lifts.
HASCFG.SeekerAFKtime      = 40
HASCFG.RoundTime        = 60*4+30  -- round length (seconds)
HASCFG.RoundEndsTime    = 5        -- seconds to show win text
HASCFG.RoundLimit       = 8        -- rounds before mapvote
HASCFG.GameLength        = 40      -- total game length (minutes)

-- Models
-- The gamemode's default playermodel. One, not one per team.
--
-- Both teams wear the same thing: getting caught changes your role, not your body. You were
-- behind that crate a second ago and you still look like you. Bear Hunt needed two because
-- the bear had to be recognisable on sight; here the outline does that job, and it does it
-- without touching what anyone is wearing.
-- Zinnia was Bear Hunt's victim model, which makes it the right one to inherit: it is the
-- body most players there already associate with "running and hiding" rather than "hunting",
-- and now that a caught player keeps their model, the seeker wears it too.
HASCFG.DefaultModel = "models/gemboi/pokemon/zinnia/zinnia.mdl"

-- Movement
HASCFG.StepSize                  = 48    -- engine step-up height (default 18); higher = easier to walk over ledges/rough geo
HASCFG.AirAccelerate             = 500    -- sv_airaccelerate (default 10); 800 = proper surf feel
HASCFG.Gravity                   = 525    -- sv_gravity (default 600); lower = stay on ramps longer

-- Physics
HASCFG.RealisticFallDamage = false
-- Freeze cam on being caught: the camera locks onto whoever got you.
--
-- This said true while shared.lua hardcoded GM.EnableFreezeCam = false, so the config had
-- been claiming a feature was on that has been off the whole time. Now wired to this flag
-- for real, and defaulted to false so the behaviour is what it has actually been -- flip it
-- to true if you want it. FreezeCamTime was always live; it feeds DeathLingerTime.
HASCFG.FreezeCam        = false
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

-- Round shape
HASCFG.HideTime          = 20      -- seconds the seeker is blind while everyone hides
HASCFG.FirstCaughtSeeks  = true    -- the round's first catch seeks the next round
-- Seeker health and speed live on the class (player_class/seeker.lua), not here. There
-- used to be a second copy of both in this block, left over from Bear Hunt having two kinds
-- of bear, and the class OnSpawn applied them over the top of the class fields -- which
-- silently pinned seekers to hider run speed.
HASCFG.SeekerCatchDelay = 3       -- seconds before a newly-caught seeker can catch

-- How close a seeker must be for a click to land. Aimed, not proximity: the trace can
-- report a hit well beyond arm's reach, so this is what actually bounds the tag.
HASCFG.ClickRange = 100

-- Last hider. A trail and nothing else: see GM:CheckLastHider for why the HP, speed,
-- regen and through-wall reveal that used to come with this are gone.
HASCFG.LastHiderBonus      = 400            -- bonus points for surviving to the buzzer as the last one
HASCFG.LastHiderTrail      = true           -- leave a trail behind the last hider
HASCFG.LastHiderTrailColour = Color(255, 80, 80)

-- Seekers see hiders through walls in the closing seconds. Off: the round timer already
-- ends a stalled round, and a wallhack is a heavy answer to somebody wedged in a vent.
HASCFG.EndgameReveal = false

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
