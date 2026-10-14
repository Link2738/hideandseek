--[[
	Bear vs. Victims v2 - Custom Modern Scoreboard
	Full rewrite: avatars, alive icons, server info bar, screen dim,
	clickable player rows with context menu (copy SteamID, open profile,
	report, admin commands).
	------------------------------------------------------
]]

local ScorePanel = nil

-- ============================================================================
-- COLORS / THEME
-- ============================================================================

local col_bg          = Color(40, 40, 45, 245)
local col_header      = Color(50, 50, 56, 255)
local col_footer      = Color(35, 35, 40, 250)
local col_teamhdr     = Color(55, 55, 62, 255)
local col_row         = Color(46, 46, 51, 230)
local col_rowAlt      = Color(52, 52, 58, 230)
local col_rowHover    = Color(65, 68, 80, 240)
local col_rowMe       = Color(52, 62, 80, 240)
local col_white       = Color(255, 255, 255, 255)
local col_grey        = Color(160, 160, 170, 255)
local col_lightgrey   = Color(200, 200, 210, 255)
local col_dim         = Color(0, 0, 0, 150)
local col_alive       = Color(80, 220, 100, 255)
local col_dead        = Color(220, 60, 60, 255)
local col_accent      = Color(60, 140, 200, 255)
local col_ctx_bg      = Color(38, 38, 43, 250)
local col_ctx_hover   = Color(58, 62, 75, 255)
local col_ctx_admin   = Color(220, 80, 80, 255)

-- ============================================================================
-- FONTS (scoreboard-specific, created once)
-- ============================================================================

surface.CreateFont("BearSB_Title",  {font = "Roboto", size = 30, weight = 700, antialias = true, shadow = true})
surface.CreateFont("BearSB_Team",   {font = "Roboto", size = 18, weight = 600, antialias = true, shadow = true})
surface.CreateFont("BearSB_Name",   {font = "Roboto", size = 16, weight = 500, antialias = true})
surface.CreateFont("BearSB_Stat",   {font = "Roboto", size = 15, weight = 500, antialias = true})
surface.CreateFont("BearSB_Info",   {font = "Roboto", size = 14, weight = 400, antialias = true})
surface.CreateFont("BearSB_Ctx",    {font = "Roboto", size = 15, weight = 500, antialias = true})

-- ============================================================================
-- CONTEXT MENU  (click-on-player dropdown)
-- ============================================================================

local ActiveContextMenu = nil

local function CloseContextMenu()
	if IsValid(ActiveContextMenu) then ActiveContextMenu:Remove() end
	ActiveContextMenu = nil
end

