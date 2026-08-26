--[[
	Hide and Seek - Round System
	(was Bear Hunt's sv_infection.lua)

	This was Bear Hunt's *infection* system: a special round type that fired on a random
	roll, in which a hidden alpha emerged from the crowd and every victim it caught joined
	its side. It ran maybe one round in four.

	In Hide and Seek that is the whole game, so it stops being a mode. There is no pre-roll,
	no cooldown, no once-per-map limiter and no "normal round" to fall back to. Every round:
	everyone hides, one seeker is picked after a delay, and whoever is caught seeks with them
	until nobody is left hiding or the clock runs out.

	The old pair of mode globals is now one, SeekerChosen. The rename is not cosmetic. As a
	mode flag it answered "is this round special", but every read of it was really asking
	"does a seeker exist yet" — which the hiding window at the top of each round keeps as a
	genuine question even with the mode gone. Same value, honest name, and every guard that
	depends on it works unchanged.
]]

-- GLOBAL so init.lua's lifecycle hooks can see them across the include boundary.
-- Do NOT make these local.
SeekerChosen = false                   -- true once a seeker exists; false during the hiding window
LastHiderCalled = false                   -- has Last Hider been announced this round
local RoundLiveTime = 0                -- CurTime() when the seeker was picked (for survivor rewards)

-- Pick the round's seeker, at the top of the round, and blind them while everyone hides.
--
-- Exactly one, always. Bear Hunt scaled its bear count with the playercount because bears
-- were drawn before the round started and had to hold a whole map on their own. Here the
-- seeker pool grows by itself every time somebody is caught, so seeding more than one only
-- shortens the round.
--
-- This runs at round start rather than at the end of the hiding window, which is a change
-- from how the infection round it descends from worked. There the seeker was a surprise
-- that emerged from the crowd after a delay, and the delay was the suspense. Inherited
-- as-is that is strictly worse than the bear it replaced: the player about to be picked
-- spends the whole hiding window walking around with normal vision, watching where every
-- single hider goes, and only then finds out they are the one hunting. The hiding window
-- stops being a chance to hide and becomes a chance to be watched hiding.
--
-- So the seeker is picked first and blinded for the duration, which is the actual game:
-- somebody covers their eyes and counts while everybody else hides.
function ChooseSeeker()
	SeekerChosen = true
	LastHiderCalled = false

	local candidates = {}
	for _, p in ipairs(team.GetPlayers(TEAM_HIDE)) do
		if IsValid(p) and p:Alive() then
			table.insert(candidates, p)
		end
	end

	if #candidates == 0 then
		COREFW:Dbg("ROUND", "ERROR: No living hiders to pick as seeker!")
		SeekerChosen = false
		net.Start("HAS_SeekerState") net.WriteBool(false) net.Broadcast()

		-- Nobody to promote, so the round would run to the timer with no seeker at all and
		-- nobody able to catch anyone. Kick the round-end check instead of stranding it.
		timer.Simple(0.1, function()
			if GAMEMODE and GAMEMODE:InRound() then
				GAMEMODE:CheckPlayerDeathRoundEnd()
			end
		end)
		return
	end

	-- Whoever was caught first last round seeks this one, if they are still here and still
	-- playing. The standard playground rule, and it rewards nothing: being found first is
	-- not an achievement, which is exactly why it is a fair way to choose. It also means
	-- the person who spent the least time hiding last round gets the most agency in this
	-- one, so a bad round is over rather than compounding.
	local seeker
	if HASCFG.FirstCaughtSeeks and IsValid(GAMEMODE.FirstCaught)
		and GAMEMODE.FirstCaught:Team() == TEAM_HIDE and GAMEMODE.FirstCaught:Alive() then
		seeker = GAMEMODE.FirstCaught
		COREFW:Dbg("ROUND", "Seeker is last round's first catch: " .. seeker:Nick())
	else
		seeker = candidates[math.random(#candidates)]
		COREFW:Dbg("ROUND", "Seeker drawn at random: " .. seeker:Nick())
	end
	GAMEMODE.FirstCaught = nil

	-- Onto the seeker team and respawned at a seeker spawn rather than left standing where
	-- they were. They cannot see it happen, but the hiders can: a seeker who starts in the
	-- middle of the pack tells everyone standing near them exactly where the hunt begins.
	seeker:SetTeam(TEAM_SEEK)
	seeker:Spawn()

	-- Blind them for the hiding window. Bear Hunt froze its bear instead, which sounds
	-- equivalent and is not: a frozen bear still has a camera, so it spends the countdown
	-- watching people pick hiding places it can walk straight to. Taking the picture away
	-- is the part that matters; movement is stopped too (see GM:StartCommand) because a
	-- blind player wandering into the map is only funny once.
	local blind = HASCFG.HideTime or 12
	SetGlobalFloat("BlindEndTime", CurTime() + blind)

	PrintMessage(HUD_PRINTTALK, seeker:Nick() .. " is seeking, and is blind for " .. blind .. " seconds. Hide.")
	net.Start("HAS_SeekerState") net.WriteBool(true) net.Broadcast()

	-- Not loose until they can see. The catch Think is gated on this, so raising it now
	-- would let a blind seeker catch anyone who walked into them.
	HAS.SeekerReleased = false

	timer.Create("HAS_Unblind", blind, 1, function()
		if not (GAMEMODE and GAMEMODE:InRound()) then return end
		HAS.SeekerReleased = true

		for _, p in ipairs(team.GetPlayers(TEAM_SEEK)) do
			if IsValid(p) then p:EmitSound("npc/roller/mine/rmine_blip3.wav", 90, 100) end
		end
		PrintMessage(HUD_PRINTTALK, "The seeker can see. Good luck.")

		StartAFKWatch(seeker)

		hook.Call("HASSeekerReleased")
		BroadcastLua("hook.Call('HASSeekerReleased')")
	end)

	-- Mark the start of the hunt for survivor reward tracking.
	--
	-- `or CurTime()` rather than a plain assignment, because ChooseSeeker can now run a
	-- second time mid-round when the first seeker goes AFK. Overwriting here would restart
	-- every hider's survival clock and quietly bill them for the time they had already
	-- banked, for something somebody else did. Round boundaries clear the field (see
	-- OnRoundEnd), so this only ever preserves within a round.
	RoundLiveTime = CurTime()
	for _, v in ipairs(team.GetPlayers(TEAM_HIDE)) do
		if IsValid(v) and v:Alive() then
			v._HiddenSince = v._HiddenSince or CurTime()
		end
	end

	-- Handles the two-player case, where picking the seeker leaves exactly one hider.
	timer.Simple(0.5, function()
		if GAMEMODE then GAMEMODE:CheckLastHider() end
	end)
end

-- Watch the round's first seeker for not moving.
--
-- The config value and both translated strings for this survived the merge that folded the
-- Fretta base into the gamemode; the code that read them did not. It sat as a knob claiming
-- a 40-second AFK timeout and two strings describing a kick that never happened, which is
-- worse than not having the feature -- anyone reading sh_config.lua would reasonably assume
-- it worked.
--
-- Only the round's first seeker is watched. Anyone caught later has been playing by
-- definition, and their idle time is not what stalls a round.
--
-- Position is sampled when the blind lifts rather than at round start, because until then
-- the seeker is deliberately unable to move and would fail any movement test.
--
-- ONE JUDGEMENT CALL, flag it if you disagree: an AFK seeker is replaced, not just removed.
-- Sending them to spectators alone would leave nobody seeking and hand the hiders a free
-- win on the clock -- the exact outcome the feature exists to prevent. So a fresh seeker is
-- drawn from the hiders and the round carries on.
local AFK_MOVE_TOLERANCE = 64  -- units; a seeker who has moved less than this has not played

function StartAFKWatch(seeker)
	timer.Remove("HAS_AFKCheck")
	if not IsValid(seeker) then return end

	local timeout = HASCFG.SeekerAFKtime or 0
	if timeout <= 0 then return end

	local startPos = seeker:GetPos()

	timer.Create("HAS_AFKCheck", timeout, 1, function()
		if not (GAMEMODE and GAMEMODE:InRound()) then return end
		if not IsValid(seeker) or seeker:Team() ~= TEAM_SEEK then return end

		-- Caught somebody, so plainly present, whatever the distance says.
		if team.NumPlayers(TEAM_SEEK) > 1 then return end
		if seeker:GetPos():Distance(startPos) > AFK_MOVE_TOLERANCE then return end

		COREFW:Dbg("ROUND", "Seeker AFK: " .. seeker:Nick())
		PrintMessage(HUD_PRINTTALK, seeker:Nick() .. " " .. (HASLang.seekerAFK or "was AFK."))
		seeker:SetTeam(TEAM_SPECTATOR)
		GAMEMODE:PlayerSpawnAsSpectator(seeker)

		-- Draw a replacement so the round is still a game. ChooseSeeker re-blinds, which is
		-- right: the new seeker has been hiding and knows where people are.
		if team.NumPlayers(TEAM_HIDE) > 1 then
			ChooseSeeker()
		else
			GAMEMODE:CheckPlayerDeathRoundEnd()
		end
	end)
end

-- ============================================================================
-- BEING CAUGHT
-- ============================================================================

-- A hider becomes a seeker. In place, with no death involved.
--
-- This replaces the inherited Bear Hunt path, which routed every catch through lethal
-- damage: the seeker class Think dealt 10,000 damage to anyone within 65 units, the hider
-- died, and PlayerDeathThink respawned them on the seeker team at the position they died.
-- It worked, and it produced a death sound, a ragdoll, a black frame and a respawn every
-- single time somebody was tagged.
--
-- Ported from light_hide_and_seek, which never kills anyone: every player is in god mode
-- from spawn, so being caught is a team change where you stand. You keep running, you are
-- just running for the other side now. That is most of the difference in feel, and it also
-- removes three things that can go wrong -- death, respawn, and restoring the position --
-- from the most common event in the game.

function PLAYER:Caught(seeker)
	if self:Team() ~= TEAM_HIDE then return end
	if not GAMEMODE:InRound() then return end

	COREFW:Dbg("ROUND", "Caught: " .. self:Nick() .. " by " ..
		(IsValid(seeker) and seeker:Nick() or "?"))

	-- Checked BEFORE the team change and excluding this player: at this instant they are
	-- still on the hider team and would count themselves among the survivors.
	GAMEMODE:CheckLastHider(self)

	-- First catch of the round seeks the next one.
	if not IsValid(GAMEMODE.FirstCaught) then
		GAMEMODE.FirstCaught = self
		COREFW:Dbg("ROUND", "First catch of the round: " .. self:Nick())
	end

	-- Their trail goes with them. Left alive it would keep drawing off a seeker.
	HAS.KillHiderTrail(self)

	-- Time spent hidden pays out here rather than in DoPlayerDeath, which no longer runs
	-- for a catch.
	if self._HiddenSince and self.PS_GivePoints then
		local survived = CurTime() - self._HiddenSince
		local timePts = math.floor(survived * (HASCFG.SurvivorPointsPerSec or 1))
		if timePts > 0 then
			self:PS_GivePoints(timePts)
			self:PS_Notify("Stayed hidden " .. math.floor(survived) .. "s! +" .. timePts .. " points")
		end
	end
	self._HiddenSince = nil

	self:SetTeam(TEAM_SEEK)

	-- The class carries the speeds, and nothing has respawned to apply them.
	-- CheckPlayerClassOnSpawn picks up the new team's class and OnSpawn pushes its fields
	-- onto the player -- the same calls a respawn would have made, without the respawn.
	self:CheckPlayerClassOnSpawn()
	self:OnSpawn()

	-- Frag to whoever tagged them.
	if IsValid(seeker) and seeker:IsPlayer() then
		seeker:AddFrags(1)
	end
	self:AddDeaths(1)

	net.Start("HAS_Caught")
		net.WriteEntity(self)
	net.Broadcast()

	hook.Run("HASPlayerCaught", seeker, self)

	-- Round end is driven from here now. Nobody dies, so the PostPlayerDeath hook that used
	-- to drive it never fires for a catch -- without this, tagging the last hider would leave
	-- the round running to the clock with nobody left to find.
	GAMEMODE:CheckPlayerDeathRoundEnd()
end

-- ============================================================================
-- TAGGING
--
-- Two ways to catch somebody, both from light_hide_and_seek, and the first one is the one
-- that matters. I ported only the second on the first pass, which made catching feel like
-- threading a needle -- the addon is not precise at all.
--
--   TOUCH    automatic, no input. Any hider within TOUCH_RANGE with a clear line from the
--            seeker's chest to theirs is caught. This is what "catching" actually feels
--            like in the addon: you run into someone and they are yours.
--
--   CLICK    aimed, on attack, out to HASCFG.ClickRange. Extra reach on top of touch, for
--            the hider who is a stride further away than your body can get to.
--
-- The line-of-sight check is what separates this from Bear Hunt's original proximity catch,
-- which was pure distance and would take somebody through a thin wall.
-- ============================================================================

local PLAYER = FindMetaTable("Player")

-- 78 units, matching the addon's 6084 squared. Roughly "we are occupying the same doorway".
local TOUCH_RANGE_SQR = 78 * 78

-- Chest height, standing or crouched. Traced chest-to-chest rather than eye-to-eye because
-- eyes are near the top of the hull, where a low ceiling or a doorframe clips the line
-- between two people who are plainly touching.
local function ChestPos(ply)
	return ply:GetPos() + Vector(0, 0, ply:Crouching() and 32 or 52)
end

-- Clear line between two players, ignoring other players.
--
-- Players are filtered out deliberately: a third person standing between a seeker and a
-- hider should not shield them, or a crowd would make catching random. Only world geometry
-- and props block.
local losTrace = { output = {}, mask = MASK_SOLID }

local function CanReach(seeker, hider)
	losTrace.start  = ChestPos(seeker)
	losTrace.endpos = ChestPos(hider)
	losTrace.filter = player.GetAll()
	util.TraceLine(losTrace)
	return not losTrace.output.Hit
end

-- Shared by both paths, so the rules for who may catch whom live in one place.
local function MayCatch(seeker)
	if not IsValid(seeker) or not seeker:Alive() then return false end
	if not GAMEMODE:InRound() then return false end
	if seeker:Team() ~= TEAM_SEEK then return false end

	-- A blind seeker cannot see who is in front of them. Catching on touch while blind would
	-- make the hiding window a lottery for whoever walked past.
	if HAS.SeekerBlind() then return false end

	-- The grace period a freshly-caught seeker serves before catching in turn.
	if not seeker.CanCatch then return false end
	return true
end

local function IsCatchable(hider)
	return IsValid(hider) and hider:Alive()
		and hider:Team() == TEAM_HIDE
		and hider:GetObserverMode() == OBS_MODE_NONE
end

-- ---------------------------------------------------------------------------
-- TOUCH
-- ---------------------------------------------------------------------------

-- Runs on Think, but only builds anything when there is a seeker who could actually catch.
-- Between rounds and during the hiding window this costs one InRound check.
local seekScratch, hideScratch = {}, {}

hook.Add("Think", "HAS_TouchTag", function()
	if not GAMEMODE:InRound() then return end
	if HAS.SeekerBlind() then return end

	local nS, nH = 0, 0
	for _, p in ipairs(player.GetAll()) do
		if MayCatch(p) then nS = nS + 1 seekScratch[nS] = p
		elseif IsCatchable(p) then nH = nH + 1 hideScratch[nH] = p end
	end
	for i = nS + 1, #seekScratch do seekScratch[i] = nil end
	for i = nH + 1, #hideScratch do hideScratch[i] = nil end

	if nS == 0 or nH == 0 then return end

	for i = 1, nS do
		local seeker = seekScratch[i]
		local sPos = seeker:GetPos()

		for j = 1, nH do
			local hider = hideScratch[j]

			-- Distance first: the trace is the expensive half and most pairs are nowhere
			-- near each other.
			if IsValid(hider) and hider:Team() == TEAM_HIDE
				and sPos:DistToSqr(hider:GetPos()) <= TOUCH_RANGE_SQR
				and CanReach(seeker, hider)
			then
				hider:ViewPunch(Angle(8, math.random(-16, 16), 0))
				seeker:ViewPunch(Angle(-1, 0, 0))
				hider:Caught(seeker)
			end
		end
	end
end)

-- ---------------------------------------------------------------------------
-- CLICK
-- ---------------------------------------------------------------------------

-- StartCommand rather than KeyPress: the active weapon can consume IN_ATTACK before
-- KeyPress sees it, and which weapon a player holds is PointShop's business, not ours.
-- StartCommand reads the raw usercmd, so this fires whatever is in their hands.
local attackHeld, nextClick = {}, {}

hook.Add("StartCommand", "HAS_ClickTag", function(ply, cmd)
	if not IsValid(ply) then return end
	local id = ply:EntIndex()
	local down = cmd:KeyDown(IN_ATTACK)

	if not down then attackHeld[id] = false return end
	if attackHeld[id] then return end
	attackHeld[id] = true

	if not MayCatch(ply) then return end

	if nextClick[id] and CurTime() < nextClick[id] then return end
	nextClick[id] = CurTime() + 0.25

	ply:ViewPunch(Angle(-1, 0, 0))

	local tr = ply:GetEyeTrace()
	local ent = tr.Entity
	if not IsCatchable(ent) then return end

	local range = HASCFG.ClickRange or 100
	if tr.StartPos:DistToSqr(tr.HitPos) > range * range then return end

	ent:ViewPunch(Angle(8, math.random(-16, 16), 0))
	ent:Caught(ply)
end)

hook.Add("PlayerDisconnected", "HAS_TagCleanup", function(ply)
	local id = ply:EntIndex()
	attackHeld[id] = nil
	nextClick[id] = nil
end)

-- Is there exactly one hider left, and if so, mark them.
--
-- excludePlayer: the player currently being caught, who is still on TEAM_HIDE at the moment
-- this runs and would otherwise be counted as one of the survivors.
--
-- Bear Hunt made this moment into a hero turn: the last victim got 200hp, a speed boost, HP
-- regen, an ammo resupply, a points jackpot scaled by the number of bears, and a permanent
-- through-wall view of every one of them. That is the shape of a horde shooter's last
-- stand, and it is exactly wrong here. The last hider is not making a stand, they are
-- hiding, and buffing them fights the seekers who have already done the work.
--
-- What is actually needed is the opposite: a nudge toward finishing the round. So the last
-- hider gets a trail and nothing else.
--
-- A trail rather than a reveal, on purpose. A reveal shows the seekers where the last hider
-- IS, which is the round being over with extra steps. A trail shows where they have BEEN --
-- a lead to follow, which still has to be followed, and which is worth nothing at all if
-- they stay still. It helps a stalled round without deciding it.
function GM:CheckLastHider(excludePlayer)
	if not SeekerChosen or LastHiderCalled then return end

	local alive = {}
	for _, v in ipairs(team.GetPlayers(TEAM_HIDE)) do
		if v ~= excludePlayer and v:Alive() and not v:IsObserver() then
			table.insert(alive, v)
		end
	end

	if #alive ~= 1 then return end

	local last = alive[1]
	LastHiderCalled = true
	COREFW:Dbg("ROUND", "Last hider: " .. last:Nick())

	net.Start("HAS_LastHider")
		net.WriteEntity(last)
	net.Broadcast()

	PrintMessage(HUD_PRINTTALK, last:Nick() .. " is the last hider.")
	HAS.GiveHiderTrail(last)
end

-- The last hider's trail.
--
-- Server-side, so every client renders it without any of the aura's per-frame collection,
-- occlusion tracing and render-state juggling. One call, and the engine does the rest.
function HAS.GiveHiderTrail(ply)
	if not HASCFG.LastHiderTrail then return end
	if not IsValid(ply) then return end

	HAS.KillHiderTrail(ply)
	ply.HiderTrail = util.SpriteTrail(ply, 0, HASCFG.LastHiderTrailColour,
		true, 8, 0, 1.75, 0.01, "trails/laser.vmt")
end

-- Killing it takes both calls, in this order.
--
-- Fire("Kill") tells the engine to stop the sprite; Remove() drops the entity. Doing only
-- the second leaves the trail hanging in the world with nothing attached to it, which is
-- the failure the reference implementation guards against in all four places it removes
-- one -- and it is not obvious enough to be safe to rediscover, so it lives in one function
-- that every caller goes through.
function HAS.KillHiderTrail(ply)
	if not IsValid(ply) or not IsValid(ply.HiderTrail) then
		if IsValid(ply) then ply.HiderTrail = nil end
		return
	end
	ply.HiderTrail:Fire("Kill", 0, 0)
	ply.HiderTrail:Remove()
	ply.HiderTrail = nil
end

-- Every way the trail can stop being wanted. Caught is handled where the catch is, in
-- init.lua's PlayerDeathThink.
hook.Add("PlayerDisconnected", "HAS_TrailCleanup", function(ply) HAS.KillHiderTrail(ply) end)
hook.Add("OnRoundEnd", "HAS_TrailCleanup", function()
	for _, p in ipairs(player.GetAll()) do HAS.KillHiderTrail(p) end
end)
