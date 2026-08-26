--[[
	Bear vs. Victims v2 - Client Appearance Settings

	Per-player display preferences. Affects only the client that set them, never gameplay
	state, and never what anyone else sees.

	This is deliberately NOT sh_config.lua. That file is the server operator's: one value,
	authoritative for everyone, changed by editing the file. These are per-player and changed
	at runtime, from the Appearance menu the shop hosts (see cl_appearance.lua).

	READING THEM

		HASClientCFG.OutlineColour      -- a Color, reused; do not keep a reference
		HASClientCFG.OutlineThickness   -- number
		HASClientCFG.FlashIntensity     -- number, 0 to 1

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

HASClientCFG = HASClientCFG or {}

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
	HASClientCFG[key] = Color(r, g, b, a or 255)
	return Declare({ key = key, type = "color", section = section, label = label })
end

local function Number(key, section, label, default, min, max, decimals)
	HASClientCFG[key] = default
	return Declare({
		key = key, type = "slider", section = section, label = label,
		min = min, max = max, decimals = decimals or 2,
	})
end

local function Toggle(key, section, label, default)
	HASClientCFG[key] = default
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

-- The seeker outline is the only thing telling the two teams apart in this gamemode, so
-- these are not decoration. Red is the shipped default and the worst possible one for
-- red-green colour deficiency, as well as the first thing to sink into dark scenery. That
-- is the whole reason this exists.
Colour("SeekerColourA", "Aura", "Seeker outline", 255, 30, 30)
Colour("SeekerColourB", "Aura", "Seeker outline, second colour", 255, 160, 30)
Toggle("SeekerPulse",   "Aura", "Pulse the seeker outline", false)

-- Two ends because the point of a cycle is that no single background can hide it. A player
-- whose maps are mostly one hue needs to move the end that is losing.
Colour("RevealColourA", "Aura", "Hider reveal", 20, 110, 255)
Colour("RevealColourB", "Aura", "Hider reveal, second colour", 255, 25, 25)
Toggle("RevealPulse",   "Aura", "Pulse the hider reveal", true)

-- Shell thickness, ADDED to whatever the model is already scaled to, not multiplied.
-- Multiplying would tie the rim to the model's own size, so a player scaled to 1.25 would
-- get a 25% thicker outline than one at 1.0.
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
-- CAUGHT
-- ============================================================================

Colour("CatchFlash",      "Caught", "Catch flash",        220, 40, 40)
Colour("BannerBG",        "Caught", "Banner background",  10, 10, 18)
Colour("LastHiderTitle",  "Caught", "Last hider title",   255, 80, 80)
Colour("LastHiderGlow",   "Caught", "Last hider glow",    255, 200, 50)

-- Scales the full-screen washes. At 0 they are off entirely.
--
-- An accessibility control rather than a preference: a full-screen alpha wash that fires
-- when a seeker is picked and again when the last hider is called is a photosensitivity
-- concern, and there was previously no way to turn it down. The banners stay readable at
-- 0 - only the washes behind them are scaled, so nothing is lost but the flash.
Number("FlashIntensity", "Caught", "Screen flash intensity", 1, 0, 1, 2)

-- ============================================================================
-- STORE
-- ============================================================================

-- Snapshot of the shipped values, taken now, before anything can overwrite them. Copies,
-- not references - referencing the live Colors would make this track the very edits it
-- exists to undo.
local DEFAULTS = {}

for _, s in ipairs(SETTINGS) do
	local v = HASClientCFG[s.key]
	DEFAULTS[s.key] = (s.type == "color") and { v.r, v.g, v.b, v.a } or v
end

-- Everything a caller can set goes through here, so clamping cannot be bypassed by a
-- malformed saved file or a provider row wired up wrong.
function HASClientCFG.Set(key, value)
	local s = BY_KEY[key]
	if not s then return end

	if s.type == "color" then
		if not istable(value) then return end
		local c = HASClientCFG[key]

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
			HASClientCFG[key] = true
		elseif value == false or value == 0 then
			HASClientCFG[key] = false
		end

	else
		local n = tonumber(value)
		if n then HASClientCFG[key] = math.Clamp(n, s.min, s.max) end
	end
end

-- Push the chosen hider colour to the server.
--
-- The one setting the server needs to know about. Everything else in here only changes what
-- this client draws, but the last hider's trail is a server-side entity -- one colour for
-- everybody -- so it can only wear a colour somebody has told the server about. This is the
-- player saying what THEIR trail should look like, not what they want other people's to be.
function HASClientCFG.PushHiderColour()
	local c = HASClientCFG.RevealColourA
	if not c then return end
	net.Start("HAS_HiderColour")
		net.WriteUInt(c.r, 8)
		net.WriteUInt(c.g, 8)
		net.WriteUInt(c.b, 8)
	net.SendToServer()
end

function HASClientCFG.Get(key)
	return HASClientCFG[key]
end

-- The declaration list, for the Appearance menu to build rows from.
function HASClientCFG.GetSettings()
	return SETTINGS
end

local function Apply(tbl)
	if not istable(tbl) then return end
	for key, value in pairs(tbl) do
		HASClientCFG.Set(key, value)
	end
end

function HASClientCFG.ResetToDefaults()
	Apply(DEFAULTS)
end

-- Only the entries that differ from the shipped defaults.
local function CustomOnly()
	local out = {}

	for _, s in ipairs(SETTINGS) do
		local d = DEFAULTS[s.key]
		local v = HASClientCFG[s.key]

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

function HASClientCFG.Save()
	if not file.IsDir(DATA_DIR, "DATA") then file.CreateDir(DATA_DIR) end

	file.Write(DATA_PATH, util.TableToJSON({
		defaults = Snapshot(),
		custom   = CustomOnly(),
	}, true))

	-- The trail colour lives server-side, so a save has to tell it.
	HASClientCFG.PushHiderColour()
end

function HASClientCFG.Load()
	HASClientCFG.ResetToDefaults()

	if not file.Exists(DATA_PATH, "DATA") then return end

	local raw = file.Read(DATA_PATH, "DATA")
	if not raw or raw == "" then return end

	local ok, tbl = pcall(util.JSONToTable, raw)
	if not (ok and istable(tbl)) then
		ErrorNoHalt("[HAS] Could not parse " .. DATA_PATH .. ", using defaults.\n")
		return
	end

	-- Only `custom` is applied. The `defaults` section is a record of what the player was
	-- customising away from; applying it would pin them to a stale copy of a value that has
	-- since changed in code.
	Apply(tbl.custom)
end

HASClientCFG.Load()

-- Once on join, so a player who has never opened the appearance menu still has their colour
-- on the server rather than falling back to the shipped default.
hook.Add("InitPostEntity", "HAS_PushHiderColour", function()
	timer.Simple(3, HASClientCFG.PushHiderColour)
end)
