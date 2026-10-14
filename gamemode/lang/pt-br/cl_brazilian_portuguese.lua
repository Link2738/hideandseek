LANG_CODE = "pt-br"
-- brazilian_portuguese localization — Hide and Seek

HASLang.gmhelp = [[Welcome to Hide and Seek!

Every round starts with everyone hiding. After a few seconds one player is picked to seek,
wherever they happen to be standing.

Anyone the seeker touches joins them and starts seeking too, so the hunt grows as the round
goes on. Hiders win by lasting until the clock runs out; seekers win by finding everyone.

Seekers are outlined. Hiders are not.

Have fun!]]

HASLang.hidetimer        = "Hide! The seeker can see in "
HASLang.seekerchosen     = "The seeker can see. Run."
HASLang.seekerAFK        = "The seeker didn't move since the round started, and was sent to spectators for being AFK."
HASLang.HidersWin        = "Time Up - the Hiders Win!"
HASLang.SeekersWin       = "Everyone was found - the Seekers Win!"
HASLang.DrawRnd          = "Draw, everyone loses!"
HASLang.plyIsNowSpec     = " is now Spectating."
HASLang.plyIsNowTeam     = " is now "

HASLang.lastHider         = "is the last hider."
HASLang.HidersTeamName   = "Hiders"
HASLang.SeekersTeamName  = "Seekers"

GM.SuicideString = "gave themselves up."

-- ============================================================================
-- ANNOUNCEMENT TEMPLATES — resolved client-side from GM_Announcement IDs
-- ============================================================================

PS_ANNOUNCE_TEMPLATES = PS_ANNOUNCE_TEMPLATES or {}

local A = PS_ANNOUNCE_TEMPLATES

A["ann.seeker_chosen"]    = function(p) return p[1] .. " is seeking, and is blind for " .. p[2] .. " seconds. Hide." end
A["ann.seeker_can_see"]   = function() return "The seeker can see. Good luck." end
A["ann.seeker_afk"]       = function(p) return p[1] .. " " .. (HASLang.seekerAFK or "was AFK.") end
A["ann.player_left_has"]  = function(p) return p[1] .. " has left the server." end
