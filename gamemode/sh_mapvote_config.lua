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
	"gm_rayman2_fairyglade_a6",
	"gm_chinese_v1",
	"gm_parallax",
	"ph_construction_site",
	"ttt_forest_final",
	"gm_arena_submerge",
	"gm_grenze_mall",
	"gm_defocus",
	-- Add your small maps here
}

-- Medium maps: shown when 11-30 players online
MapVoteCFG.MediumMaps = {
	"ttt_kakariko_v4a",
	"gm_lasertag_arena",
	"gm_parallax",
	"gm_phantasmagoria",
	"pvb_fort_sunny",
	"ttt_cipher",
	"zs_castle_keep_snowy",
	"gm_surge",
	"ph_festive_mansion",
	"ttt_grovestreet_a13",
	"zs_castle_keep_snowy",
	"hs_underground_lab",
	"gm_grenze_mall",
	"cs_parkhouse",
	"ttt_rooftops_2016",
	"mu_springbreak",
	"ttt_museum_heist_v6",
	"ttt_waterworld_remastered_2020",
	"ttt_island_2013",
	"ttt_oldruins",
	"ttt_simpsons_b2",
	-- Add your medium maps here
}

-- Large maps: shown when 11+ players online
MapVoteCFG.LargeMaps = {
	"gm_dissonance",
	"zm_neko_athletic_park_v2",
	"gm_briocolage",
	"gm_triphouse",
	"ttt_dolls",
	"ttt_krustycrab",
	"dm_supermarioworld",
	-- Add your large maps here
}

-- Player count thresholds
MapVoteCFG.SmallMapMaxPlayers = 10   -- Show small maps when player count is <= this
MapVoteCFG.MediumMapMinPlayers = 11  -- Show medium/large maps when player count is >= this
