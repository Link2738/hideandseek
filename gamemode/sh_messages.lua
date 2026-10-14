--[[
	Hide and Seek - Chat announcements and the round result banner

	Both are sent as small IDs and worded on the client from its language file, so every
	player reads their own language and the wire carries a few bytes rather than a sentence.

	These used to live in the PointShop (PS_ANNOUNCE, PS_BroadcastAnnouncement, RRTEXT_*,
	PS_ResolveRRText), which meant the shop carried this gamemode's chat lines and read
	HASLang. They are the gamemode's, so they live here. The shop's notifications for round
	rewards are still shop notifications; the gamemode declares those in pointshop.lua.

	Wording: HASLang.Ann[key] in lang/<code>/cl_*.lua. The result banner reuses the HASLang
	strings the round code already compares against (HidersWin, SeekersWin, DrawRnd).
]]

HAS = HAS or {}

-- ============================================================================
-- ANNOUNCEMENTS
-- ============================================================================

-- Order is the wire ID, so add to the END. Both realms load this file, so both agree.
--   s = string, u = unsigned integer
local ANNOUNCEMENTS = {
	{ "seeker_chosen",  { "s", "u" } },  -- seeker's name, blind seconds
	{ "seeker_can_see", {} },
	{ "seeker_afk",     { "s" } },       -- seeker's name
	{ "player_left",    { "s" } },       -- player name
}

local ANN_BITS = 6
local annByKey = {}
for id, def in ipairs(ANNOUNCEMENTS) do annByKey[def[1]] = id end

if SERVER then
	util.AddNetworkString("HAS_Announce")

	-- HAS.Announce(key, ...) -- to everyone.
	function HAS.Announce(key, ...)
		local id = annByKey[key]
		if not id then
			ErrorNoHalt("[HAS] Unknown announcement '" .. tostring(key) .. "'.\n")
			return
		end

		local args = { ... }
		net.Start("HAS_Announce")
			net.WriteUInt(id, ANN_BITS)
			for i, t in ipairs(ANNOUNCEMENTS[id][2]) do
				if t == "u" then
					net.WriteUInt(tonumber(args[i]) or 0, 24)
				else
					net.WriteString(tostring(args[i] or ""))
				end
			end
		net.Broadcast()
	end
end

if CLIENT then
	net.Receive("HAS_Announce", function()
		local def = ANNOUNCEMENTS[net.ReadUInt(ANN_BITS)]
		if not def then return end

		local params = {}
		for i, t in ipairs(def[2]) do
			params[i] = (t == "u") and net.ReadUInt(24) or net.ReadString()
		end

		local tpl = HASLang and HASLang.Ann and HASLang.Ann[def[1]]
		chat.AddText(Color(255, 200, 50), tpl and tpl(params) or def[1])
	end)
end

-- ============================================================================
-- ROUND RESULT BANNER
-- ============================================================================

-- Sent as the RRTextID global.
HAS.RR = {
	NONE        = 0,
	HIDERS_WIN  = 1,
	SEEKERS_WIN = 2,
	DRAW        = 3,
}

if CLIENT then
	function HAS.ResolveRRText(id)
		local L = HASLang or {}
		if id == HAS.RR.HIDERS_WIN  then return L.HidersWin or "Hiders Win!" end
		if id == HAS.RR.SEEKERS_WIN then return L.SeekersWin or "Seekers Win!" end
		if id == HAS.RR.DRAW        then return L.DrawRnd or "Draw!" end
		return ""
	end
end
