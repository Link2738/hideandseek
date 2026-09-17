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
HASCFG.DefaultModel = "models/gemboi/alterno/zinnia/zinnia.mdl"

-- Movement
-- SHIPPED FALLBACKS ONLY. These four -- with JumpPower below -- are owner-tunable in game
-- via `has_movement`, and a saved setting overrides whatever is written here. They live in
-- the panel because they cannot be chosen by reading: you have to stand in the map and move
-- around while changing them, which editing this file and restarting is not.
--
-- What you set here is what a server sees before anyone has ever opened the panel.
HASCFG.StepSize                  = 48    -- engine step-up height (default 18); higher = easier to walk over ledges
HASCFG.AirAccelerate             = 500    -- sv_airaccelerate (default 10); high = free mid-air steering
HASCFG.Gravity                   = 525    -- sv_gravity (default 600); lower = longer jumps, more air time

-- Physics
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

-- Player speeds, taken from light_hide_and_seek.
--
-- The walk numbers matter more than they look. Stamina does not clamp speed -- it strips
-- IN_SPEED, so running out drops you to WALK speed, which makes walk speed the entire cost
-- of exhaustion. At the old 240 walk against 300 run that cost was 20% and stamina was
-- close to cosmetic; at 190 against 320 it is 41% and stamina is a resource you spend.
--
-- Slower walking also makes sneaking a decision. At 240 there was almost no reason to ever
-- stop sprinting.
--
-- The seeker advantage is +40 run rather than the +20 it briefly was. Worth remembering it
-- was +0 until recently -- a second config key was overwriting the class field -- so no
-- round has ever been played where seekers were meaningfully faster.
HASCFG.HiderSpeed       = 190
HASCFG.HiderRunSpeed    = 320
HASCFG.HiderDuckSpeed   = 0.4
HASCFG.SeekerWalkSpeed  = 200
HASCFG.SeekerRunSpeed   = 360
HASCFG.SeekerDuckSpeed  = 0.4

-- Jump and step live here as the SHIPPED values only. Both are owner-tunable in game and
-- an owner setting overrides what is written here -- see sv_movement.lua. These are the
-- fallback for a server that has never touched the panel.
HASCFG.JumpPower        = 250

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
HASCFG.HideTime          = 30      -- seconds the seeker is blind while everyone hides
HASCFG.FirstCaughtSeeks  = true    -- the round's first catch seeks the next round
-- Seeker health and speed live on the class (player_class/seeker.lua), not here. There
-- used to be a second copy of both in this block, left over from Bear Hunt having two kinds
-- of bear, and the class OnSpawn applied them over the top of the class fields -- which
-- silently pinned seekers to hider run speed.

-- How close a seeker must be for a click to land. Aimed, not proximity: the trace can
-- report a hit well beyond arm's reach, so this is what actually bounds the tag.
HASCFG.ClickRange = 100

-- Last hider. A trail and nothing else: see GM:CheckLastHider for why the HP, speed,
-- regen and through-wall reveal that used to come with this are gone.
HASCFG.LastHiderBonus      = 400            -- bonus points for surviving to the buzzer as the last one
-- Leave a trail behind the last hider. Its COLOUR is not here: each player sees it in the
-- hider colour they chose in the appearance menu, so there is no single value to set.
HASCFG.LastHiderTrail      = true

-- Seekers see hiders through walls in the closing seconds. Off: the round timer already
-- ends a stalled round, and a wallhack is a heavy answer to somebody wedged in a vent.
HASCFG.EndgameReveal = false

-- Survivor rewards: points for staying hidden
HASCFG.SurvivorPointsPerSec   = 1       -- points per second spent hidden
HASCFG.SurvivorFullRoundBonus = 300     -- bonus for lasting the whole round

-- Trail risk/reward: bonus points for wearing a trail (makes you easier to spot)
HASCFG.TrailRiskReward          = true
HASCFG.TrailMinTimeForBonus     = 30      -- seconds with trail before any bonus applies
HASCFG.TrailFullRoundMultiplier = 2.0     -- multiplier when trail worn the entire round
HASCFG.TrailMultiplierTiers     = { {1, 1.15}, {2, 1.30}, {3, 1.50}, {4, 1.75} }
HASCFG.TrailTauntBonusShort     = 10      -- extra taunt points (short) when wearing a trail
HASCFG.TrailTauntBonusLong      = 15      -- extra taunt points (long) when wearing a trail


-- Weapon whitelist: SWEPs that bypass pickup restrictions (e.g. pointshop items)
-- Add classnames like "weapon_myswep" here. Anything prefixed "ps_" is auto-allowed.
HASCFG.WeaponWhitelist = {


}

-- Non-player damage suppression (map trigger_hurt, env_fire, world, etc.)
-- Set true to BLOCK that damage type from all non-player sources.
HASCFG.SuppressFallDamage        = false  -- health damage from a fall (not the limp; that always applies)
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
