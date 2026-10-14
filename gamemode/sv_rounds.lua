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

-- Declared HERE, at the top, and used well below.
--
-- It was previously declared beside the tagging code, which sits AFTER PLAYER:Caught in
-- this file -- and a Lua local is not in scope above its own declaration. So Caught was
-- indexing a nil global, the file died on that line, and everything below it never loaded:
-- Caught itself, both tag hooks, CheckLastHider, and the trail functions. ChooseSeeker is
-- above the break, which is why rounds started and the blind worked while nothing could
-- ever be caught.
local PLAYER = FindMetaTable("Player")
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

	PS_BroadcastAnnouncement("ann.seeker_chosen", seeker:Nick(), blind)
	net.Start("HAS_SeekerState") net.WriteBool(true) net.Broadcast()

	-- Not loose until they can see. The catch Think is gated on this, so raising it now
	-- would let a blind seeker catch anyone who walked into them.
	HAS.SeekerReleased = false

	timer.Create("HAS_Unblind", blind, 1, function()
		if not (GAMEMODE and GAMEMODE:InRound()) then return end
		HAS.SeekerReleased = true

		for _, p in ipairs(team.GetPlayers(TEAM_SEEK)) do
			if IsValid(p) then p:EmitSound("coach/coach_attack_here.wav", 90, 100) end
		end
		PS_BroadcastAnnouncement("ann.seeker_can_see")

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

		local activePlayers = 0
		for _, p in ipairs(player.GetAll()) do
			if IsValid(p) and p:Team() ~= TEAM_SPECTATOR and p:Team() ~= TEAM_CONNECTING then
				activePlayers = activePlayers + 1
			end
		end
		if activePlayers <= 2 then return end

		-- Caught somebody, so plainly present, whatever the distance says.
		if team.NumPlayers(TEAM_SEEK) > 1 then return end
		if seeker:GetPos():Distance(startPos) > AFK_MOVE_TOLERANCE then return end

		COREFW:Dbg("ROUND", "Seeker AFK: " .. seeker:Nick())
		PS_BroadcastAnnouncement("ann.seeker_afk", seeker:Nick())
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
			local trailMsg = ""
			if TrailRisk and HASCFG.TrailRiskReward then
				TrailRisk.Finalize(self)
				local mult = TrailRisk.GetMultiplier(self, HASCFG)
				if mult > 1.0 then
					local bonus = math.floor(timePts * mult) - timePts
					timePts = timePts + bonus
					trailMsg = string.format(" (Trail bonus: x%.2f!)", mult)
				end
			end
			self:PS_GivePoints(timePts)
			self:PS_NotifyMsg("notify.caught_payout", math.floor(survived), timePts, trailMsg)
		end
	end
	self._HiddenSince = nil
	self._TrailRisk = nil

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
-- Touch a hider, or click one close enough. That is the whole mechanic.
--
-- It got away from me: five gates, two hooks, a line-of-sight trace, per-player cooldowns
-- and edge detection, none of which the addon has and any one of which could silently
-- refuse a catch. Stripped back to what it is supposed to do.
-- ============================================================================

-- 50 units. The addon uses 78; that was too generous here, where hiders walk slower and
-- there is no line-of-sight check to stop a catch landing through a thin wall.
local TOUCH_SQR = 50 * 50

local function CanSeek(ply)
	return IsValid(ply) and ply:Alive() and ply:Team() == TEAM_SEEK
end

local function CanHide(ply)
	return IsValid(ply) and ply:Alive() and ply:Team() == TEAM_HIDE
end

-- TOUCH
hook.Add("Think", "HAS_TagTouch", function()
	if not GAMEMODE:InRound() then return end
	if HAS.SeekerBlind() then return end

	local hiders = team.GetPlayers(TEAM_HIDE)
	if #hiders == 0 then return end

	for _, seeker in ipairs(team.GetPlayers(TEAM_SEEK)) do
		if CanSeek(seeker) then
			local pos = seeker:GetPos()
			for _, hider in ipairs(hiders) do
				if CanHide(hider) and pos:DistToSqr(hider:GetPos()) < TOUCH_SQR then
					hider:Caught(seeker)
				end
			end
		end
	end
end)

-- CLICK
hook.Add("KeyPress", "HAS_TagClick", function(ply, key)
	if key ~= IN_ATTACK then return end
	if not GAMEMODE:InRound() then return end
	if HAS.SeekerBlind() then return end
	if not CanSeek(ply) then return end

	local tr = ply:GetEyeTrace()
	local ent = tr.Entity
	if not CanHide(ent) then return end

	local range = HASCFG.ClickRange or 100
	if tr.StartPos:Distance(tr.HitPos) > range then return end

	ent:Caught(ply)
end)

-- Move a player to the other team, administratively.
--
-- PUBLIC, and the only supported way to do it from outside the gamemode -- ULX forceswap
-- calls this. Everything a team change has to touch is in one place so an admin command
-- cannot get a subset of it right.
--
-- In place, no respawn, because that is what PLAYER:Caught does. An admin swap that
-- teleported somebody across the map would behave differently from the mechanic it is
-- standing in for, and the difference would show up as "forceswap moved me" bug reports.
--
-- Not the same as Caught: no frag for anyone, no survival payout, and FirstCaught is left
-- alone. Being swapped by an admin is not being found, and it should not decide who seeks
-- next round.
function HAS.SwapTeam(ply, newTeam)
	if not IsValid(ply) then return false end
	if newTeam ~= TEAM_HIDE and newTeam ~= TEAM_SEEK then return false end

	local oldTeam = ply:Team()
	if oldTeam == newTeam then return false end

	-- The last-hider flag means "this specific player is the last one". It stops being true
	-- the moment they are not, and leaving it set would trail a hider who is one of several.
	-- Seekers trail on team alone, so clearing it costs them nothing.
	HAS.KillHiderTrail(ply)

	ply:SetTeam(newTeam)

	-- Apply the new team's class without respawning: the same pair of calls Caught makes,
	-- and the same pair a Spawn() would have made on the way past.
	ply:CheckPlayerClassOnSpawn()
	ply:OnSpawn()

	hook.Call("OnPlayerChangedTeam", GAMEMODE, ply, oldTeam, newTeam)

	if GAMEMODE:InRound() then
		-- Swapping somebody INTO the hiders means there may be more than one again, so the
		-- announcement is allowed to fire a second time. Without this a round that briefly
		-- had one hider would never announce another.
		if newTeam == TEAM_HIDE and team.NumPlayers(TEAM_HIDE) > 1 then
			LastHiderCalled = false
		end

		-- And swapping the last hider OUT ends the round, which nothing else would notice:
		-- round end is driven from Caught, and this is not that.
		GAMEMODE:CheckPlayerDeathRoundEnd()
	end

	return true
end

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

	-- Full stamina. Taken from the reference gamemode, and it is what keeps the trail from
	-- being purely a punishment: the last hider is about to be chased by everybody, so a
	-- full sprint is the difference between a chance and a formality.
	last.BurgerStamina = HASCFG.StaminaMax or 100

	-- One broadcast. The client draws the banner from it and prints the chat line, so the
	-- wording lives in the language file with everything else players read rather than
	-- being assembled server-side.
	net.Start("HAS_LastHider")
		net.WriteEntity(last)
	net.Broadcast()

	HAS.GiveHiderTrail(last)
end

-- Marking the last hider.
--
-- A networked bool and nothing else. The trail itself is drawn on each client, in that
-- client's own chosen hider colour -- see libs/cl_trail.lua.
--
-- It was a server-side util.SpriteTrail, which cannot work: a server entity has ONE colour
-- for the whole server, so "the colour each player picked" is not something it can express.
-- Everything else that marks a player in this gamemode is drawn per viewer for exactly this
-- reason, and the trail is no different.
function HAS.GiveHiderTrail(ply)
	if not HASCFG.LastHiderTrail then return end
	if not IsValid(ply) then return end
	ply:SetNWBool("HAS_Trailing", true)
end

function HAS.KillHiderTrail(ply)
	if IsValid(ply) then ply:SetNWBool("HAS_Trailing", false) end
end

hook.Add("PlayerDisconnected", "HAS_TrailCleanup", function(ply) HAS.KillHiderTrail(ply) end)
hook.Add("OnRoundEnd", "HAS_TrailCleanup", function()
	for _, p in ipairs(player.GetAll()) do HAS.KillHiderTrail(p) end
end)
