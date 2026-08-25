-- Plugin system: allows devs to add files to gamemode/plugins/ folder
BearCFG.Plugins  = BearCFG.Plugins  or {}
BearLang.Plugins = BearLang.Plugins or {}

if SERVER then
	-- Server discovers plugins from disk and includes them
	local pluginFiles = file.Find("gamemodes/" .. GM.FolderName .. "/gamemode/plugins/*.lua", "GAME")
	for _, pluginFile in ipairs(pluginFiles) do
		COREFW:Include("plugins/" .. pluginFile)
	end
	-- Store the list so it can be sent to clients via shared table
	BearCFG.Plugins._fileList = pluginFiles
	print("[Bear] Plugins loaded: " .. #pluginFiles .. " file(s) (SERVER)")
else
	-- Client: file.Find with GAME/LUA doesn't reliably find gamemode files.
	-- Instead, try common paths and include whatever works.
	-- The server already called AddCSLuaFile for each plugin.
	local tried, loaded = 0, 0
	local paths = {
		"gamemodes/" .. GM.FolderName .. "/gamemode/plugins/*.lua",
		GM.FolderName .. "/gamemode/plugins/*.lua",
		"plugins/*.lua",
	}
	local pluginFiles = {}
	for _, pattern in ipairs(paths) do
		pluginFiles = file.Find(pattern, "LUA")
		if #pluginFiles > 0 then break end
	end
	if #pluginFiles > 0 then
		for _, pluginFile in ipairs(pluginFiles) do
			COREFW:Include("plugins/" .. pluginFile)
			loaded = loaded + 1
		end
	else
		-- Last resort: directly include known shared/client plugins
		local knownPlugins = {
			"plugins/sh_crouch_climb.lua",
			"plugins/sh_chat_tags.lua",
			"plugins/sh_ladder_boost.lua",
			"plugins/sh_bear_traitor.lua",
		}
		for _, path in ipairs(knownPlugins) do
			local ok = pcall(include, path)
			if ok then loaded = loaded + 1 end
		end
	end
	print("[Bear] Plugins loaded: " .. loaded .. " file(s) (CLIENT)")
end
