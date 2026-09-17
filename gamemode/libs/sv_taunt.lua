--[[
    Bear vs. Victims - Taunt System (server)
    Victims only. F4 key triggers a random taunt sound.
    Gives PointShop points on use. Cooldown prevents spam.
    Config lives in sh_config.lua under HASCFG.Taunts / HASCFG.TauntsDir etc.
]]

-- Always register the net string so clients never get "unpooled" errors
util.AddNetworkString("BearTaunt")

if BearTaunt_Loaded then return end
BearTaunt_Loaded = true

if not HASCFG.Taunts then return end

-- ── Tell clients to download taunt sounds ──────────────────────────────────
-- resource.AddFolder was removed from GMod; enumerate files and add individually.
if SERVER then
	hook.Add("Initialize", "BearTaunt_ResourceFiles", function()
		local dirs = {
			"sound/bear/taunts",
			"sound/bear/taunts/short",
			"sound/bear/taunts/bear",
			"sound/bear/taunts/bear/short",
			"sound/bear/taunts/victims",
			"sound/bear/taunts/victims/short",
		}
		for _, dir in ipairs(dirs) do
			local files = file.Find(dir .. "/*", "GAME")
			for _, f in ipairs(files) do
				local ext = string.lower(string.sub(f, -4))
				if ext == ".wav" or ext == ".mp3" or ext == ".ogg" then
					resource.AddFile(dir .. "/" .. f)
				end
			end
		end
	end)
end
-- ── Scan sound directories ──────────────────────────────────────────────────
local tauntsDir = HASCFG.TauntsDir

local function filterSounds(files)
    local out = {}
    for _, f in ipairs(files or {}) do
        local ext = string.lower(string.sub(f, -4))
        if ext == ".wav" or ext == ".mp3" or ext == ".ogg" then
            out[#out + 1] = f
        end
    end
    return out
end

-- file.Find searches all mounted paths including the gamemode's content folder
-- Try both "GAME" and "MOD" search paths for compatibility
local function findSounds(relPath)
    local results = file.Find("sound/" .. relPath .. "/*", "GAME")
    if #results == 0 then
        results = file.Find("sound/" .. relPath .. "/*", "MOD")
    end
    return filterSounds(results)
end

-- Long taunts (25s cooldown, full points)
local sharedLong  = findSounds(tauntsDir)
local bearLong    = findSounds(tauntsDir .. "/bear")
local victimLong  = findSounds(tauntsDir .. "/victims")

-- Short taunts (8s cooldown, fewer points)
local sharedShort = findSounds(tauntsDir .. "/short")
local bearShort   = findSounds(tauntsDir .. "/bear/short")
local victimShort = findSounds(tauntsDir .. "/victims/short")

print(string.format("[BearTaunt] Loaded: %d shared, %d shared-short, %d bear, %d bear-short, %d victim, %d victim-short",
    #sharedLong, #sharedShort, #bearLong, #bearShort, #victimLong, #victimShort))

-- Weighted pool, built once at load instead of per taunt.
-- 40% shared long, 20% shared short, 30% victim long, 10% victim short — the doubled
-- entries are the weighting.
local TauntPool = {}
local function addTaunts(files, dir, cooldown)
    for _, f in ipairs(files) do
        TauntPool[#TauntPool + 1] = { path = tauntsDir .. "/" .. dir .. f, cooldown = cooldown }
    end
end

addTaunts(sharedLong,   "",                 25)
addTaunts(sharedLong,   "",                 25)   -- weight x2
addTaunts(sharedShort,  "short/",            8)
addTaunts(bearLong,     "bear/",            25)
addTaunts(bearShort,    "bear/short/",       8)
addTaunts(victimLong,   "victims/",         25)
addTaunts(victimLong,   "victims/",         25)   -- weight x2
addTaunts(victimShort,  "victims/short/",    8)

print(string.format("[BearTaunt] Weighted pool: %d entries", #TauntPool))
-- ── Player meta helpers ─────────────────────────────────────────────────────
local meta = FindMetaTable("Player")

function meta:BearTauntTimer(duration)
    local isShort = duration < 20
    if HASCFG.TauntPoints and self.PS_GivePoints then
        local pts = isShort and (HASCFG.ShortTauntPoints or 5) or (HASCFG.LongTauntPoints or 10)
        local trailMsg = ""
        if HASCFG.TrailRiskReward and TrailRisk and TrailRisk.HasTrailEquipped(self) then
            pts = pts + (isShort and (HASCFG.TrailTauntBonusShort or 10) or (HASCFG.TrailTauntBonusLong or 15))
            trailMsg = " (Trail bonus!)"
        end
        self:PS_GivePoints(pts)
        self:PS_Notify("You get " .. pts .. " " .. (PS and PS.Config and PS.Config.PointsName or "Points") .. " for taunting!" .. trailMsg)
    end

    if self:IsVIPorAdmin() then
        self.TauntCooldown = nil
        return false
    end

    self.TauntCooldown = true
    timer.Create(self:SteamID() .. "_BearTauntCooldown", duration, 1, function()
        self.TauntCooldown = nil
    end)
    return true
end

-- ── Net message + Taunt trigger (F4 key sent from client) ─────────────────
net.Receive("BearTaunt", function(len, ply)
    -- Server-side debounce: ignore duplicate net messages within 1 second
    if not IsValid(ply) then return end
    if ply._lastTauntNet and CurTime() - ply._lastTauntNet < 1 then return end
    ply._lastTauntNet = CurTime()
    BearTaunt_TryTaunt(ply)
end)

function BearTaunt_TryTaunt(ply)
    if not IsValid(ply) then return end
    if not ply:Alive() or ply:IsObserver() then return end
    if ply.TauntBanned == true then return end

    if ply.TauntCooldown == true then
        ply:ChatPrint("You must wait before taunting again!")
        return
    end

    -- Only victims taunt
    if ply:Team() ~= TEAM_HIDE then return end

    if #TauntPool == 0 then return end

    local pick = TauntPool[math.random(#TauntPool)]
    ply:EmitSound(pick.path)
    ply:BearTauntTimer(pick.cooldown)
end

-- ── Reset all cooldowns at round start ─────────────────────────────────────
hook.Add("OnRoundStart", "BearTaunt_ResetCooldowns", function()
    for _, ply in ipairs(player.GetAll()) do
        if IsValid(ply) then
            timer.Remove(ply:SteamID() .. "_BearTauntCooldown")
            ply.TauntCooldown = nil
        end
    end
end)

-- FIX: Clean up taunt timer when a player disconnects to avoid dangling closure reference
hook.Add("PlayerDisconnected", "BearTaunt_DisconnectCleanup", function(ply)
    if IsValid(ply) then
        timer.Remove(ply:SteamID() .. "_BearTauntCooldown")
        ply.TauntCooldown = nil
    end
end)

