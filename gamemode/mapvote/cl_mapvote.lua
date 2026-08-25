-- Client-side MapVote

if SERVER then return end

-- mapvote_shared.lua is already included by shared.lua before this file

local MapVote = MapVote

-- ============================================================================
-- VOTE CARD PANEL
-- Wide horizontal bar: avatars | map name | animated green fill | vote count
-- ============================================================================

local CARD = {}

function CARD:Init()
	self:SetText("")
	self.mapName    = ""
	self.voteCount  = 0
	self.totalVotes = 0
	self.avatarList = {}   -- ordered list of SteamID64 strings
	self.selected   = false
	self.winner     = false
	self._fillAnim  = 0    -- 0..1, animated toward (voteCount/totalVotes)
end

function CARD:Setup(mapName)
	self.mapName = mapName
end

function CARD:UpdateVotes(voteCount, totalVotes)
	self.voteCount  = voteCount
	self.totalVotes = totalVotes
end

local AV_SIZE    = 28
local AV_GAP     = 3
local AV_COLS    = 4      -- avatars per row
local NAME_FRAC  = 0.26   -- fraction of card width reserved for the map name on the left
local VOTE_W     = 90     -- pixels reserved for the vote count on the right

function CARD:AddAvatar(steamid64)
	for _, s in ipairs(self.avatarList) do if s == steamid64 then return end end
	table.insert(self.avatarList, steamid64)
	local av = vgui.Create("AvatarImage", self)
	av:SetSize(AV_SIZE, AV_SIZE)
	av:SetSteamID(steamid64, 32)
	av._sid = steamid64
end

function CARD:RemoveAvatar(steamid64)
	for i, s in ipairs(self.avatarList) do
		if s == steamid64 then
			table.remove(self.avatarList, i)
			for _, child in ipairs(self:GetChildren()) do
				if child._sid == steamid64 then child:Remove(); break end
			end
			return
		end
	end
end

function CARD:Think()
	local target = (self.totalVotes > 0) and (self.voteCount / self.totalVotes) or 0
	self._fillAnim = Lerp(FrameTime() * 7, self._fillAnim, target)

	-- place avatars in a grid centred in the middle zone
	local w        = self:GetWide()
	local h        = self:GetTall()
	local nameW    = math.floor(w * NAME_FRAC)
	local midW     = w - nameW - VOTE_W
	local numAv    = #self.avatarList
	local avCols   = math.min(math.max(numAv, 1), AV_COLS)
	local avRows   = math.max(1, math.ceil(numAv / AV_COLS))
	local gridW    = avCols * AV_SIZE + (avCols - 1) * AV_GAP
	local gridH    = avRows * AV_SIZE + (avRows - 1) * AV_GAP
	local xStart   = nameW + math.floor((midW - gridW) / 2)
	local yStart   = math.floor((h - gridH) / 2)
	local i = 0
	for _, child in ipairs(self:GetChildren()) do
		if child._sid then
			local col = i % AV_COLS
			local row = math.floor(i / AV_COLS)
			child:SetPos(xStart + col * (AV_SIZE + AV_GAP), yStart + row * (AV_SIZE + AV_GAP))
			i = i + 1
		end
	end
end

