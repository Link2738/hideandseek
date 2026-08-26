--[[
	cl_movement.lua — the owner's movement tuning panel.

	Opened with `has_movement` in console. Four sliders, applied the moment you release
	them, so you can stand in the map and feel the change rather than editing a config file
	and restarting between guesses.

	The panel is deliberately plain. It is a tool for one person on one server, not part of
	the shop UI, and wiring it through PS.Theme would make a gameplay tool depend on
	PointShop being loaded to open.

	Non-owners can open it and read the current values. They cannot move anything -- the
	sliders are disabled here, and the server rejects the message regardless. The read is
	deliberately left open: knowing the server's jump power is not a secret, and an admin
	diagnosing "why does this map feel wrong" should not need owner to look.
]]

if not CLIENT then return end

local FIELDS = {
	{ key = "JumpPower",     label = "Jump power",       min = 100, max = 400,  dec = 0,
	  help = "Stock Source is 200. Below 150 most map geometry stops being reachable." },
	{ key = "StepSize",      label = "Step height",      min = 18,  max = 64,   dec = 0,
	  help = "Engine default is 18. How tall a ledge you walk over without jumping." },
	{ key = "AirAccelerate", label = "Air control",      min = 10,  max = 1000, dec = 0,
	  help = "Stock is 10. High values let you steer freely mid-air." },
	{ key = "Gravity",       label = "Gravity",          min = 200, max = 800,  dec = 0,
	  help = "Stock is 600. Lower means longer jumps and more air time." },
}

local values = {}
local panel  = nil

local function IsOwner()
	local me = LocalPlayer()
	if not IsValid(me) then return false end
	if not PS_IsItemDefaultOwner then return false end
	return PS_IsItemDefaultOwner(me)
end

net.Receive("HAS_Movement_Sync", function()
	local n = net.ReadUInt(8)
	for _ = 1, n do
		local k = net.ReadString()
		values[k] = net.ReadFloat()
	end

	-- Push the new numbers into an open panel without firing its change callback, or the
	-- server's own broadcast would bounce straight back as a fresh Set.
	if IsValid(panel) and panel.Refresh then panel:Refresh() end
end)

local function Request()
	net.Start("HAS_Movement_Get")
	net.SendToServer()
end

local function Send(key, val)
	net.Start("HAS_Movement_Set")
		net.WriteString(key)
		net.WriteFloat(val)
	net.SendToServer()
end

local function Open()
	if IsValid(panel) then panel:Remove() end
	Request()

	local owner = IsOwner()

	local f = vgui.Create("DFrame")
	panel = f
	f:SetSize(420, 118 + #FIELDS * 66)
	f:Center()
	f:SetTitle("")
	f:SetDraggable(true)
	f:ShowCloseButton(true)
	f:MakePopup()

	f.Paint = function(s, w, h)
		surface.SetDrawColor(18, 20, 26, 250)
		surface.DrawRect(0, 0, w, h)
		surface.SetDrawColor(60, 64, 78)
		surface.DrawOutlinedRect(0, 0, w, h)

		surface.SetDrawColor(38, 42, 52)
		surface.DrawRect(1, 1, w - 2, 34)

		draw.SimpleText("Movement", "BearHUD_Small", 14, 18,
			Color(235, 238, 245), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		draw.SimpleText(owner and "live · saved to server" or "read only · owner required",
			"BearHUD_Tiny", w - 14, 18,
			owner and Color(150, 200, 160) or Color(190, 150, 150),
			TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
	end

	local rows = {}
	local y = 46

	for _, fld in ipairs(FIELDS) do
		local row = vgui.Create("DPanel", f)
		row:SetPos(12, y)
		row:SetSize(396, 60)
		row.Paint = function(s, w, h)
			surface.SetDrawColor(26, 29, 37)
			surface.DrawRect(0, 0, w, h)
			draw.SimpleText(fld.help, "BearHUD_Tiny", 8, h - 13,
				Color(125, 132, 148), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end

		local sl = vgui.Create("DNumSlider", row)
		sl:SetPos(4, 2)
		sl:SetSize(388, 32)
		sl:SetText(fld.label)
		sl:SetMin(fld.min)
		sl:SetMax(fld.max)
		sl:SetDecimals(fld.dec)
		sl:SetEnabled(owner)
		sl.Label:SetTextColor(Color(220, 224, 233))

		-- Fires on release rather than on every pixel of drag. A slider dragged across its
		-- range would otherwise send a message per frame, and each one writes the file and
		-- re-applies to every player on the server.
		sl.OnValueChanged = function(s, v)
			if s._quiet then return end
			if not owner then return end
			timer.Remove("HAS_MoveSend_" .. fld.key)
			timer.Create("HAS_MoveSend_" .. fld.key, 0.15, 1, function()
				Send(fld.key, v)
			end)
		end

		rows[fld.key] = sl
		y = y + 66
	end

	function f:Refresh()
		for key, sl in pairs(rows) do
			if values[key] then
				sl._quiet = true
				sl:SetValue(values[key])
				sl._quiet = nil
			end
		end
	end

	local note = vgui.Create("DLabel", f)
	note:SetPos(14, y + 4)
	note:SetSize(396, 40)
	note:SetWrap(true)
	note:SetFont("BearHUD_Tiny")
	note:SetTextColor(Color(125, 132, 148))
	note:SetText(owner
		and "Changes apply to everyone immediately and survive a restart. Walk and run speeds are not here — those are per-team and live in sh_config.lua."
		or  "Only the server owner can change these.")

	f:Refresh()
end

-- Registers as an owner tool, which puts a star button in the PointShop menu header for
-- the owner and nobody else -- the button is not built at all for other players, so there
-- is nothing for them to find.
hook.Add("PS_CollectOwnerTools", "HAS_MovementTool", function(add)
	add("Movement", Open)
end)

-- Kept as well. Useful when the shop is not open, and the only way in if PointShop is not
-- running at all.
concommand.Add("has_movement", Open, nil, "Open the movement tuning panel.")

-- Values are wanted before the panel is ever opened, so the first open is populated rather
-- than showing every slider at its minimum for a frame.
hook.Add("InitPostEntity", "HAS_MovementRequest", function()
	timer.Simple(2, Request)
end)
