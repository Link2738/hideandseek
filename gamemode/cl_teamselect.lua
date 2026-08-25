--[[
	Bear vs. Victims v2 - Custom Team Selection Panel
	Clean modern look using DFrame + DButton.
	------------------------------------------------------
]]

local TeamPanel = nil

-- ============================================================================
-- COLORS
-- ============================================================================

local col_bg      = Color(16, 16, 24, 240)
local col_header  = Color(30, 30, 45, 255)
local col_white   = Color(255, 255, 255, 255)
local col_grey    = Color(180, 180, 180, 255)
local col_hover   = Color(60, 60, 80, 255)
local col_close   = Color(200, 60, 60, 255)

-- ============================================================================
-- BUILDER
-- ============================================================================

local function BuildTeamPanel()
	if IsValid(TeamPanel) then TeamPanel:Remove() end

	local sw, sh = ScrW(), ScrH()
	local pw, ph = 420, 360

	TeamPanel = vgui.Create("DFrame")
	TeamPanel:SetSize(pw, ph)
	TeamPanel:Center()
	TeamPanel:SetTitle("")
	TeamPanel:ShowCloseButton(false)
	TeamPanel:SetDraggable(false)
	TeamPanel:MakePopup()

	TeamPanel.Paint = function(_, w, h)
		draw.RoundedBox(10, 0, 0, w, h, col_bg)
		draw.RoundedBoxEx(10, 0, 0, w, 48, col_header, true, true, false, false)
		draw.SimpleText("Choose Your Team", "BearHUD_Medium", w / 2, 24, col_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	-- Helper to create a team button
	local function TeamButton(parent, label, teamid, clr, yPos)
		local btn = vgui.Create("DButton", parent)
		btn:SetPos(20, yPos)
		btn:SetSize(pw - 40, 48)
		btn:SetText("")

		btn.Paint = function(self, w, h)
			local ply = LocalPlayer()
			local isCurrentTeam = IsValid(ply) and ply:Team() == teamid
			local bg = self:IsHovered() and col_hover or clr
			
			-- Highlight current team
			if isCurrentTeam then
				draw.RoundedBox(6, 0, 0, w, h, Color(clr.r + 20, clr.g + 20, clr.b + 20, 255))
				draw.RoundedBox(6, 2, 2, w - 4, h - 4, bg)
			else
				draw.RoundedBox(6, 0, 0, w, h, bg)
			end

			local count = team.NumPlayers(teamid)
			local labelText = isCurrentTeam and (label .. " (Current)") or label
			draw.SimpleText(labelText, "BearHUD_Small", 16, h / 2, col_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			draw.SimpleText(count .. " players", "BearHUD_Tiny", w - 16, h / 2, col_grey, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end

		btn.DoClick = function()
			local ply = LocalPlayer()
			if not IsValid(ply) then return end
			
			-- Prevent switching if already on this team and alive
			if ply:Team() == teamid and ply:Alive() then
				chat.AddText(Color(255, 100, 100), "[Team] ", Color(255, 255, 255), "You are already on this team!")
				return
			end
			
			RunConsoleCommand("changeteam", teamid)
			if IsValid(TeamPanel) then TeamPanel:Remove() end
		end
	end

	-- Victims
	TeamButton(TeamPanel, BearLang.VictimsTeamName, TEAM_VICTIMS, Color(30, 80, 130, 255), 62)

	-- Spectators
	TeamButton(TeamPanel, "Spectators", TEAM_SPECTATOR, Color(60, 60, 60, 255), 120)

	-- Close button
	local closeBtn = vgui.Create("DButton", TeamPanel)
	closeBtn:SetPos(20, ph - 60)
	closeBtn:SetSize(pw - 40, 40)
	closeBtn:SetText("")
	closeBtn.Paint = function(self, w, h)
		local bg = self:IsHovered() and Color(220, 50, 50, 255) or col_close
		draw.RoundedBox(6, 0, 0, w, h, bg)
		draw.SimpleText("Close", "BearHUD_Small", w / 2, h / 2, col_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	closeBtn.DoClick = function()
		if IsValid(TeamPanel) then TeamPanel:Remove() end
	end

	return TeamPanel
end

-- ============================================================================
-- changeteam console command – server doesn't know about this so we handle it
-- ============================================================================

concommand.Add("changeteam", function(ply, _, args)
	local tid = tonumber(args[1])
	if not tid then return end

	if tid == TEAM_SPECTATOR then
		RunConsoleCommand("bear_spectate", "1")
	else
		RunConsoleCommand("bear_spectate", "0")
	end

	-- The server auto-team logic will place us correctly
	RunConsoleCommand("autoteam")
end)

-- ============================================================================
-- GM HOOKS
-- ============================================================================

function GM:ShowTeam()
	if MapVote and MapVote.active then return end
	
	local ply = LocalPlayer()
	if IsValid(ply) then
		-- Prevent bears from switching teams
		if ply:Team() == TEAM_BEAR then
			chat.AddText(Color(255, 100, 100), "[Team] ", Color(255, 255, 255), "Bears cannot switch teams!")
			return
		end
	end
	
	if IsValid(TeamPanel) then
		TeamPanel:Remove()
		return
	end
	BuildTeamPanel()
end

-- F2 opens team select
hook.Add("PlayerBindPress", "TeamSelectBind", function(ply, bind, pressed)
	if bind == "gm_showteam" and pressed then
		GAMEMODE:ShowTeam()
		return true
	end
end)

-- Auto-show suppressed: players are auto-assigned to victims server-side;
-- bears receiving the popup on round 1 was causing unwanted team swaps.