local function OpenContextMenu(ply, x, y)
	CloseContextMenu()

	if not IsValid(ply) then return end

	local items = {}

	-- Always available
	table.insert(items, {label = "Copy Steam ID",   fn = function() SetClipboardText(ply:SteamID()) chat.AddText(col_accent, "Copied: " .. ply:SteamID()) end})
	table.insert(items, {label = "Copy Steam ID64",  fn = function() SetClipboardText(ply:SteamID64()) chat.AddText(col_accent, "Copied: " .. ply:SteamID64()) end})
	table.insert(items, {label = "Open Steam Profile", fn = function() gui.OpenURL("https://steamcommunity.com/profiles/" .. ply:SteamID64()) end})

	table.insert(items, {sep = true})

	-- Admin commands
	local me = LocalPlayer()
	if IsValid(me) and me:IsAdmin() then
		table.insert(items, {label = "Kick",     admin = true, fn = function() RunConsoleCommand("ulx", "kick",  ply:Nick(), "Kicked by admin") end})
		table.insert(items, {label = "Ban 1h",   admin = true, fn = function() RunConsoleCommand("ulx", "ban",   ply:Nick(), "60", "Banned by admin") end})
		table.insert(items, {label = "Slay",     admin = true, fn = function() RunConsoleCommand("ulx", "slay",  ply:Nick()) end})
		table.insert(items, {label = "Freeze",   admin = true, fn = function() RunConsoleCommand("ulx", "freeze", ply:Nick()) end})
		table.insert(items, {label = "Goto",     admin = true, fn = function() RunConsoleCommand("ulx", "goto",  ply:Nick()) end})
	end

	-- Build panel
	local itemH   = 30
	local sepH    = 8
	local padX    = 8
	local menuW   = 200
	local menuH   = padX * 2

	for _, v in ipairs(items) do menuH = menuH + (v.sep and sepH or itemH) end

	-- Clamp to screen
	if x + menuW > ScrW() then x = ScrW() - menuW - 4 end
	if y + menuH > ScrH() then y = ScrH() - menuH - 4 end

	local menu = vgui.Create("DPanel")
	menu:SetPos(x, y)
	menu:SetSize(menuW, menuH)
	menu:SetZPos(9999)
	menu:MakePopup()
	menu:SetKeyboardInputEnabled(false)

	menu.Paint = function(_, w, h)
		draw.RoundedBox(6, 0, 0, w, h, col_ctx_bg)
		surface.SetDrawColor(col_accent.r, col_accent.g, col_accent.b, 60)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
	end

	local curY = padX
	for _, item in ipairs(items) do
		if item.sep then
			local sep = vgui.Create("DPanel", menu)
			sep:SetPos(12, curY)
			sep:SetSize(menuW - 24, 1)
			sep.Paint = function(_, w, h) surface.SetDrawColor(60, 60, 80, 180); surface.DrawRect(0, 0, w, h) end
			curY = curY + sepH
		else
			local btn = vgui.Create("DButton", menu)
			btn:SetPos(0, curY)
			btn:SetSize(menuW, itemH)
			btn:SetText("")

			local isAdmin = item.admin
			btn.Paint = function(self, w, h)
				if self:IsHovered() then
					draw.RoundedBox(0, 0, 0, w, h, col_ctx_hover)
				end
				local clr = isAdmin and col_ctx_admin or col_white
				draw.SimpleText(item.label, "BearSB_Ctx", 14, h / 2, clr, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			end

			btn.DoClick = function()
				item.fn()
				CloseContextMenu()
			end

			curY = curY + itemH
		end
	end

	-- Close when clicking elsewhere (check children too)
	menu.Think = function(self)
		local hovered = vgui.GetHoveredPanel()
		local isOnMenu = hovered == self or (IsValid(hovered) and hovered:GetParent() == self)
		if not isOnMenu and input.IsMouseDown(MOUSE_LEFT) then
			timer.Simple(0, CloseContextMenu)
		end
	end

	ActiveContextMenu = menu
end

-- ============================================================================
-- PLAYER ROW
-- ============================================================================

local function AddPlayerRow(parent, ply, idx, w)
	local h    = 36
	local isMe = ply == LocalPlayer()

	local row = vgui.Create("DButton", parent)
	row:Dock(TOP)
	row:DockMargin(0, 0, 0, 1)
	row:SetTall(h)
	row:SetText("")
	row:SetCursor("hand")

	-- Avatar
	local av = vgui.Create("AvatarImage", row)
	av:SetPos(6, 4)
	av:SetSize(28, 28)
	av:SetPlayer(ply, 32)
	av:SetMouseInputEnabled(false)

	row.Paint = function(self, pw, ph)
		local bg
		if self:IsHovered() then
			bg = col_rowHover
		elseif isMe then
			bg = col_rowMe
		elseif idx % 2 == 0 then
			bg = col_rowAlt
		else
			bg = col_row
		end
		draw.RoundedBox(0, 0, 0, pw, ph, bg)

		-- Alive indicator dot
		local alive = IsValid(ply) and ply:Alive() and not ply:IsObserver()
		local dotClr = alive and col_alive or col_dead
		draw.RoundedBox(6, 40, ph / 2 - 5, 10, 10, dotClr)

		-- Name
		local nameClr = alive and col_white or col_grey
		draw.SimpleText(ply:Nick(), "BearSB_Name", 58, ph / 2, nameClr, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

		-- Stats columns (right-aligned)
		draw.SimpleText(tostring(ply:Frags()),  "BearSB_Stat", pw - 160, ph / 2, col_white,     TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText(tostring(ply:Deaths()), "BearSB_Stat", pw - 100, ph / 2, col_grey,      TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText(ply:Ping() .. "ms",     "BearSB_Stat", pw - 36,  ph / 2, col_lightgrey, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	row.DoClick = function()
		local mx, my = gui.MousePos()
		OpenContextMenu(ply, mx, my)
	end

	row.DoRightClick = function()
		local mx, my = gui.MousePos()
		OpenContextMenu(ply, mx, my)
	end
end

-- ============================================================================
-- TEAM BLOCK
-- ============================================================================

local function AddTeamBlock(parent, teamid, w)
	local tc   = team.GetColor(teamid)
	local tn   = team.GetName(teamid) or "Unknown"
	local plys = team.GetPlayers(teamid)

	if #plys == 0 then return end

	-- Team header with gradient-style tinted bar
	local hdr = vgui.Create("DPanel", parent)
	hdr:Dock(TOP)
	hdr:DockMargin(0, 8, 0, 0)
	hdr:SetTall(32)
	hdr.Paint = function(_, pw, ph)
		-- Gradient: team color fading to dark
		local tc2 = Color(tc.r, tc.g, tc.b, 180)
		draw.RoundedBoxEx(6, 0, 0, pw, ph, tc2, true, true, false, false)
		draw.RoundedBoxEx(6, 0, 0, pw * 0.4, ph, Color(tc.r, tc.g, tc.b, 255), true, false, false, false)

		draw.SimpleText(tn .. "  (" .. #plys .. ")", "BearSB_Team", 12, ph / 2, col_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

		-- Column headers
		-- Frags and deaths, in this gamemode's terms: a frag is a hider you caught, a death
		-- is a round you were caught in. Nobody kills anybody here, and a column headed
		-- "Kills" invites players to read the scoreboard as a deathmatch ladder.
		draw.SimpleText("Caught", "BearSB_Info", pw - 160, ph / 2, col_lightgrey, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText("Found",  "BearSB_Info", pw - 100, ph / 2, col_lightgrey, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText("Ping",   "BearSB_Info", pw - 36,  ph / 2, col_lightgrey, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	-- Sort by kills descending
	table.sort(plys, function(a, b) return a:Frags() > b:Frags() end)

	for i, ply in ipairs(plys) do
		AddPlayerRow(parent, ply, i, w)
	end
end

-- ============================================================================
-- BUILD SCOREBOARD
-- ============================================================================

local function BuildScoreboard()
	if IsValid(ScorePanel) then ScorePanel:Remove() end

	local sw, sh = ScrW(), ScrH()
	local pw = math.Clamp(sw * 0.55, 500, 850)
	local ph = math.Clamp(sh * 0.75, 400, 900)

	-- Full-screen dim overlay
	ScorePanel = vgui.Create("DPanel")
	ScorePanel:SetSize(sw, sh)
	ScorePanel:SetPos(0, 0)
	ScorePanel:MakePopup()
	ScorePanel:SetKeyboardInputEnabled(false)

	-- A blind seeker gets solid black behind the card, not the dim.
	--
	-- Checked here from the round state itself, not from the HUD's flag. The HUD is what
	-- normally draws the black screen; if it ever stops drawing while the board is open (it
	-- did -- HUDShouldDraw turned it off), its flag goes stale and the board was the only
	-- thing left on screen, with the map visible behind it. Painting black here means the
	-- scoreboard can never be the hole in the blind, whatever the HUD is doing.
	ScorePanel.Paint = function(_, w, h)
		local me = LocalPlayer()
		if IsValid(me) and me:Team() == TEAM_SEEK and HAS.SeekerBlind() then
			surface.SetDrawColor(0, 0, 0, 255)
			surface.DrawRect(0, 0, w, h)
			return
		end
		draw.RoundedBox(0, 0, 0, w, h, col_dim)
	end

	-- Main scoreboard card (centered)
	local card = vgui.Create("DPanel", ScorePanel)
	card:SetSize(pw, ph)
	card:Center()

	card.Paint = function(_, w, h)
		draw.RoundedBox(10, 0, 0, w, h, col_bg)

		-- Subtle border
		surface.SetDrawColor(col_accent.r, col_accent.g, col_accent.b, 30)
		surface.DrawOutlinedRect(0, 0, w, h, 1)
	end

	-- ---- HEADER ----
	local header = vgui.Create("DPanel", card)
	header:Dock(TOP)
	header:SetTall(56)
	header.Paint = function(_, w, h)
		draw.RoundedBoxEx(10, 0, 0, w, h, col_header, true, true, false, false)

		-- Title
		draw.SimpleText(GAMEMODE.Name or "Hide and Seek", "BearSB_Title", w / 2, h / 2 - 4, col_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

		-- Subtle underline accent
		surface.SetDrawColor(col_accent.r, col_accent.g, col_accent.b, 100)
		surface.DrawRect(pw * 0.2, h - 2, pw * 0.6, 2)
	end

	-- ---- FOOTER (server info) ----
	local footer = vgui.Create("DPanel", card)
	footer:Dock(BOTTOM)
	footer:SetTall(32)
	footer.Paint = function(_, w, h)
		draw.RoundedBoxEx(10, 0, 0, w, h, col_footer, false, false, true, true)

		local map     = game.GetMap() or "unknown"
		local plyCount = #player.GetAll()
		local maxPly   = game.MaxPlayers()
		local svName   = GetHostName and GetHostName() or "Server"

		draw.SimpleText(svName, "BearSB_Info", 12, h / 2, col_grey, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		draw.SimpleText(map, "BearSB_Info", w / 2, h / 2, col_accent, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText(plyCount .. "/" .. maxPly .. " players", "BearSB_Info", w - 12, h / 2, col_grey, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	end

	-- ---- SCROLLABLE BODY ----
	local scroll = vgui.Create("DScrollPanel", card)
	scroll:Dock(FILL)
	scroll:DockMargin(8, 4, 8, 4)

	-- Style the scrollbar
	local sbar = scroll:GetVBar()
	sbar:SetWide(6)
	sbar.Paint = function(_, w, h) draw.RoundedBox(3, 0, 0, w, h, Color(35, 35, 40, 200)) end
	sbar.btnUp.Paint = function() end
	sbar.btnDown.Paint = function() end
	sbar.btnGrip.Paint = function(_, w, h) draw.RoundedBox(3, 0, 0, w, h, Color(60, 90, 120, 200)) end

	-- Refresh contents
	card.Refresh = function()
		scroll:Clear()
		CloseContextMenu()

		local innerW = pw - 16

		AddTeamBlock(scroll, TEAM_HIDE,   innerW)
		AddTeamBlock(scroll, TEAM_SEEK,      innerW)
		AddTeamBlock(scroll, TEAM_SPECTATOR, innerW)
	end

	card.Refresh()

	-- Auto-refresh every 1.5s (skip while context menu is open)
	card.nextRefresh = 0
	card.Think = function(self)
		if CurTime() > self.nextRefresh then
			self.nextRefresh = CurTime() + 1.5
			if not IsValid(ActiveContextMenu) then
				self:Refresh()
			end
		end
	end

	ScorePanel._card = card
	return ScorePanel
end

-- ============================================================================
-- GM HOOKS
-- ============================================================================

function GM:ScoreboardShow()
	if MapVote and MapVote.active then return end
	if not IsValid(ScorePanel) then BuildScoreboard() end
	ScorePanel:SetVisible(true)
	if ScorePanel._card then ScorePanel._card.Refresh() end
	self.ScoreboardVisible = true
end

function GM:ScoreboardHide()
	CloseContextMenu()
	if IsValid(ScorePanel) then ScorePanel:SetVisible(false) end
	self.ScoreboardVisible = false
end
