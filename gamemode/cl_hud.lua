--[[
	Bear vs. Victims v2 - Custom Modern HUD
	All drawn with draw.RoundedBox / draw.SimpleText  (NO Fretta VGUI panels).
	------------------------------------------------------
]]

-- ============================================================================
-- MATERIALS
-- ============================================================================

-- (Steam avatar is handled via VGUI AvatarImage panel below)

-- ============================================================================
-- COLORS
-- ============================================================================

local col_bg         = Color(40, 40, 45, 200)
local col_bg_dark    = Color(28, 28, 33, 220)
local col_white      = Color(255, 255, 255, 255)
local col_health     = Color(231, 76, 60, 255)
local col_healthbg   = Color(80, 30, 25, 200)
local col_stamina    = Color(60, 140, 200, 255)
local col_staminabg  = Color(22, 50, 78, 200)
local col_round      = Color(155, 89, 182, 255)
local col_infection   = Color(231, 76, 60, 255)
local col_normal      = Color(60, 140, 200, 255)
local col_timer_warn  = Color(231, 76, 60, 255)
local col_dimmed      = Color(115, 115, 115, 255)

-- ============================================================================
-- INFECTION STATE (set by cl_init.lua net receiver)
-- ============================================================================

Bear = Bear or {}
Bear.IsInfectionRound = false

-- ============================================================================
-- LERPED VALUES – smooths HUD bar animations
-- ============================================================================

local lerpedHP  = 100
local lerpedST  = 0

-- ============================================================================
-- STEAM AVATAR (VGUI panel, positioned by HUD paint)
-- ============================================================================

local HUDAvatar = nil
local HUDAvatarSID = nil  -- track which player it's set to

local function GetHUDAvatar()
	local ply = LocalPlayer()
	if not IsValid(ply) then return nil end

	-- Create or update avatar panel
	if not IsValid(HUDAvatar) then
		HUDAvatar = vgui.Create("AvatarImage")
		HUDAvatar:SetSize(64, 64)
		HUDAvatar:SetPaintedManually(true)
		HUDAvatar:SetPlayer(ply, 64)
		HUDAvatarSID = ply:SteamID64()
	end

	-- Re-set if player changed (reconnect etc.)
	if HUDAvatarSID ~= ply:SteamID64() then
		HUDAvatar:SetPlayer(ply, 64)
		HUDAvatarSID = ply:SteamID64()
	end

	return HUDAvatar
end

-- ============================================================================
-- MAIN HUD PAINT
-- ============================================================================

