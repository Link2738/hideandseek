--[[
	Hide and Seek - Language System
	Loads language files and provides client convar switching.
]]

HASLang = HASLang or {}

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

if SERVER then
	-- Send all lang files to clients and load the default one
	COREFW:IncludeDir("lang")
	include("lang/cl_" .. HASCFG.ServerDefaultLang .. ".lua")
end

if CLIENT then
	local cvarObj = CreateClientConVar("bear_lang", HASCFG.ServerDefaultLang, true)

	cvars.AddChangeCallback("bear_lang", function(_, oldval, newval)
		local path = "lang/cl_" .. newval .. ".lua"
		if file.Exists(path, "LUA") then
			include(path)
			hook.Call("BearOnLangChanged", nil, oldval, newval)
		else
			cvarObj:SetString(oldval)
			COREFW:Error("Invalid language '" .. newval .. "'. Reverted.")
		end
	end)

	local bear_lang = GetConVar("bear_lang")
	if bear_lang then
		local path = "lang/cl_" .. bear_lang:GetString() .. ".lua"
		if file.Exists(path, "LUA") then include(path) end
	end

	HAS = HAS or {}
	HAS.CurrentLang = bear_lang and bear_lang:GetString() or "english"
end
