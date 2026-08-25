--[[
	Bear vs. Victims v2 - Language System
	Loads language files and provides client convar switching.
]]

BearLang = BearLang or {}

-- Defaults (overwritten by lang file)
BearLang.gmhelp              = "Welcome to Bear vs. Victims!"
BearLang.bearunfrozentimer   = "Bear will be unfrozen in "
BearLang.bearisfree          = "Bear is now free! Good luck!"
BearLang.bearAFK             = "Bear was AFK and sent to spectators."
BearLang.VictimsWin          = "Time Up - Victims Win!"
BearLang.BearWin             = "Bear Wins!"
BearLang.DrawRnd             = "Draw, everyone loses!"
BearLang.plyIsNowSpec        = " is now Spectating."
BearLang.plyIsNowTeam        = " is now "
BearLang.VictimsTeamName     = "Victims"
BearLang.BearTeamName    = "Bear"
BearLang.OnInfectionRound    = "Infection mode activated. During this round, all died Victims become Bears."

if SERVER then
	-- Send all lang files to clients and load the default one
	COREFW:IncludeDir("lang")
	include("lang/cl_" .. BearCFG.ServerDefaultLang .. ".lua")
end

if CLIENT then
	local cvarObj = CreateClientConVar("bear_lang", BearCFG.ServerDefaultLang, true)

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

	Bear = Bear or {}
	Bear.CurrentLang = bear_lang and bear_lang:GetString() or "english"
end
