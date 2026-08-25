--[[
	Bear vs. Victims v2 - Client Appearance Settings

	Per-player display preferences. Affects only the client that set them, never gameplay
	state, and never what anyone else sees.

	This is deliberately NOT sh_config.lua. That file is the server operator's: one value,
	authoritative for everyone, changed by editing the file. These are per-player and changed
	at runtime, from the Appearance menu the shop hosts (see cl_appearance.lua).

	READING THEM

		BearClientCFG.OutlineColour      -- a Color, reused; do not keep a reference
		BearClientCFG.OutlineThickness   -- number
		BearClientCFG.FlashIntensity     -- number, 0 to 1

	Colours are read live from this table, never cached at file scope. They are mutated in
	place when the player changes one, so a reference taken once stays valid and the change
	applies on the next frame with nothing needing to be told about it. Numbers are values
	rather than tables, so those must be read through the table each time.

	PERSISTENCE

	Two layers: the values declared below, which every client always has, and the player's
	own picks from data/hideandseek/appearance.json.

	The saved file holds BOTH, in separate sections, mirroring the shop's theme.json. Custom
	stores only what actually differs from the defaults - that is what lets a shipped colour
	change later and still reach every player who never touched it. A full snapshot would
	silently freeze every value at whatever it was the first time someone pressed Save.

	Anything unreadable falls back to defaults quietly. These are cosmetic; they must never
	be able to stop the gamemode loading.
]]

BearClientCFG = BearClientCFG or {}

local DATA_DIR  = "hideandseek"
local DATA_PATH = "hideandseek/appearance.json"

-- Ordered declaration list. One place to read to know what a player can change, and what
-- the Appearance menu builds its rows from.
local SETTINGS = {}
local BY_KEY   = {}

