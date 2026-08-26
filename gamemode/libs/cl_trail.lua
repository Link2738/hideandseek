--[[
	cl_trail.lua — trails, drawn per viewer.

	Two of them, pointing opposite ways:

	  SEEKERS    always, in this client's seeker colour. Shows where a seeker has BEEN, which
	             is different information from the outline showing where one IS -- a trail
	             through a room they have since left tells a hider that corner was just
	             swept, or that something is coming.

	  LAST HIDER when one hider is left, in this client's hider colour. The nudge that keeps
	             a round from stalling: a lead to follow rather than a position to walk to.

	Both respect depth, like the outline, so a trail behind a wall is not visible. You only
	ever read a trail in a space you could already see into.

	Every player sees both in the colours THEY chose. That is why this is not
	util.SpriteTrail: a server-side trail is one entity with one colour for the whole server,
	so "each client's chosen colour" is not something it can express.

	The server only says who is trailing, via the HAS_Trailing networked bool. Team decides
	which colour it wears, so seekers need no flag at all.
]]

if not CLIENT then return end

local MAT      = Material("trails/laser.vmt")
local LIFETIME = 1.75   -- seconds a point stays before it fades out entirely
local SAMPLE   = 0.05   -- seconds between recorded points
local WIDTH    = 8      -- units, at the head; tapers to nothing at the tail

-- One buffer per trailing player, keyed by entity. Points are {pos, time}.
local trails = {}

-- Who gets a trail: every seeker, plus whoever the server has flagged as the last hider.
--
-- Seekers are gated exactly like their outline is -- round live, blind over. A blind seeker
-- stands still at their spawn, so the trail would be a bright dot sitting on the one place
-- hiders most want to know about, handed to them during the window they are supposed to be
-- getting away in.
local function Trailing(ply)
	if not ply:Alive() then return false end

	if ply:Team() == TEAM_SEEK then
		return GetGlobalBool("InRound", false) and not HAS.SeekerBlind()
	end

	return ply:GetNWBool("HAS_Trailing", false)
end

-- Sampled on Think rather than per frame: at 0.05s the beam is already smooth, and a point
-- per frame would mean four times the geometry on a 240fps client for no visible gain.
local nextSample = 0

hook.Add("Think", "HAS_TrailSample", function()
	local now = CurTime()
	if now < nextSample then return end
	nextSample = now + SAMPLE

	for _, ply in ipairs(player.GetAll()) do
		if Trailing(ply) then
			local t = trails[ply]
			if not t then t = {} trails[ply] = t end
			t[#t + 1] = { pos = ply:WorldSpaceCenter(), time = now }
		elseif trails[ply] then
			-- Stopped trailing. The points are left to expire on their own rather than
			-- cleared, so the tail runs out behind them instead of vanishing mid-air the
			-- instant they are caught.
			local t = trails[ply]
			if #t == 0 then trails[ply] = nil end
		end
	end

	-- Drop expired points from the front. Done here rather than at draw time so a client
	-- that is not rendering the trail this frame still releases the memory.
	for ply, t in pairs(trails) do
		while t[1] and now - t[1].time > LIFETIME do table.remove(t, 1) end
		if #t == 0 and (not IsValid(ply) or not Trailing(ply)) then
			trails[ply] = nil
		end
	end
end)

-- Colour read live, per frame, from this client's own setting. The appearance menu mutates
-- that Color in place, so a change lands on the next frame with nothing to invalidate.
local col = Color(255, 255, 255, 255)

hook.Add("PostDrawTranslucentRenderables", "HAS_TrailDraw", function(bDepth, bSky, b3DSky)
	if bDepth or bSky or b3DSky then return end

	if not HASClientCFG then return end
	local seekCol = HASClientCFG.SeekerColourA
	local hideCol = HASClientCFG.RevealColourA
	if not (seekCol and hideCol) then return end

	local now = CurTime()
	render.SetMaterial(MAT)

	for ply, t in pairs(trails) do
		local n = #t
		if n >= 2 and IsValid(ply) then
			-- Colour by team, read live from this client's own settings. A player who is
			-- caught mid-trail has their tail change colour behind them, which is correct:
			-- the trail says what they are now.
			local src = (ply:Team() == TEAM_SEEK) and seekCol or hideCol
			render.StartBeam(n)
			for i = 1, n do
				local p = t[i]
				local age = (now - p.time) / LIFETIME

				-- Older points are both thinner and fainter, so the trail reads as a
				-- direction rather than a line somebody happens to be standing in.
				local frac = 1 - math.Clamp(age, 0, 1)
				col.r, col.g, col.b = src.r, src.g, src.b
				col.a = math.floor(255 * frac)

				render.AddBeam(p.pos, WIDTH * frac, i / n, col)
			end
			render.EndBeam()
		end
	end
end)

-- Nothing survives a round boundary. Points are keyed by entity and a player who
-- disconnects would otherwise keep their last trail pinned until the map changed.
hook.Add("OnRoundEnd", "HAS_TrailClear", function() trails = {} end)
hook.Add("EntityRemoved", "HAS_TrailClear", function(ent) trails[ent] = nil end)