local function BearHUDPaint()
	local ply = LocalPlayer()
	if not IsValid(ply) then return end

	local sw, sh = ScrW(), ScrH()
	local alive  = ply:Alive()
	local myTeam = ply:Team()

	-- Don't draw HUD for unassigned / connecting
	if myTeam == TEAM_CONNECTING then return end

	-- Smooth lerp
	lerpedHP = Lerp(FrameTime() * 8, lerpedHP, ply:Health())
	lerpedST = Lerp(FrameTime() * 8, lerpedST, ply.BurgerStamina or 0)

	-- ----------------------------------------------------------------
	-- BOTTOM-LEFT: Health / Stamina / Character image
	-- ----------------------------------------------------------------
	local hasStamina = BearCFG.StaminaEnabled
	local blW, blH = 320, hasStamina and 110 or 86
	local blX, blY = 20, sh - blH - 20

	draw.RoundedBox(8, blX, blY, blW, blH, col_bg)

	-- Steam avatar (left side of box)
	local av = GetHUDAvatar()
	if av then
		local avSize = 64
		local avX, avY = blX + 8, blY + (blH - avSize) / 2
		av:SetPos(avX, avY)
		av:SetSize(avSize, avSize)

		-- Draw rounded clip mask
		render.ClearStencil()
		render.SetStencilEnable(true)
		render.SetStencilWriteMask(1)
		render.SetStencilTestMask(1)
		render.SetStencilFailOperation(STENCILOPERATION_REPLACE)
		render.SetStencilPassOperation(STENCILOPERATION_ZERO)
		render.SetStencilZFailOperation(STENCILOPERATION_ZERO)
		render.SetStencilCompareFunction(STENCILCOMPARISONFUNCTION_NEVER)
		render.SetStencilReferenceValue(1)
		draw.RoundedBox(8, avX, avY, avSize, avSize, color_white)

		render.SetStencilFailOperation(STENCILOPERATION_ZERO)
		render.SetStencilPassOperation(STENCILOPERATION_REPLACE)
		render.SetStencilZFailOperation(STENCILOPERATION_ZERO)
		render.SetStencilCompareFunction(STENCILCOMPARISONFUNCTION_EQUAL)
		render.SetStencilReferenceValue(1)
		av:PaintManual()
		render.SetStencilEnable(false)

		-- Subtle border around avatar
		surface.SetDrawColor(255, 255, 255, 40)
		surface.DrawOutlinedRect(avX, avY, avSize, avSize, 1)
	end

	local barX  = blX + 90
	local barW  = blW - 100
	local barH  = 18

	-- Player name
	local nameClr = team.GetColor(myTeam)
	draw.SimpleText(ply:Nick(), "BearHUD_Small", barX, blY + 8, nameClr, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

	-- Health bar
	local hpY = blY + 34
	local hpFrac = math.Clamp(lerpedHP / (ply:GetMaxHealth() > 0 and ply:GetMaxHealth() or 100), 0, 1)
	draw.RoundedBox(4, barX, hpY, barW, barH, col_healthbg)
	if hpFrac > 0 then
		draw.RoundedBox(4, barX, hpY, barW * hpFrac, barH, col_health)
	end
	draw.SimpleText(math.max(0, math.Round(lerpedHP)), "BearHUD_Tiny", barX + barW / 2, hpY + barH / 2, col_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

	-- Stamina bar (only if stamina system enabled)
	if hasStamina then
		local stY = blY + 58
		local maxST = ply.BurgerMaxStamina or 100
		local stFrac = math.Clamp(lerpedST / maxST, 0, 1)
		draw.RoundedBox(4, barX, stY, barW, barH, col_staminabg)
		if stFrac > 0 then
			draw.RoundedBox(4, barX, stY, barW * stFrac, barH, col_stamina)
		end
		draw.SimpleText(math.Round(lerpedST), "BearHUD_Tiny", barX + barW / 2, stY + barH / 2, col_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	-- Team name below
	draw.SimpleText(team.GetName(myTeam) or "", "BearHUD_Tiny", barX, blY + (hasStamina and 84 or 60), nameClr, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

	-- ----------------------------------------------------------------
	-- BOTTOM-CENTER: Round info bar  (round #, timer, round type)
	-- ----------------------------------------------------------------
	local roundEnd = GetGlobalFloat("RoundEndTime", -1)
	local roundNum = GetGlobalInt("RoundNumber", 0)

	local barW, barH = 380, 44
	local barX = sw / 2 - barW / 2
	local barY = sh - barH - 20

	draw.RoundedBox(8, barX, barY, barW, barH, col_bg)

	-- Left: Round number
	if roundNum > 0 then
		draw.SimpleText("Round " .. roundNum .. "/" .. BearCFG.RoundLimit, "BearHUD_Small", barX + 14, barY + barH / 2, col_round, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
	end

	-- Center: Timer
	if roundEnd > 0 then
		local timeLeft = math.max(0, roundEnd - CurTime())
		local timeStr = util.ToMinutesSeconds(timeLeft)
		local tClr = timeLeft < 30 and col_timer_warn or col_white
		draw.SimpleText(timeStr, "BearHUD_Timer", sw / 2, barY + barH / 2, tClr, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	-- Right: Infection / Normal badge
	if Bear.IsInfectionRound then
		-- Pulsing red text for infection
		local pulse = math.abs(math.sin(CurTime() * 3)) * 55 + 200
		draw.SimpleText("INFECTION", "BearHUD_Small", barX + barW - 14, barY + barH / 2, Color(pulse, 40, 40, 255), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	else
		draw.SimpleText("Normal", "BearHUD_Small", barX + barW - 14, barY + barH / 2, col_normal, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	end

	-- ----------------------------------------------------------------
	-- TOP-CENTER: Survivor count during infection
	-- ----------------------------------------------------------------
	if Bear.IsInfectionRound and alive then
		-- FIX: Cache survivor count — was calling team.GetPlayers() (new table) every frame.
		-- Now updates at most every 0.5s.
		local now = CurTime()
		if not Bear._cachedSurvivors or not Bear._cachedSurvivorsTime or now - Bear._cachedSurvivorsTime > 0.5 then
			local count = 0
			for _, p in ipairs(team.GetPlayers(TEAM_VICTIMS)) do
				if p:Alive() and not p:IsObserver() then count = count + 1 end
			end
			Bear._cachedSurvivors = count
			Bear._cachedSurvivorsTime = now
		end
		local survivors = Bear._cachedSurvivors or 0

		local scW, scH = 280, 42
		local scX = sw / 2 - scW / 2
		local scY = 20

		-- Pulse when low survivors
		local urgency = survivors <= 3 and math.abs(math.sin(CurTime() * 4)) * 0.4 + 0.6 or 1
		local bgAlpha = math.floor(200 * urgency)
		local borderClr = survivors <= 1 and Color(231, 76, 60, bgAlpha) or survivors <= 3 and Color(241, 196, 15, bgAlpha) or Color(52, 152, 219, bgAlpha)

		draw.RoundedBox(8, scX, scY, scW, scH, Color(10, 10, 18, bgAlpha))
		draw.RoundedBox(8, scX, scY, scW, 2, borderClr)

		local txt = survivors .. " Survivor" .. (survivors ~= 1 and "s" or "") .. " Remaining"
		local txtClr = survivors <= 1 and Color(231, 76, 60, 255) or survivors <= 3 and Color(241, 196, 15, 255) or Color(255, 255, 255, 255)
		draw.SimpleText(txt, "BearHUD_Small", sw / 2, scY + scH / 2, txtClr, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	-- ----------------------------------------------------------------
	-- CENTER: Bear countdown banner (hidden during infection rounds)
	-- ----------------------------------------------------------------
	if not (Bear and Bear.IsInfectionRound) then
		local roundStart = GetGlobalFloat("RoundStartTime", 0)
		if roundStart > 0 then
			local remain = (BearCFG.BearStuckTime - (CurTime() - roundStart)) + 1
			local bannerMsg

			if remain < 1 and remain > -6 then
				bannerMsg = BearLang.bearisfree
			elseif remain > 0 then
				bannerMsg = BearLang.bearunfrozentimer .. math.Round(remain)
			end

			if bannerMsg then
				local bW = math.max(500, #bannerMsg * 14)
				local bH = 52
				local bX = sw / 2 - bW / 2
				local bY = sh * 0.12

				draw.RoundedBox(8, bX, bY, bW, bH, col_bg_dark)
				draw.SimpleText(bannerMsg, "BearHUD_Medium", sw / 2, bY + bH / 2, col_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			end
		end
	end

	-- ----------------------------------------------------------------
	-- CENTER: Round result overlay
	-- ----------------------------------------------------------------
	local result = GetGlobalInt("RoundResult", 0)
	local winner = GetGlobalEntity("RoundWinner", nil)
	local rrText = GetGlobalString("RRText", "")

	if result ~= 0 or IsValid(winner) then
		local txt = rrText
		if txt == "" then
			if result > 0 and team.Valid(result) then
				txt = team.GetName(result) .. " Wins!"
			elseif IsValid(winner) then
				txt = winner:Nick() .. " Wins!"
			end
		end

		if txt and txt ~= "" then
			local rW, rH = 500, 80
			draw.RoundedBox(12, sw / 2 - rW / 2, sh / 2 - rH / 2, rW, rH, col_bg_dark)
			draw.SimpleText(txt, "BearHUD_Result", sw / 2, sh / 2, col_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end

	-- ----------------------------------------------------------------
	-- BOTTOM-CENTER: Observer / spectating label
	-- ----------------------------------------------------------------
	if ply:IsObserver() then
		local target = ply:GetObserverTarget()
		if IsValid(target) and target:IsPlayer() and target ~= ply and ply:GetObserverMode() ~= OBS_MODE_ROAMING then
			local oW, oH = 340, 44
			draw.RoundedBox(8, sw / 2 - oW / 2, sh - 70, oW, oH, col_bg)
			draw.SimpleText("Spectating: " .. target:Nick(), "BearHUD_Small", sw / 2, sh - 48, team.GetColor(target:Team()), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end
	end
end

hook.Add("HUDPaint", "BearHUDPaint", BearHUDPaint)
