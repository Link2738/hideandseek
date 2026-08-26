--[[
	Bear vs. Victims v2 - Appearance menu section

	Registers the gamemode's client appearance settings (cl_config.lua) with whatever is
	hosting an appearance menu. The pointshop addon hosts one; the contract is documented at
	the top of pointshop/vgui/DPointShopTheme.lua.

	Deliberately a hook and nothing else. The gamemode does not reference the shop and the
	shop does not reference the gamemode: if the shop is absent the hook never fires and
	these settings simply have no UI, with the aura still drawing from the saved file. If the
	gamemode is absent nobody answers and the shop's own menu is unaffected.
]]

if not CLIENT then return end

-- ============================================================================
-- PREVIEW
-- ============================================================================

-- Frames the camera from the model's own render bounds rather than fixed numbers.
--
-- The models come from HASCFG and are workshop ports of wildly different heights — a polar
-- bear and a Pokémon trainer are not the same size, and a camera placed for one shows the
-- other's torso. Reading the bounds means switching team or swapping the config model reframes
-- itself.
local function FrameModel(mdl)
	local ent = mdl:GetEntity()
	if not IsValid(ent) then return end

	local mins, maxs = ent:GetRenderBounds()
	local centre = (mins + maxs) * 0.5

	-- Diagonal rather than height: a wide pose needs the same room a tall one does, and the
	-- diagonal is the one number that covers both.
	local size = mins:Distance(maxs)

	mdl:SetFOV(36)
	mdl:SetCamPos(centre + Vector(size * 1.1, 0, size * 0.12))
	mdl:SetLookAt(centre)
end