local function Declare(entry)
	SETTINGS[#SETTINGS + 1] = entry
	BY_KEY[entry.key] = entry
	return entry
end

local function Colour(key, section, label, r, g, b, a)
	BearClientCFG[key] = Color(r, g, b, a or 255)
	return Declare({ key = key, type = "color", section = section, label = label })
end

local function Number(key, section, label, default, min, max, decimals)
	BearClientCFG[key] = default
	return Declare({
		key = key, type = "slider", section = section, label = label,
		min = min, max = max, decimals = decimals or 2,
	})
end

local function Toggle(key, section, label, default)
	BearClientCFG[key] = default
	return Declare({ key = key, type = "toggle", section = section, label = label })
end

-- ============================================================================
-- AURA
-- ============================================================================

-- Both teams' auras are the same mechanism: a colour pair that either sits on the first
-- colour or cycles between the two. They were a static colour for bears and a forced
-- oscillation for victims, which was two implementations of one idea and left the pulse
-- unreachable in both directions — a bear you cannot pick out could not be made to move,
-- and a victim reveal you cannot look at could not be made to stop.
--
-- The pulse toggles matter for more than taste. A continuous two-colour cycle is a stronger
-- photosensitivity trigger than the one-shot screen washes further down, and it used to run
-- with no way to turn it off.
--
-- Each colour pair is shared by the outline and the through-wall fill. They are one signal
-- in two presentations, so separate colours would only let them disagree about what a
-- player is looking at.

-- Red is the shipped default for bears and the worst possible one for red-green colour
-- deficiency, as well as sinking into dark scenery. That is the whole reason this exists.
Colour("BearColourA", "Aura", "Bear aura", 255, 30, 30)
Colour("BearColourB", "Aura", "Bear aura, second colour", 255, 160, 30)
Toggle("BearPulse",   "Aura", "Pulse the bear aura", false)

-- Two ends because the point of a cycle is that no single background can hide it. A player
-- whose maps are mostly one hue needs to move the end that is losing.
Colour("RevealColourA", "Aura", "Victim reveal", 20, 110, 255)
Colour("RevealColourB", "Aura", "Victim reveal, second colour", 255, 25, 25)
Toggle("RevealPulse",   "Aura", "Pulse the victim reveal", true)

-- Shell thickness, ADDED to whatever the model is already scaled to, not multiplied.
-- Multiplying would tie the rim to the model's own size, so an alpha bear at 1.25 would get
-- a 25% thicker outline than a normal one.
--
-- The ceiling is a gameplay limit, not cosmetic caution. The shell is real geometry that
-- respects depth, so it cannot show through a wall - but a large enough shell stands far
-- enough proud of the model to poke out from behind cover the player themselves is fully
-- hidden by. The floor is above zero because a shell at exactly the model's scale z-fights
-- with it.
Number("OutlineThickness", "Aura", "Outline thickness", 0.02, 0.005, 0.08, 3)

-- Beyond this the rim is under a pixel and costs a full extra skinned model submission to
-- produce nothing. Lowering it only costs the player detail they could not see anyway;
-- raising it only costs them frames, and buys nothing, since the outline draws from
-- PrePlayerDraw and so only ever fires for players the engine already decided to draw.
Number("OutlineMaxRange", "Aura", "Outline draw distance", 2000, 500, 5000, 0)

-- ============================================================================
-- INFECTION
-- ============================================================================

Colour("InfectionFlash",     "Infection", "Infection flash",        220, 40, 40)
Colour("BannerBG",           "Infection", "Banner background",      10, 10, 18)
Colour("LMSTitle",           "Infection", "Last Man Standing title", 255, 80, 80)
Colour("LMSGlow",            "Infection", "Last Man Standing glow",  255, 200, 50)
Colour("SecondWindTitle",    "Infection", "Second Wind title",       255, 140, 40)
Colour("SecondWindSubtitle", "Infection", "Second Wind subtitle",    255, 200, 120)
Colour("SecondWindGlow",     "Infection", "Second Wind glow",        255, 100, 20)
Colour("AdrenalineText",     "Infection", "Adrenaline warning",      255, 60, 60)

-- Scales the three full-screen washes. At 0 they are off entirely.
--
-- An accessibility control rather than a preference: a full-screen alpha wash that fires on
-- infection start, on Last Man Standing and on Second Wind is a photosensitivity concern,
-- and there was previously no way to turn it down. The banners stay readable at 0 - only
-- the washes behind them are scaled, so nothing is lost but the flash.
Number("FlashIntensity", "Infection", "Screen flash intensity", 1, 0, 1, 2)

-- ============================================================================
-- STORE
-- ============================================================================

-- Snapshot of the shipped values, taken now, before anything can overwrite them. Copies,
-- not references - referencing the live Colors would make this track the very edits it
-- exists to undo.
local DEFAULTS = {}

for _, s in ipairs(SETTINGS) do
	local v = BearClientCFG[s.key]
	DEFAULTS[s.key] = (s.type == "color") and { v.r, v.g, v.b, v.a } or v
end

-- Everything a caller can set goes through here, so clamping cannot be bypassed by a
-- malformed saved file or a provider row wired up wrong.
function BearClientCFG.Set(key, value)
	local s = BY_KEY[key]
	if not s then return end

	if s.type == "color" then
		if not istable(value) then return end
		local c = BearClientCFG[key]

		-- In place. cl_init.lua holds references to these exact tables, so replacing one
		-- would leave the aura painting the old colour with nothing to indicate why.
		c.r = math.Clamp(tonumber(value[1] or value.r) or c.r, 0, 255)
		c.g = math.Clamp(tonumber(value[2] or value.g) or c.g, 0, 255)
		c.b = math.Clamp(tonumber(value[3] or value.b) or c.b, 0, 255)
		c.a = math.Clamp(tonumber(value[4] or value.a) or c.a, 0, 255)

	elseif s.type == "toggle" then
		-- JSON has no distinct boolean coming back through some encoders, so accept the
		-- numeric form a round-trip can leave behind rather than silently ignoring it.
		if value == true or value == 1 then
			BearClientCFG[key] = true
		elseif value == false or value == 0 then
			BearClientCFG[key] = false
		end

	else
		local n = tonumber(value)
		if n then BearClientCFG[key] = math.Clamp(n, s.min, s.max) end
	end
end

function BearClientCFG.Get(key)
	return BearClientCFG[key]
end

-- The declaration list, for the Appearance menu to build rows from.
function BearClientCFG.GetSettings()
	return SETTINGS
end

local function Apply(tbl)
	if not istable(tbl) then return end
	for key, value in pairs(tbl) do
		BearClientCFG.Set(key, value)
	end
end

function BearClientCFG.ResetToDefaults()
	Apply(DEFAULTS)
end

-- Only the entries that differ from the shipped defaults.
local function CustomOnly()
	local out = {}

	for _, s in ipairs(SETTINGS) do
		local d = DEFAULTS[s.key]
		local v = BearClientCFG[s.key]

		if s.type == "color" then
			if v.r ~= d[1] or v.g ~= d[2] or v.b ~= d[3] or v.a ~= d[4] then
				out[s.key] = { v.r, v.g, v.b, v.a }
			end
		elseif v ~= d then
			out[s.key] = v
		end
	end

	return out
end

local function Snapshot()
	local out = {}
	for _, s in ipairs(SETTINGS) do
		local d = DEFAULTS[s.key]
		out[s.key] = (s.type == "color") and { d[1], d[2], d[3], d[4] } or d
	end
	return out
end

function BearClientCFG.Save()
	if not file.IsDir(DATA_DIR, "DATA") then file.CreateDir(DATA_DIR) end

	file.Write(DATA_PATH, util.TableToJSON({
		defaults = Snapshot(),
		custom   = CustomOnly(),
	}, true))
end

function BearClientCFG.Load()
	BearClientCFG.ResetToDefaults()

	if not file.Exists(DATA_PATH, "DATA") then return end

	local raw = file.Read(DATA_PATH, "DATA")
	if not raw or raw == "" then return end

	local ok, tbl = pcall(util.JSONToTable, raw)
	if not (ok and istable(tbl)) then
		ErrorNoHalt("[BearHunt] Could not parse " .. DATA_PATH .. ", using defaults.\n")
		return
	end

	-- Only `custom` is applied. The `defaults` section is a record of what the player was
	-- customising away from; applying it would pin them to a stale copy of a value that has
	-- since changed in code.
	Apply(tbl.custom)
end

BearClientCFG.Load()
