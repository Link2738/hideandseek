--[[
	Bear vs. Victims - Chat Rank Tags

	INTENTIONALLY EMPTY.

	Rank tags are handled by the BetterChat addon, not by this gamemode. The original
	implementation here hooked PlayerSay and returned "" to suppress the default chat
	message, which swallowed BetterChat's messages entirely — so it was disabled.

	What used to live here (all removed, see git history if you need it):
	  - a RankTags table mapping usergroup -> {label, colour}
	  - a PlayerSay hook that networked tag data over a "BearChatTag" net message
	  - the matching client receiver that drew the coloured line

	Note the old code registered util.AddNetworkString("BearChatTag") *inside* the
	disabled block, so that net string was never actually registered — anything trying
	to use it would have errored.

	If you ever want gamemode-owned chat tags again, they must not return "" from
	PlayerSay while BetterChat is installed.
]]
