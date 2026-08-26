--[[
	cl_movement.lua — the owner's movement tuning panel.

	Four sliders, applied the moment you release one, so you can stand in the map and feel
	the change rather than editing a config file and restarting between guesses.

	Built on PS.UI and PS.Theme rather than hand-painted derma.

	The first version was hand-painted, on the reasoning that a gameplay tool should not
	depend on PointShop being loaded to open. That reasoning did not survive contact: the
	owner gate this panel uses IS PointShop's, and the way in is a button in the shop
	header. So the dependency was already total, and all the hand-painting bought was one
	window that ignored the server's palette and matched nothing else.

	If PointShop is somehow absent the panel refuses to open and says so, rather than
	erroring halfway through building itself. That is a diagnostic, not a fallback -- there
	is no owner without PointShop either, so there would be nobody allowed to use it.

	Opened from the owner button in the shop header, or `has_movement` in console.
]]

if not CLIENT then return end

local FIELDS = {
	{ key = "JumpPower",     label = "Jump power",  min = 100, max = 400,
	  help = "Stock Source is 200. Below 150 most map geometry stops being reachable." },
	{ key = "StepSize",      label = "Step height", min = 18,  max = 64,
	  help = "Engine default is 18. How tall a ledge you walk over without jumping." },
	{ key = "AirAccelerate", label = "Air control", min = 10,  max = 1000,
	  help = "Stock is 10. High values let you steer freely mid-air." },
	{ key = "Gravity",       label = "Gravity",     min = 200, max = 800,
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

	-- Pushed into an open panel without firing the change callback, or the server's own
	-- broadcast would bounce straight back as a fresh Set.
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
	local T, UI = PS and PS.Theme, PS and PS.UI
	if not (T and UI) then
		chat.AddText(Color(255, 150, 150), "[HAS] PointShop is not loaded; the movement panel needs it.")
		return
	end

	local M = T.Metrics
	local rowH = 62

	local f = UI.Frame({
		title = "Movement",
		w     = 440,
		h     = M.HeaderH + #FIELDS * rowH + 86,
	})
	panel = f

	-- Status strip under the header, saying whether this client can actually change
	-- anything. A non-owner can open this and read the values -- the server's jump power is
	-- not a secret, and an admin working out why a map feels wrong should not need owner to
	-- look -- so the panel has to say plainly why the sliders do not move.
	local strip = vgui.Create("DPanel", f)
	strip:Dock(TOP)
	strip:SetTall(26)
	strip.Paint = function(_, w, h)
		T.PaintStatusStrip(w, h, owner and "Live · saved to the server"
			or "Read only · owner required")
	end

	local body = vgui.Create("DPanel", f)
	body:Dock(FILL)
	body:DockMargin(M.Margin, M.Margin, M.Margin, M.Margin)
	body.Paint = function(_, w, h) T.PaintPanelBody(w, h) end

	local rows = {}

	for i, fld in ipairs(FIELDS) do
		local row = vgui.Create("DPanel", body)
		row:Dock(TOP)
		row:SetTall(rowH)
		row:DockMargin(M.Margin, i == 1 and M.Margin or 0, M.Margin, M.Gap)
		row.Paint = function(_, w, h)
			T.PaintRow(row, w, h, i, false)
			draw.SimpleText(fld.help, "PS_Default", M.Margin, h - 14,
				T.TextDim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
		end

		local sl = vgui.Create("DNumSlider", row)
		sl:Dock(TOP)
		sl:DockMargin(M.Margin, 4, M.Margin, 0)
		sl:SetTall(28)
		sl:SetText(fld.label)
		sl:SetMin(fld.min)
		sl:SetMax(fld.max)
		sl:SetDecimals(0)
		sl:SetEnabled(owner)
		sl.Label:SetFont("PS_Default")
		sl.Label:SetTextColor(owner and T.Text or T.TextDim)

		-- Debounced. A slider dragged across its range fires per frame, and every one of
		-- those writes the file and re-applies to every player on the server.
		sl.OnValueChanged = function(s, v)
			if s._quiet or not owner then return end
			timer.Remove("HAS_MoveSend_" .. fld.key)
			timer.Create("HAS_MoveSend_" .. fld.key, 0.15, 1, function() Send(fld.key, v) end)
		end

		rows[fld.key] = sl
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

	local note = vgui.Create("DLabel", body)
	note:Dock(BOTTOM)
	note:DockMargin(M.Margin, M.Gap, M.Margin, M.Margin)
	note:SetTall(30)
	note:SetWrap(true)
	note:SetFont("PS_Default")
	note:SetTextColor(T.TextDim)
	note:SetText("Changes apply to everyone immediately and survive a restart. Walk and run speeds are per-team and live in sh_config.lua.")

	f:Refresh()
end

-- Registers as an owner tool, which puts a button in the PointShop header for the owner and
-- nobody else -- it is not built at all for other players, so there is nothing to find.
hook.Add("PS_CollectOwnerTools", "HAS_MovementTool", function(add)
	add("Movement", Open)
end)

concommand.Add("has_movement", Open, nil, "Open the movement tuning panel.")

-- Values are wanted before the panel is first opened, so it populates rather than showing
-- every slider at its minimum for a frame.
hook.Add("InitPostEntity", "HAS_MovementRequest", function()
	timer.Simple(2, Request)
end)
