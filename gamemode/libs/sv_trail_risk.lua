--[[
	Hide and Seek - Trail risk/reward

	Wearing a trail makes you easier to follow, so wearing one through the round pays more.
	Tracks how long each player has a trail on during the round and turns it into a payout
	multiplier (GetMultiplier), which the round reward code applies.

	This lived in the PointShop (autorun/server/sv_trail_risk_reward.lua) and had to guess which
	gamemode it was in -- BearCFG.BearStuckTime or HASCFG.HideTime -- and read the shop's raw
	inventory. It is round reward logic, so it is the gamemode's, and it talks to the shop only
	through the public API:

	  PS:EquippedItems(ply, "trail")   is a trail on
	  PS:ItemInfo(id).type             was that item a trail
	  PS_ItemUpdated                   a trail went on or off

	The hook names match the shop's old file, so these replace its hooks until that file is
	deleted.

	Config: HASCFG.TrailMinTimeForBonus, TrailFullRoundMultiplier, TrailMultiplierTiers, and
	HASCFG.HideTime as the grace period for putting one on at round start.
]]

TrailRisk = {}

-- Swapping one trail for another arrives as a holster then an equip. An equip this soon after a
-- holster counts as the same trail staying on, so a swap does not cost the full-round bonus.
-- This replaces a 1.5-second timer that used to run after every holster to find that out.
local SWAP_GAP = 1.5

function TrailRisk.HasTrailEquipped(ply)
	return PS ~= nil and PS.EquippedItems ~= nil and #PS:EquippedItems(ply, "trail") > 0
end

function TrailRisk.InitPlayer(ply)
	local hasTrail = TrailRisk.HasTrailEquipped(ply)
	ply._TrailRisk = {
		wearing     = hasTrail,
		equipTime   = hasTrail and CurTime() or 0,
		totalTime   = 0,
		graceUntil  = CurTime() + (HASCFG.HideTime or 30),
		fullRound   = hasTrail,
		holsterTime = nil,
	}
end

function TrailRisk.Finalize(ply)
	local tr = ply._TrailRisk
	if not tr then return end
	if tr.wearing then
		tr.totalTime = tr.totalTime + (CurTime() - tr.equipTime)
		tr.wearing = false
	end
end

function TrailRisk.GetMultiplier(ply, cfg)
	local tr = ply._TrailRisk
	if not tr then return 1.0 end

	if tr.wearing then
		tr.totalTime = tr.totalTime + (CurTime() - tr.equipTime)
		tr.equipTime = CurTime()
	end

	if tr.totalTime < (cfg.TrailMinTimeForBonus or 30) then return 1.0 end

	if tr.fullRound and tr.wearing then
		return cfg.TrailFullRoundMultiplier or 2.0
	end

	local tiers = cfg.TrailMultiplierTiers or { {1, 1.15}, {2, 1.30}, {3, 1.50}, {4, 1.75} }
	local totalMinutes = tr.totalTime / 60
	local mult = 1.0
	for _, tier in ipairs(tiers) do
		if totalMinutes >= tier[1] then mult = tier[2] end
	end
	return mult
end

function TrailRisk.GetTrailTime(ply)
	local tr = ply._TrailRisk
	if not tr then return 0 end
	return tr.totalTime + (tr.wearing and (CurTime() - tr.equipTime) or 0)
end

hook.Add("OnRoundStart", "TrailRisk_RoundStart", function()
	for _, ply in ipairs(player.GetAll()) do TrailRisk.InitPlayer(ply) end
end)

hook.Add("OnRoundEnd", "TrailRisk_RoundEnd", function()
	for _, ply in ipairs(player.GetAll()) do TrailRisk.Finalize(ply) end
end)

hook.Add("PS_ItemUpdated", "TrailRisk_ItemChanged", function(ply, item_id, action)
	local tr = ply._TrailRisk
	if not tr or not GAMEMODE:InRound() then return end

	local info = PS:ItemInfo(item_id)
	if not info or info.type ~= "trail" then return end

	if action == PS_ITEM_EQUIP then
		if tr.wearing then return end
		tr.wearing = true
		tr.equipTime = CurTime()

		if CurTime() <= tr.graceUntil then
			tr.fullRound = true
		elseif tr.holsterTime and CurTime() - tr.holsterTime > SWAP_GAP then
			-- Off for longer than a swap: not worn through the round.
			tr.fullRound = false
		end

	elseif action == PS_ITEM_HOLSTER and tr.wearing then
		tr.totalTime = tr.totalTime + (CurTime() - tr.equipTime)
		tr.wearing = false
		tr.equipTime = 0
		tr.holsterTime = CurTime()
	end
end)

hook.Add("PlayerDisconnected", "TrailRisk_Disconnect", function(ply)
	ply._TrailRisk = nil
end)
