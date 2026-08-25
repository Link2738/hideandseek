-- Server-side MapVote

if CLIENT then return end

-- mapvote_shared.lua is already included by shared.lua before this file

local MapVote = MapVote

-- ============================================================================
-- BAN LIST PERSISTENCE
-- ============================================================================

function MapVote:LoadBanList()
	if not file.Exists("bear_mapvote", "DATA") then file.CreateDir("bear_mapvote") end
	if file.Exists("bear_mapvote/banlist.txt", "DATA") then
		self.banList = util.JSONToTable(file.Read("bear_mapvote/banlist.txt", "DATA")) or {}
	else
		self.banList = {}
	end
end

function MapVote:SaveBanList()
	if not self.banList then return end
	if not file.Exists("bear_mapvote", "DATA") then file.CreateDir("bear_mapvote") end
	file.Write("bear_mapvote/banlist.txt", util.TableToJSON(self.banList))
end

function MapVote:BanMapForRounds(mapName, rounds)
	if not self.banList then self:LoadBanList() end
	self.banList[mapName] = rounds
	self:SaveBanList()
end

function MapVote:UpdateBanList()
	if not self.banList then return end
	for k, v in pairs(self.banList) do
		self.banList[k] = v - 1
		if self.banList[k] <= 0 then self.banList[k] = nil end
	end
	self:SaveBanList()
end

function MapVote:IsMapBanned(mapName)
	if not self.banList then self:LoadBanList() end
	return self.banList[mapName] and self.banList[mapName] > 0
end

-- ============================================================================
-- MAP SELECTION
-- ============================================================================

function MapVote:GetRandomMapsForVote()
	-- Count non-spectator players
	local playerCount = 0
	for _, ply in ipairs(player.GetAll()) do
		if IsValid(ply) then
			if ply:IsBot() then
				playerCount = playerCount + 1
			else
				local spec = ply:Team() == TEAM_SPECTATOR or ply:Team() == TEAM_UNASSIGNED
				local want = ply:GetInfoNum("bear_spectate", 0) == 1
				if not spec and not want then playerCount = playerCount + 1 end
			end
		end
	end
	
	-- Select appropriate map pool based on player count
	local mapPool = {}
	if playerCount <= (MapVoteCFG.SmallMapMaxPlayers or 10) then
		-- Small server: only show small maps
		mapPool = MapVoteCFG.SmallMaps or {}
		COREFW:Dbg("MAPVOTE", "Player count " .. playerCount .. " - using SMALL maps pool")
	else
		-- Medium/Large server: show medium and large maps
		mapPool = table.Copy(MapVoteCFG.MediumMaps or {})
		table.Add(mapPool, MapVoteCFG.LargeMaps or {})
		COREFW:Dbg("MAPVOTE", "Player count " .. playerCount .. " - using MEDIUM/LARGE maps pool")
	end
	
	-- Fallback to legacy Maps table if size categories not configured
	if #mapPool == 0 then
		mapPool = MapVoteCFG.Maps or {}
		COREFW:Dbg("MAPVOTE", "No size-based map pool found, using legacy Maps table")
	end
	
	-- Filter out banned maps
	local avail = {}
	for _, m in ipairs(mapPool) do
		if not self:IsMapBanned(m) then table.insert(avail, m) end
	end
	
	-- If all maps in pool are banned, use full pool
	if #avail == 0 then
		avail = table.Copy(mapPool)
		COREFW:Dbg("MAPVOTE", "All maps in pool are banned, using full pool")
	end
	
	-- Randomly select maps for vote
	local sel = {}
	local num = math.min(MapVoteCFG.MapsPerVote, #avail)
	for i = 1, num do
		local r = math.random(#avail)
		table.insert(sel, avail[r])
		table.remove(avail, r)
	end
	
	COREFW:Dbg("MAPVOTE", "Selected " .. #sel .. " maps for vote from pool of " .. #mapPool)
	return sel
end

-- ============================================================================
-- START / END VOTE
-- ============================================================================

function MapVote:Start()
	COREFW:Dbg("MAPVOTE", "MapVote:Start() called")
	self:Reset()
	self:LoadBanList()

	self.maps = self:GetRandomMapsForVote()
	self.active = true
	self.voteStartTime = CurTime()

	net.Start("MapVote.Start")
		net.WriteUInt(MapVoteCFG.VoteDuration, 16)
		net.WriteUInt(#self.maps, 8)
		for _, m in ipairs(self.maps) do net.WriteString(m) end
	net.Broadcast()

	timer.Create("MapVote_EndVote", MapVoteCFG.VoteDuration, 1, function() self:EndVote() end)
end

function MapVote:EndVote()
	if not self.active then return end
	self.active = false

	local winIdx = self:GetWinner()
	local winMap = self.maps[winIdx]
	COREFW:Dbg("MAPVOTE", "Vote ended, winner: " .. tostring(winMap) .. " (idx " .. winIdx .. ")")

	self:BanMapForRounds(winMap, MapVoteCFG.RevoteBanRounds)
	self:UpdateBanList()

	net.Start("MapVote.End")
		net.WriteString(winMap)
		net.WriteUInt(winIdx, 8)
	net.Broadcast()

	timer.Simple(5, function()
		game.ConsoleCommand("changelevel " .. winMap .. "\n")
	end)
end

-- ============================================================================
-- NET RECEIVE
-- ============================================================================

net.Receive("MapVote.Vote", function(_, ply)
	if not IsValid(ply) then return end
	if not MapVote.active then return end
	local idx = net.ReadUInt(8)
	if idx < 1 or idx > #MapVote.maps then return end

	MapVote:SetPlayerVote(ply, idx)

	net.Start("MapVote.UpdateVotes")
		net.WriteEntity(ply)
		net.WriteUInt(idx, 8)
	net.Broadcast()
end)

-- Init ban list on load
MapVote:LoadBanList()