-- A player model with the real aura on it, for either team.
--
-- DModelPanel:PreDrawModel fires immediately before the model itself draws, which is the
-- same moment in the frame as PrePlayerDraw. That is what lets this call HAS.DrawOutlineAura
-- directly instead of reimplementing it — the preview runs the same code the world does, so
-- it cannot drift from what it claims to show.
local function BuildAuraPreview(parent, w, h)
	local root = vgui.Create("DPanel", parent)
	root:SetSize(w, h)
	root:SetPos(0, 0)
	root.Paint = function(_, pw, ph)
		surface.SetDrawColor(24, 24, 28, 255)
		surface.DrawRect(0, 0, pw, ph)
		surface.SetDrawColor(60, 60, 70, 255)
		surface.DrawOutlinedRect(0, 0, pw, ph)
	end

	-- Two rows of buttons below the model: team, then presentation.
	local modelH = h - 82

	local mdl = vgui.Create("DModelPanel", root)
	mdl:SetSize(w, modelH)
	mdl:SetPos(0, 0)

	-- Rotating slowly, because the rim is not the same thickness from every angle: it is
	-- geometry, so a flat surface facing the camera shows almost none of it while a limb in
	-- profile shows plenty. A static pose would flatter one and hide the other.
	mdl.LayoutEntity = function(s, ent)
		s:RunAnimation()
		ent:SetAngles(Angle(0, RealTime() * 20 % 360, 0))
	end

	root._mode = "outline"
	root._team = "seeker"

	-- Own scratch. The colour functions write into whatever they are handed, and the live
	-- aura groups have their own — sharing one with them would let the preview and the world
	-- repaint each other, since both run in the same frame while this panel is open.
	local previewCol = Color(255, 255, 255, 255)

	-- Whichever team is being shown, through the same functions the world uses, so the pulse
	-- toggles and the oscillation speed are the real ones.
	local function AuraColour()
		if root._team == "hider" then
			return HAS.RevealColour(previewCol, RealTime(), 5)
		end
		return HAS.SeekerAuraColour(previewCol, RealTime())
	end

	-- Same model for both switches. That is not laziness in the preview: both teams wear
	-- the same thing in this gamemode, so a preview that swapped the model between them
	-- would be showing a difference that does not exist and hiding the one that does --
	-- which is the colour, and is the entire thing being edited here.
	local function SetTeam(id)
		root._team = id
		mdl:SetModel(HASCFG.DefaultModel or "models/player/kleiner.mdl")
		FrameModel(mdl)
	end

	SetTeam("seeker")

	mdl.PreDrawModel = function(s, ent)
		if root._mode ~= "outline" then return end
		HAS.DrawOutlineAura(ent, AuraColour())
	end

	-- The fill replaces the model rather than sitting behind it, so it is drawn instead of
	-- the real one. ignoreZ is false: there is no world geometry in a DModelPanel to see
	-- through, and drawing through the panel edge would just look broken.
	mdl.PostDrawModel = function(s, ent)
		if root._mode ~= "fill" then return end
		HAS.DrawSolidAura(ent, AuraColour(), false)
	end

	-- A row of buttons where exactly one is active. Used for both switches.
	--
	-- Fixed neutral colours, NOT the aura colour being edited. Tinting the active button with
	-- it was wrong twice over: the aura colour is a world colour rather than a UI one, and a
	-- player who sets it dark — which is a reasonable thing to want — would have made these
	-- labels unreadable. The model directly above shows that colour at far larger size, so
	-- the button gains nothing by repeating it.
	local function ButtonRow(y, options, getActive, onPick)
		local bw = math.floor((w - 30) / #options)

		for i, o in ipairs(options) do
			local btn = vgui.Create("DButton", root)
			btn:SetText(o.label)
			btn:SetTextColor(color_white)
			btn:SetSize(bw, 26)
			btn:SetPos(10 + (i - 1) * (bw + 10), y)
			btn.DoClick = function() onPick(o.id) end
			btn.Paint = function(s, pw, ph)
				local active = getActive() == o.id

				if active then
					surface.SetDrawColor(72, 76, 88)
				else
					surface.SetDrawColor(40, 42, 48)
				end
				surface.DrawRect(0, 0, pw, ph)

				surface.SetDrawColor(active and 130 or 80, active and 136 or 84, active and 152 or 94)
				surface.DrawOutlinedRect(0, 0, pw, ph)
			end
		end
	end

	-- Team switch. The hider reveal had no preview at all before this, so those colours
	-- were being picked blind.
	ButtonRow(modelH + 8,
		{ { id = "seeker", label = "Seeker" }, { id = "hider", label = "Hider" } },
		function() return root._team end, SetTeam)

	-- Presentation switch. Outline is line of sight, fill is the through-wall reveal; they
	-- are one colour in two presentations, so both are worth checking against one setting.
	ButtonRow(modelH + 42,
		{ { id = "outline", label = "Outline" }, { id = "fill", label = "Through walls" } },
		function() return root._mode end, function(id) root._mode = id end)

	return root
end

-- The infection banners and the screen flash.
--
-- Both banners at once, deliberately: they share BannerBG and differ only in their title
-- colour, so the thing actually worth checking is whether they stay distinguishable from each
-- other, which one at a time cannot show.
local function BuildCatchPreview(parent, w, h)
	local root = vgui.Create("DPanel", parent)
	root:SetSize(w, h)
	root:SetPos(0, 0)

	local bannerH = 54
	local bannerW = w - 40
	local lastY = 20

	local bg    = Color(0, 0, 0)
	local title = Color(0, 0, 0)
	local sub   = Color(0, 0, 0)

	local function Into(dst, src, a)
		dst.r, dst.g, dst.b, dst.a = src.r, src.g, src.b, a
		return dst
	end

	root.Paint = function(_, pw, ph)
		surface.SetDrawColor(24, 24, 28, 255)
		surface.DrawRect(0, 0, pw, ph)
		surface.SetDrawColor(60, 60, 70, 255)
		surface.DrawOutlinedRect(0, 0, pw, ph)

		-- Drawn at full alpha. In world these fade out as the banner expires, but a preview
		-- that spent most of its time half-transparent would be a poor place to judge a
		-- colour against.
		draw.RoundedBox(8, 20, lastY, bannerW, bannerH, Into(bg, HASClientCFG.BannerBG, 217))
		draw.SimpleText("LAST HIDER", "BearHUD_Big", pw / 2, lastY + 16,
			Into(title, HASClientCFG.LastHiderTitle, 255), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText("PlayerName", "BearHUD_Medium", pw / 2, lastY + 38,
			color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

		-- The adrenaline text pulses in world, so it pulses here.
		local pulse = math.abs(math.sin(RealTime() * 2.5)) * 0.6 + 0.2
		draw.SimpleText("YOU ARE THE LAST ONE", "BearHUD_Small", pw / 2, lastY + bannerH + 24,
			Into(sub, HASClientCFG.AdrenalineText, math.floor(pulse * 200 + 55)),
			TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end

	-- Fires on click rather than continuously. An unprompted full-screen pulse in a settings
	-- menu is the exact thing the intensity slider exists to let people turn off, so looping
	-- it would be a poor way to present that control.
	local flashBtn = vgui.Create("DButton", root)
	flashBtn:SetText("Test screen flash")
	flashBtn:SetTextColor(color_white)
	flashBtn:SetSize(w - 40, 26)
	flashBtn:SetPos(20, h - 40)
	flashBtn.DoClick = function() root._flash = RealTime() + 1.2 end
	flashBtn.Paint = function(s, pw, ph)
		surface.SetDrawColor(50, 50, 58)
		surface.DrawRect(0, 0, pw, ph)
		surface.SetDrawColor(90, 90, 100)
		surface.DrawOutlinedRect(0, 0, pw, ph)
	end

	-- Scaled by the same FlashIntensity the real washes use, so at 0 this button does
	-- visibly nothing — which is the setting demonstrating itself rather than a number to
	-- take on trust.
	local fx = Color(0, 0, 0)
	root.PaintOver = function(_, pw, ph)
		if not root._flash or RealTime() > root._flash then return end

		local left = root._flash - RealTime()
		Into(fx, HASClientCFG.CatchFlash,
			math.floor(220 * (left / 1.2) * HASClientCFG.FlashIntensity))

		surface.SetDrawColor(fx)
		surface.DrawRect(0, 0, pw, ph)
	end

	return root
end

-- ============================================================================
-- REGISTRATION
-- ============================================================================

-- Groups the flat declaration list from cl_config.lua into the host's section shape.
local function BuildSections()
	local order, buckets = {}, {}

	for _, s in ipairs(HASClientCFG.GetSettings()) do
		if not buckets[s.section] then
			buckets[s.section] = {}
			order[#order + 1] = s.section
		end

		local key = s.key
		local row = { label = s.label, type = s.type }

		row.get = function() return HASClientCFG[key] end

		-- A colour row is get-only by contract: it returns the LIVE table and the host writes
		-- channels into it in place, which is what makes the aura pick a change up on the next
		-- frame. Sliders and toggles hold values rather than tables, so those need a setter.
		if s.type ~= "color" then
			row.set = function(v) HASClientCFG.Set(key, v) end
			row.min, row.max, row.decimals = s.min, s.max, s.decimals
		end

		local bucket = buckets[s.section]
		bucket[#bucket + 1] = row
	end

	local out = {}
	for _, name in ipairs(order) do
		out[#out + 1] = { name = name, rows = buckets[name] }
	end
	return out
end

hook.Add("PS_CollectAppearanceProviders", "HideAndSeekAppearance", function(add)
	add({
		name     = "Hide and Seek",
		sections = BuildSections(),
		previews = {
			{ label = "Aura",      build = BuildAuraPreview },
			{ label = "Caught",    build = BuildCatchPreview },
		},
		save     = function() HASClientCFG.Save() end,
		reset    = function() HASClientCFG.ResetToDefaults() end,
	})
end)
