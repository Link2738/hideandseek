--[[
	Hide and Seek - Language System
	Loads language files and provides client convar switching.
]]

HASLang = HASLang or {}

-- Announcement wording, keyed as in sh_messages.lua. Filled by the language files.
HASLang.Ann = HASLang.Ann or {}

-- Defaults (overwritten by lang file)
HASLang.gmhelp              = "Welcome to Hide and Seek!"
HASLang.hidetimer           = "Hide! The seeker can see in "
HASLang.seekerchosen        = "The seeker can see. Run."
HASLang.seekerAFK           = "The seeker was AFK and sent to spectators."
HASLang.HidersWin           = "Time Up - the Hiders Win!"
HASLang.SeekersWin          = "Everyone was found - the Seekers Win!"
HASLang.DrawRnd             = "Draw, everyone loses!"
HASLang.plyIsNowSpec        = " is now Spectating."
HASLang.plyIsNowTeam        = " is now "
HASLang.lastHider            = "is the last hider."
HASLang.HidersTeamName      = "Hiders"
HASLang.SeekersTeamName     = "Seekers"

-- Where the language files are: "<gamemode folder>/gamemode/lang", the path a gamemode's own
-- files have on the LUA search path.
--
-- This used to search "lang/*", which does not reach into the gamemode at all. It found
-- nothing on either realm and sent nothing to clients, and the defaults above hid it. The
-- round announcement templates live only in the language files, so announcements printed
-- nothing in chat. Same fix as Murder's sh_lang.lua.
--
-- Captured now: GM only exists while the gamemode is loading, and the language can change
-- long after that.
local ROOT = string.Replace(GM.Folder or "gamemodes/hideandseek", "gamemodes/", "") .. "/gamemode/lang"

local function LoadLangFolder(code)
	local folder = ROOT .. "/" .. code:lower()
	local files = file.Find(folder .. "/cl_*.lua", "LUA")
	if not files or #files == 0 then return false end

	-- The language files set GM.SuicideString. GM only exists during loading, so a language
	-- change later on points it at the running gamemode for the duration of the include.
	local borrowed = GM == nil and GAMEMODE ~= nil
	if borrowed then GM = GAMEMODE end
	for _, f in ipairs(files) do include(folder .. "/" .. f) end
	if borrowed then GM = nil end

	return true
end

if SERVER then
	local _, dirs = file.Find(ROOT .. "/*", "LUA")
	for _, d in ipairs(dirs or {}) do
		for _, f in ipairs(file.Find(ROOT .. "/" .. d .. "/*.lua", "LUA")) do
			AddCSLuaFile(ROOT .. "/" .. d .. "/" .. f)
		end
	end

	if not LoadLangFolder("en") then
		ErrorNoHalt("[HAS] English language file not found under " .. ROOT .. "/en - announcements will be blank.\n")
	end
end

if CLIENT then
	local function LoadLang(code)
		-- English first, always, then the chosen language over the top, so a translation
		-- missing a key shows the English line instead of nothing. A connected client cannot
		-- always file.Find inside a gamemode folder, so English falls back to being included
		-- by name.
		if not LoadLangFolder("en") then
			include(ROOT .. "/en/cl_english.lua")
		end
		if code and code ~= "" and code:lower() ~= "en" then LoadLangFolder(code) end
	end

	local gmod_lang = GetConVar("gmod_language")
	local code = gmod_lang and gmod_lang:GetString() or "en"
	LoadLang(code)

	cvars.AddChangeCallback("gmod_language", function(_, _, newval)
		LoadLang(newval)
	end, "HASLangReload")

	HAS = HAS or {}
	HAS.CurrentLang = code
end
