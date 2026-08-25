--[[
	Bear vs. Victims v2 - Admin Commands
	ULX commands for server administration
]]

if not ULX then return end

local ulx = ULX
local ACCESS_ADMIN = "ulx_cexec"

-- Spawn bots command
local function ulx_spawnbots(calling_ply, num_bots)
	num_bots = tonumber(num_bots) or nil

	-- Get server player limit
	local maxplayers = game.MaxPlayers()
	local current_players = #player.GetAll()

	-- Determine how many bots to spawn
	local bots_to_spawn = 0
	if num_bots then
		bots_to_spawn = math.min(num_bots, maxplayers - current_players)
		if bots_to_spawn < 0 then bots_to_spawn = 0 end
	else
		bots_to_spawn = maxplayers - current_players
	end

	if bots_to_spawn <= 0 then
		ulx.fancyLogAdmin(calling_ply, false, "#A tried to spawn bots but server is full")
		ULib.tsay(calling_ply, "Server is full! Cannot spawn bots.", false)
		return
	end

	-- Spawn the bots
	local spawned = 0
	for i = 1, bots_to_spawn do
		local bot = player.CreateNextBot("bot_" .. i)
		if IsValid(bot) then
			spawned = spawned + 1
			-- Auto-team bots to victims
			timer.Simple(0.5, function()
				if IsValid(bot) then
					bot:SetTeam(TEAM_VICTIMS)
				end
			end)
		end
	end

	ulx.fancyLogAdmin(calling_ply, true, "#A spawned #s bots (" .. spawned .. "/" .. bots_to_spawn .. ")")
	ULib.tsay(nil, calling_ply:Nick() .. " spawned " .. spawned .. " bot(s)!", false)
end

ulx.concommand(ACCESS_ADMIN, "ulx spawnbots", ulx_spawnbots, "!spawnbots [number]", true)
