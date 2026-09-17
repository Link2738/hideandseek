-- MapVote Configuration
-- Add your maps to the Maps table below

MapVoteCFG = MapVoteCFG or {}

-- Vote duration in seconds
MapVoteCFG.VoteDuration = 20

-- Number of maps to show in vote
MapVoteCFG.MapsPerVote = 8

-- Prevent same map from being voted twice in X rounds
MapVoteCFG.RevoteBanRounds = 2

-- Map list (legacy - kept for backwards compatibility)
MapVoteCFG.Maps = {
	"gm_construct",
	"gm_flatgrass",
	"gm_chinese_v1",
}

-- Map size categories (for player count filtering)
-- Small maps: shown when 2-10 players online
MapVoteCFG.SmallMaps = {
	"gb_rayman2_fairyglade",
	"gm_chinese_v1",
	"gb_parallax",
	"gb_construction_site",
	"gb_forest_final",
	"gm_grenze_mall",
	"gb_defocus",
	-- Add your small maps here
}

-- Medium maps: shown when 11-30 players online
MapVoteCFG.MediumMaps = {
	"gb_kakariko_",
	"gb_lasertag_arena",
	"gb_parallax",
	"gb_phantasmagoria",
	"gb_fort_sunny",
	"gb_cipher",
	"gb_castle_keep_snowy",
	"gb_surge",
	"ph_festive_mansion",
	"gb_grovestreet",
	"gb_castle_keep_snowy",
	"gb_underground_lab",
	"gm_grenze_mall",
	"gb_parkhouse",
	"ttt_rooftops_2016",
	"gb_springbreak",
	"gb_museum_heist",
	"gb_waterworld_remastered_2020",
	"gb_island_2013",
	"gb_oldruins",
	"gb_simpsons",
	-- Add your medium maps here
}

-- Large maps: shown when 11+ players online
MapVoteCFG.LargeMaps = {
	"gb_dissonance",
	"gb_neko_athletic_park",
	"gb_briocolage",
	"gb_triphouse",
	"gb_dolls",
	"gb_krusty_krab_large",
	"gb_supermarioworld",
	-- Add your large maps here
}

-- Player count thresholds
MapVoteCFG.SmallMapMaxPlayers = 10   -- Show small maps when player count is <= this
MapVoteCFG.MediumMapMinPlayers = 11  -- Show medium/large maps when player count is >= this