function CARD:Paint(w, h)
	-- base background
	local bg
	if self.winner then
		bg = Color(20, 100, 45, 245)
	elseif self.selected then
		bg = Color(30, 75, 50, 245)
	elseif self:IsHovered() then
		bg = Color(55, 57, 65, 245)
	else
		bg = Color(42, 44, 50, 235)
	end
	draw.RoundedBox(8, 0, 0, w, h, bg)

	-- green vote fill from the left
	if self._fillAnim > 0.005 then
		local fillW     = math.floor(w * self._fillAnim)
		local fillAlpha = self.winner and 210 or 130
		draw.RoundedBox(8, 0, 0, fillW, h, Color(55, 190, 80, fillAlpha))
	end

	-- border
	local borderCol
	if self.winner then
		borderCol = Color(90, 230, 110, 230)
	elseif self.selected then
		borderCol = Color(65, 195, 90, 200)
	else
		borderCol = Color(68, 70, 80, 160)
	end
	surface.SetDrawColor(borderCol)
	surface.DrawOutlinedRect(0, 0, w, h, 2)

	-- map name (pinned left)
	local textCol = self.winner and Color(200, 255, 200, 255) or Color(225, 225, 225, 255)
	draw.SimpleText(self.mapName, "BearHUD_Small", 12, h / 2,
		textCol, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

	-- vote count (pinned right)
	local countStr = self.voteCount .. (self.voteCount == 1 and " vote" or " votes")
	draw.SimpleText(countStr, "BearHUD_Small", w - 14, h / 2,
		Color(190, 235, 195, 255), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
end

vgui.Register("MapVoteCard", CARD, "DButton")

-- ============================================================================
-- MAIN FRAME
-- ============================================================================

local COLS        = 2
local CARD_W_FRAC = 0.68   -- fraction of screen width used by the card grid

-- All sizes are expressed as fractions of ScrH() so the UI scales with resolution
local function sh(frac) return math.floor(ScrH() * frac) end
local function PAD_X()      return sh(0.012) end
local function PAD_Y()      return sh(0.010) end
local function CARD_MIN_H() return sh(0.052) end
local function CARD_MAX_H() return sh(0.100) end  -- tallest bar (100% of votes)
local function HEADER_H()   return sh(0.100) end  -- header strip height
local function CARDS_TOP()  return HEADER_H() + sh(0.018) end  -- gap below timer

local FRAME = {}

function FRAME:Init()
	self:SetSize(ScrW(), ScrH())
	self:SetPos(0, 0)
	self:SetVisible(true)
	self:ParentToHUD()
	self:MakePopup()

	self.voteStartTime = 0
	self.voteDuration  = 0
	self.cards         = {}  -- [mapIndex] = MapVoteCard

	-- Full-screen semi-transparent black background
	self.bgPanel = vgui.Create("DPanel", self)
	self.bgPanel:Dock(FILL)
	self.bgPanel.Paint = function(_, w, h)
		-- Black transparency over the whole screen
		surface.SetDrawColor(0, 0, 0, 200)
		surface.DrawRect(0, 0, w, h)

		-- Centered header box (scales with screen)
		local hdrH  = HEADER_H()
		local hdrW  = math.floor(w * CARD_W_FRAC)
		local hdrX  = (w - hdrW) / 2
		local pad   = sh(0.012)
		draw.RoundedBoxEx(10, hdrX, pad, hdrW, hdrH - pad,
			Color(40, 42, 48, 230), true, true, false, false)
		draw.SimpleText("MAP VOTE", "BearHUD_Medium", w / 2, sh(0.022),
			Color(255, 255, 255, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
		local elapsed   = CurTime() - self.voteStartTime
		local remaining = math.max(0, self.voteDuration - elapsed)
		local tcol      = remaining < 10 and Color(255, 90, 80) or Color(170, 230, 175)
		draw.SimpleText("Time: " .. math.ceil(remaining) .. "s", "BearHUD_Small", w / 2, sh(0.057),
			tcol, TEXT_ALIGN_CENTER, TEXT_ALIGN_TOP)
	end

	-- Card container (no background; cards are positioned absolutely)
	self.grid = vgui.Create("DPanel", self.bgPanel)
	self.grid:SetPos(0, 0)
	self.grid:SetSize(ScrW(), ScrH())
	self.grid.Paint = function() end
end

-- Compute the X origin and width of the card grid (centered on screen)
function FRAME:_GridX()
	local gridW = math.floor(ScrW() * CARD_W_FRAC)
	return (ScrW() - gridW) / 2, gridW
end

function FRAME:SetMapList(maps)
	self._numMaps = #maps
	local gridOriginX, gridW = self:_GridX()
	local cardW = (gridW - PAD_X() * (COLS + 1)) / COLS

	for i, name in ipairs(maps) do
		local col = (i - 1) % COLS
		local card = vgui.Create("MapVoteCard", self.grid)
		card:SetSize(cardW, CARD_MIN_H)
		card:Setup(name)
		card.DoClick = function()
			MapVote:VoteForMap(i)
		end
		self.cards[i] = card
	end
	self:RelayoutCards()  -- initial position with equal heights
end

-- Reposition all cards with heights proportional to their vote counts
function FRAME:RelayoutCards()
	local counts     = MapVote.GetVoteCounts and MapVote:GetVoteCounts() or {}
	local totalVotes = 0
	for _, c in pairs(counts) do totalVotes = totalVotes + c end

	local gridOriginX, gridW = self:_GridX()
	local padX    = PAD_X()
	local padY    = PAD_Y()
	local minH    = CARD_MIN_H()
	local maxH    = CARD_MAX_H()
	local cardW   = (gridW - padX * (COLS + 1)) / COLS
	local numMaps = self._numMaps or #self.cards
	local rows    = math.ceil(numMaps / COLS)

	-- Card height: max of vote-ratio height and the height needed by avatar rows
	local heights = {}
	for i = 1, numMaps do
		local card    = self.cards[i]
		local ratio   = (totalVotes > 0) and ((counts[i] or 0) / totalVotes) or 0
		local voteH   = math.floor(minH + ratio * (maxH - minH))
		local numAv   = card and #card.avatarList or 0
		local avRows  = math.ceil(numAv / AV_COLS)
		local avH     = avRows > 0 and (avRows * AV_SIZE + (avRows - 1) * AV_GAP + 16) or 0
		heights[i]    = math.max(voteH, avH, minH)
	end

	-- Row height = tallest card in that row
	local rowH = {}
	for r = 0, rows - 1 do
		local h = minH
		for c = 0, COLS - 1 do
			local idx = r * COLS + c + 1
			if heights[idx] then h = math.max(h, heights[idx]) end
		end
		rowH[r] = h
	end

	-- Cards start just below the header/timer
	local startY = CARDS_TOP()

	-- Position each card
	for i, card in pairs(self.cards) do
		local col = (i - 1) % COLS
		local row = math.floor((i - 1) / COLS)
		local x   = gridOriginX + padX + col * (cardW + padX)
		local y   = startY + padY
		for r = 0, row - 1 do y = y + rowH[r] + padY end
		card:SetPos(x, y)
		card:SetSize(cardW, heights[i] or minH)
	end
end

function FRAME:UpdateVoteCounts()
	local counts     = MapVote:GetVoteCounts()
	local totalVotes = 0
	for _, c in pairs(counts) do totalVotes = totalVotes + c end
	for i, card in pairs(self.cards) do
		card:UpdateVotes(counts[i] or 0, totalVotes)
	end
	self:RelayoutCards()  -- resize bars based on new vote distribution
end

function FRAME:Think()
	if not MapVote.active and not self._ending then self:Remove(); return end
	if GAMEMODE and GAMEMODE.ScoreboardHide then GAMEMODE:ScoreboardHide() end
end

function FRAME:Paint(w, h)
	-- bgPanel covers everything
end

vgui.Register("MapVoteFrame", FRAME, "DPanel")

-- ============================================================================
-- MapVote client functions
-- ============================================================================

function MapVote:VoteForMap(mapIndex)
	if not self.active or not self.maps[mapIndex] then return end

	-- deselect old card
	local prevIdx = self._myVoteIdx
	if prevIdx and self.ui and IsValid(self.ui) and self.ui.cards[prevIdx] then
		self.ui.cards[prevIdx].selected = false
		self.ui.cards[prevIdx]:RemoveAvatar(LocalPlayer():SteamID64())
	end

	self._myVoteIdx = mapIndex
	self:SetPlayerVote(LocalPlayer(), mapIndex)

	if self.ui and IsValid(self.ui) and self.ui.cards[mapIndex] then
		self.ui.cards[mapIndex].selected = true
	end

	net.Start("MapVote.Vote")
		net.WriteUInt(mapIndex, 8)
	net.SendToServer()
end

-- ============================================================================
-- NET RECEIVERS
-- ============================================================================

net.Receive("MapVote.Start", function()
	local dur   = net.ReadUInt(16)
	local count = net.ReadUInt(8)
	local maps  = {}
	for i = 1, count do maps[i] = net.ReadString() end

	MapVote:Reset()
	MapVote.active         = true
	MapVote.maps           = maps
	MapVote._playerVoteMap = {}  -- steamid64 -> mapIndex
	MapVote._myVoteIdx     = nil

	if IsValid(MapVote.ui) then MapVote.ui:Remove() end

	local frame = vgui.Create("MapVoteFrame")
	frame.voteStartTime = CurTime()
	frame.voteDuration  = dur
	frame:SetMapList(maps)
	MapVote.ui = frame
end)

net.Receive("MapVote.UpdateVotes", function()
	local ply = net.ReadEntity()
	local idx = net.ReadUInt(8)
	if not IsValid(ply) then return end

	local sid = ply:SteamID64()

	-- remove from old card
	if MapVote._playerVoteMap then
		local oldIdx = MapVote._playerVoteMap[sid]
		if oldIdx and MapVote.ui and IsValid(MapVote.ui) and MapVote.ui.cards[oldIdx] then
			MapVote.ui.cards[oldIdx]:RemoveAvatar(sid)
		end
	end

	MapVote:SetPlayerVote(ply, idx)
	if MapVote._playerVoteMap then MapVote._playerVoteMap[sid] = idx end

	if MapVote.ui and IsValid(MapVote.ui) and MapVote.ui.cards[idx] then
		MapVote.ui.cards[idx]:AddAvatar(sid)
	end

	if MapVote.ui and IsValid(MapVote.ui) then
		MapVote.ui:UpdateVoteCounts()
	end
end)

net.Receive("MapVote.End", function()
	MapVote.active = false
	local winMap = net.ReadString()
	local winIdx = net.ReadUInt(8)

	if not (MapVote.ui and IsValid(MapVote.ui)) then return end

	MapVote.ui._ending = true

	for i, card in pairs(MapVote.ui.cards) do
		card.winner   = (i == winIdx)
		card.selected = false
		card:SetMouseInputEnabled(false)
	end

	timer.Simple(4, function()
		if IsValid(MapVote.ui) then MapVote.ui:Remove() end
		MapVote.ui = nil
	end)
end)
