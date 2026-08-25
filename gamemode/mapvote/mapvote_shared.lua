-- MapVote Shared Code

if SERVER then
	util.AddNetworkString("MapVote.Start")
	util.AddNetworkString("MapVote.Vote")
	util.AddNetworkString("MapVote.End")
	util.AddNetworkString("MapVote.UpdateVotes")
end

MapVote = MapVote or {}
-- FIX: Guard with `or {}` to prevent data wipe on hot-reload during an active vote
MapVote.votes = MapVote.votes or {}
MapVote.active = MapVote.active or false
MapVote.maps = MapVote.maps or {}

function MapVote:Reset()
	self.votes = {}
	self.active = false
	self.maps = {}
	self.winningMap = nil
	self.voteStartTime = nil
end

function MapVote:GetPlayerVote(ply)
	return self.votes[ply:UniqueID()]
end

function MapVote:SetPlayerVote(ply, mapIndex)
	self.votes[ply:UniqueID()] = mapIndex
end

function MapVote:GetVoteCounts()
	local counts = {}
	for _, idx in pairs(self.votes) do
		counts[idx] = (counts[idx] or 0) + 1
	end
	return counts
end

function MapVote:GetWinner()
	local counts = self:GetVoteCounts()
	local max = 0
	local winners = {}

	for idx, cnt in pairs(counts) do
		if cnt > max then
			max = cnt
			winners = {idx}
		elseif cnt == max then
			table.insert(winners, idx)
		end
	end

	if #winners == 0 then return 1 end
	return winners[math.random(#winners)]
end
