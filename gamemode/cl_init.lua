--[[
	Bear vs. Victims v2 - Client Core
	Includes, fonts, optimizations, death notices, team-change notifications,
	observer input, view helpers.
	------------------------------------------------------
]]

-- ============================================================================
-- CLIENT OPTIMIZATIONS
-- ============================================================================

timer.Simple(5, function()
	local rm = hook.Remove
	local nf = function() end

	rm("PlayerTick", "TickWidgets")
	if widgets then widgets.PlayerTick = nf; widgets.RenderMe = nf end
	rm("PostDrawEffects", "RenderWidgets")
	timer.Remove("CheckHookTimes")

	-- Remove expensive post-processing
	for _, v in ipairs({
		"RenderColorModify","RenderBloom","RenderToyTown","RenderTexturize",
		"RenderSunbeams","RenderSobel","RenderSharpen","RenderMaterialOverlay","RenderMotionBlur","RenderBokeh"
	}) do rm("RenderScreenspaceEffects", v) end
	rm("RenderScene", "RenderStereoscopy")
	rm("RenderScene", "RenderSuperDoF")
	rm("PostRender", "RenderFrameBlend")
	rm("PreRender", "PreRenderFrameBlend")
	rm("Think", "DOFThink")
end)

-- ============================================================================
-- INCLUDES
-- ============================================================================

include("shared.lua")
COREFW:Dbg("INIT", "cl_init.lua: shared.lua loaded")


include("cl_hud.lua")
COREFW:Dbg("INIT", "cl_init.lua: cl_hud.lua loaded")

include("cl_scoreboard.lua")
COREFW:Dbg("INIT", "cl_init.lua: cl_scoreboard.lua loaded")

include("cl_teamselect.lua")
COREFW:Dbg("INIT", "cl_init.lua: cl_teamselect.lua loaded")

-- Included by name rather than left to the libs/ sweep below. That sweep uses file.Find
-- against a path that resolves differently on a connected client than on the server, and a
-- panel that silently does not exist is not worth leaving to it.
include("libs/cl_movement.lua")
COREFW:Dbg("INIT", "cl_init.lua: cl_movement.lua loaded")

-- Load client lib files (cl_*.lua)
-- Folder derived, not written down — see the note in init.lua.
local FOLDER = string.Replace(GM.Folder or "hideandseek", "gamemodes/", "")

for _, libFile in ipairs(file.Find("gamemodes/" .. FOLDER .. "/gamemode/libs/cl_*.lua", "GAME")) do
	include("libs/" .. libFile)
end

-- ============================================================================
-- FONTS
-- ============================================================================

surface.CreateFont("BearHUD_Big",     {font="Roboto", size=48, weight=700, antialias=true, shadow=true})
surface.CreateFont("BearHUD_Medium",  {font="Roboto", size=28, weight=600, antialias=true, shadow=true})
surface.CreateFont("BearHUD_Small",   {font="Roboto", size=20, weight=500, antialias=true, shadow=true})
surface.CreateFont("BearHUD_Tiny",    {font="Roboto", size=16, weight=500, antialias=true, shadow=true})
surface.CreateFont("BearHUD_Timer",   {font="Roboto", size=36, weight=700, antialias=true, shadow=true})
surface.CreateFont("BearHUD_Result",  {font="Roboto", size=52, weight=800, antialias=true, shadow=true})
surface.CreateFont("BearHUD_Death",   {font="Roboto", size=16, weight=500, antialias=true})

surface.CreateFont("CSKillIcons",     {font="csd", size=ScreenScale(30), weight=500, antialias=true, additive=true})
surface.CreateFont("CSSelectIcons",   {font="csd", size=ScreenScale(60), weight=500, antialias=true, additive=true})

-- ============================================================================
-- LANGUAGE ADDITIONS (entity names for death notices)
-- ============================================================================

language.Add("env_laser", "Laser")
language.Add("env_explosion", "Explosion")
language.Add("func_door", "Door")
language.Add("func_door_rotating", "Door")
language.Add("trigger_hurt", "Hazard")
language.Add("func_rotating", "Hazard")
language.Add("worldspawn", "Gravity")
language.Add("prop_physics", "Prop")
language.Add("entityflame", "Fire")

-- ============================================================================
-- CLIENT CONVARS
-- ============================================================================

CreateClientConVar("cl_spec_mode", "5", true, true)
CreateClientConVar("bear_spectate", "0", true, true)

-- ============================================================================
-- GM HOOKS
-- ============================================================================

function GM:Initialize()
	COREFW:Dbg("INIT", "Client GM:Initialize()")
	self.BaseClass:Initialize()
	self:CreateTeams()
	COREFW:Dbg("INIT", "Client teams created")
end

function GM:InitPostEntity()
	COREFW:Dbg("INIT", "Client InitPostEntity, TeamBased=" .. tostring(self.TeamBased))
	-- Team select popup suppressed: players are auto-assigned to victims server-side
end

-- ============================================================================
-- HUD CONTROL
-- ============================================================================

local hideElements = {
	CHudHealth = true, CHudBattery = true,
	CHudAmmo = true, CHudSecondaryAmmo = true,
}

function GM:HUDShouldDraw(name)
	if self.ScoreboardVisible then return false end
	if hideElements[name] then return false end
	if name == "CHudDamageIndicator" and not LocalPlayer():Alive() then return false end
	return true
end

function GM:OnSpawnMenuOpen() end -- disabled

-- ============================================================================
-- INPUT HANDLING
-- ============================================================================

function GM:PlayerBindPress(pl, bind, down)
	if pl:IsObserver() and down then
		if bind == "+jump"    then RunConsoleCommand("spec_mode") end
		if bind == "+attack"  then RunConsoleCommand("spec_next") end
		if bind == "+attack2" then RunConsoleCommand("spec_prev") end
	end
	-- Return nothing (nil) so ULib does NOT treat this as a handled/blocked bind.
	-- Returning false in ULib's hook system signals "handled" and blocks the bind for everyone.
end

-- ============================================================================
-- VIEW & TEAM COLORS
-- ============================================================================

function GM:GetTeamColor(ent)
	local tid = TEAM_UNASSIGNED
	if ent.Team and IsValid(ent) then tid = ent:Team() end
	return team.GetColor(tid)
end

function GM:ShouldDrawLocalPlayer(ply)
	return ply:CallClassFunction("ShouldDrawLocalPlayer")
end

-- ============================================================================
-- TEAM-CHANGE NOTIFICATION
-- ============================================================================

net.Receive("HAS_TeamChange", function()
	local ply = net.ReadEntity()
	local old = net.ReadUInt(16)
	local new = net.ReadUInt(16)
	if not IsValid(ply) then return end

	local oldClr = team.GetColor(old)
	local newClr = team.GetColor(new)

	if new == TEAM_SPECTATOR then
		chat.AddText(oldClr, ply:Nick(), color_white, HASLang.plyIsNowSpec)
	else
		chat.AddText(oldClr, ply:Nick(), color_white, HASLang.plyIsNowTeam, newClr, team.GetName(new))
	end

	if ply == LocalPlayer() and (new == TEAM_SPECTATOR or new == TEAM_HIDE) then
		RunConsoleCommand("bear_spectate", "0")
	end

	chat.PlaySound("buttons/button15.wav")
end)

-- ============================================================================
-- DEATH NOTICES
-- ============================================================================

local g_DeathNotify

hook.Add("InitPostEntity", "CreateDeathNotify", function()
	g_DeathNotify = vgui.Create("DNotify")
	g_DeathNotify:SetPos(0, 25)
	g_DeathNotify:SetSize(ScrW() - 25, ScrH())
	g_DeathNotify:SetAlignment(9)
	g_DeathNotify:SetLife(4)
	g_DeathNotify:ParentToHUD()
end)

net.Receive("PlayerKilledByPlayer", function()
	local victim   = net.ReadEntity()
	local inflictor = net.ReadString()
	local attacker  = net.ReadEntity()
	if not IsValid(attacker) or not IsValid(victim) then return end
	GAMEMODE:AddDeathNotice(victim, inflictor, attacker)
end)

net.Receive("PlayerKilledSelf", function()
	local victim = net.ReadEntity()
	if not IsValid(victim) then return end
	GAMEMODE:AddPlayerAction(victim, GAMEMODE.SuicideString)
end)

net.Receive("PlayerKilled", function()
	local victim   = net.ReadEntity()
	local inflictor = net.ReadString()
	local attacker  = "#" .. net.ReadString()
	if not IsValid(victim) then return end
	GAMEMODE:AddDeathNotice(victim, inflictor, attacker)
end)

function GM:AddDeathNotice(victim, inflictor, attacker)
	if not IsValid(g_DeathNotify) then return end

	local pnl = vgui.Create("DPanel", g_DeathNotify)
	pnl:SetSize(400, 20)

	local function Name(e)
		if type(e) == "string" then return e end
		if IsValid(e) and e:IsPlayer() then return e:Nick() end
		return "Unknown"
	end

	-- Caught by another player: "was found by", rather than the generic weapon kill line.
	if HAS.SeekerLoose() and IsValid(attacker) and attacker:IsPlayer()
		and IsValid(victim) and victim:IsPlayer()
		and (attacker:Team() == TEAM_SEEK)
		and (inflictor == "" or inflictor == "worldspawn") then

		pnl.Paint = function(_, w, h)
			local vc = team.GetColor(TEAM_HIDE)
			local ic = Color(180, 40, 40, 255)
			draw.SimpleText(Name(victim), "BearHUD_Death", 5, h/2, vc, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
			draw.SimpleText("was found by", "BearHUD_Death", 160, h/2, ic, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
			draw.SimpleText(Name(attacker), "BearHUD_Death", w-5, h/2, Color(231, 76, 60, 255), TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
		end
		g_DeathNotify:AddItem(pnl)
		return
	end

	pnl.Paint = function(_, w, h)
		local ac = IsValid(attacker) and attacker:IsPlayer() and team.GetColor(attacker:Team()) or color_white
		local vc = IsValid(victim)   and victim:IsPlayer()   and team.GetColor(victim:Team())   or color_white

		draw.SimpleText(Name(attacker),        "BearHUD_Death", 5,   h/2, ac, TEXT_ALIGN_LEFT,   TEXT_ALIGN_CENTER)
		draw.SimpleText("["..inflictor.."]",   "BearHUD_Death", 150, h/2, GAMEMODE.DeathNoticeDefaultColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		draw.SimpleText(Name(victim),          "BearHUD_Death", w-5, h/2, vc, TEXT_ALIGN_RIGHT,  TEXT_ALIGN_CENTER)
	end

	g_DeathNotify:AddItem(pnl)
end

function GM:AddPlayerAction(...)
	if not IsValid(g_DeathNotify) then return end
	local args = {...}
	local pnl = vgui.Create("DPanel", g_DeathNotify)
	pnl:SetSize(400, 20)
	pnl.Paint = function(_, w, h)
		local txt = ""
		for _, v in ipairs(args) do
			txt = txt .. (IsValid(v) and v:IsPlayer() and v:Nick() or tostring(v)) .. " "
		end
		draw.SimpleText(txt, "BearHUD_Death", w/2, h/2, GAMEMODE.DeathNoticeTextColor, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
	g_DeathNotify:AddItem(pnl)
end

-- Victim-reveal colour, oscillating between two hues rather than pulsing alpha.
--
-- A single colour can always lose against some background; two colours far apart in the
-- spectrum can't both lose at once, so the outline stays readable wherever the victim is
-- standing. Alpha stays pinned at full — dimming was costing visibility for no gain.
--
-- Both ends are kept deeply saturated. Under additive blending the easy way to get
-- brightness is lifting the other channels toward white, but that washes the hue out —
-- so brightness comes from stacked passes instead, and the colour stays deep.
-- Reused group tables, filled fresh every frame and trimmed to the new counts rather than
-- reallocated. Same pattern as HAS._HiderScratch in init.lua.
-- Two per group: the members the viewer can see, and the ones behind geometry. They get
-- different treatments and neither backend can render the other's half, so they are kept
-- apart from collection onward.
--
-- Eight separate tables rather than a shared scratch. The outline pass reads a group's
-- visible list and stores per-player entries into outlineColour, which PrePlayerDraw consumes
-- later in the frame, so a group's contents must stay intact past the call that received
-- them. Two groups sharing one table would overwrite each other.
HaloVis_Timed = HaloVis_Timed or {}
HaloOcc_Timed = HaloOcc_Timed or {}
HaloVis_Seekers = HaloVis_Seekers or {}
HaloOcc_Seekers = HaloOcc_Seekers or {}

-- Scratch colours, one per group that can be live at the same moment.
--
-- NOT a shared table, and the reason is not the one the old comment gave. The colour handed
-- to a group is held by reference past the call: the outline pass stores it into
-- outlineColour keyed by player, and PrePlayerDraw reads it back later in the frame. Two
-- groups sharing one scratch would let the second silently repaint the first.
--
-- Two of them because both groups can be populated in the same frame — a seeker in the
-- closing seconds sees the other seekers outlined and the hiders revealed at once, at
-- different oscillation speeds.
local auraColTimed = Color(255, 255, 255, 255)
local auraColSeekers = Color(255, 255, 255, 255)

-- One aura colour function for both teams.
--
-- Bears and victims are the same mechanism: a pair of colours that either sits on the first
-- or cycles between the two. They used to be a static colour for bears and a forced
-- oscillation for victims, which meant a bear that would not stand out could not be made to
-- move, and a reveal that was painful to look at could not be made to stop.
--
-- Both ends and the pulse are player-set (cl_config.lua). Read live rather than cached: the
-- appearance editor mutates those Colors in place, so a change lands on the next frame.
local function AuraColour(dst, now, speed, a, b, pulse)
	if not pulse then
		dst.r, dst.g, dst.b = a.r, a.g, a.b
		return dst
	end

	local t = math.abs(math.sin(now * (speed or 3)))

	-- Smoothstep, applied twice. A straight sine spends most of its time mid-travel, and the
	-- midpoint between two saturated colours is a muddy desaturated blend that reads
	-- noticeably dimmer than either end. Easing hard toward 0 and 1 keeps it sitting on the
	-- two colours and snapping between them, so perceived brightness stays level.
	t = t * t * (3 - 2 * t)
	t = t * t * (3 - 2 * t)

	dst.r = Lerp(t, a.r, b.r)
	dst.g = Lerp(t, a.g, b.g)
	dst.b = Lerp(t, a.b, b.b)
	return dst
end

-- PUBLIC. The appearance preview calls this so its model pulses exactly as a live bear
-- does — a preview that showed the colour but not the pulse would be lying about the
-- setting directly above it.
function HAS.SeekerAuraColour(dst, now)
	return AuraColour(dst, now, 3,
		HASClientCFG.SeekerColourA, HASClientCFG.SeekerColourB, HASClientCFG.SeekerPulse)
end

local SeekerAuraColour = HAS.SeekerAuraColour

-- PUBLIC for the same reason as SeekerAuraColour: the appearance preview shows a victim too,
-- and it has to pulse exactly as the real reveal does.
function HAS.RevealColour(dst, now, speed)
	return AuraColour(dst, now, speed,
		HASClientCFG.RevealColourA, HASClientCFG.RevealColourB, HASClientCFG.RevealPulse)
end

local RevealColour = HAS.RevealColour

-- ============================================================================
-- AURA RENDERING
--
-- Two passes over one collection: an inverted-hull outline for players in line of sight, and
-- a flat silhouette drawn through geometry for occluded ones that a group grants wallhack on.
--
-- There is no mode switch. This replaced halo.Add outright, and the reasoning is kept because
-- it is the argument against going back:
--
-- halo.Add blurs in SCREEN space. A distant player covers fewer pixels, so the same blur
-- spreads that light thinner and the aura fades with distance — and no argument to halo.Add
-- escapes that, because the blur is the effect. Trying to compensate by scaling blur per
-- distance band made it worse: a bigger blur spreads the same light over more pixels, so far
-- players got dimmer still.
--
-- A filled silhouette has no such falloff. Per-pixel brightness is identical at 200 units
-- and 2000; the shape just gets smaller. It is also far cheaper — one model draw per
-- revealed player, against six full-screen blur passes per group, which is what made the
-- halo path drop frames on integrated GPUs.
-- ============================================================================

-- UnlitGeneric so the silhouette is a flat fill rather than a shaded model — lighting
-- would reintroduce exactly the distance/environment variation this is meant to remove.
-- $model is required for it to apply to studio models at all.
-- No $nocull. It disables backface culling at the MATERIAL level, which overrides
-- render.CullMode entirely — so the inverted hull would draw its near faces too, and the
-- shell covers the model instead of ringing it. That is what painted the whole body flat.
--
-- Renamed from BearAuraSolid deliberately: CreateMaterial hands back the existing material
-- if the name is already taken, so editing the table alone would keep serving the old
-- $nocull version until a full restart.
local matAura = CreateMaterial("BearAuraFlat", "UnlitGeneric", {
	["$basetexture"] = "models/debug/debugwhite",
	["$model"]       = 1,
})

-- Inverted hull outline.
--
-- The model is drawn once at a slightly larger scale in flat colour with front faces
-- culled, so only its inward-facing surfaces survive. The real model then draws on top and
-- covers the middle, leaving the enlarged copy showing as a rim around the silhouette.
--
-- One extra model draw per lit player, against the halo's six full-screen blur passes per
-- group. Cost scales with how many players are lit rather than with screen resolution, so
-- unlike the halo it gets *cheaper* at lower resolutions rather than worse — which is the
-- whole reason for the swap, since the halo pinned integrated GPUs outright.
--
-- Colour is exact. The rim is a separate opaque draw behind the model, so it never blends
-- with the player's own colour — the problem with washing a user-customisable playermodel
-- in a translucent tint.
--
-- The rim is world-space geometry, so it shrinks with distance like everything else. See
-- HASClientCFG.OutlineMaxRange for what that means at long range.
-- Set while this file is drawing a player model itself.
--
-- Entity:DrawModel() on a player fires PrePlayerDraw, so any hook there that draws the
-- model again recurses — and the outline draws it eight times, so it recurses eight-fold
-- per level and exhausts memory almost immediately. Both draw paths raise this and the
-- PrePlayerDraw hook bails on it.
local drawingAura = false

-- Shell thickness, ADDED to whatever the model is already scaled to — not multiplied.
--
-- Multiplying ties the rim to the model's own size, so a player scaled to 1.25 gets a 25%
-- thicker outline than one at 1.0 and a 200% powerup gets double. Adding a constant
-- keeps the rim the same thickness on everything, whatever it has been scaled to.
-- Player-set, clamped in cl_config.lua. See there for why the ceiling on it is a gameplay
-- concern rather than a cosmetic one.
--
-- HASClientCFG.OutlineMaxRange is the other half: beyond it a player gets no outline at
-- all, 0 for no limit.
--
-- The rim is world-space geometry at a fixed fraction of model size, so it shrinks on
-- screen with distance. At the 0.02 default the shell stands maybe half a unit proud of the
-- mesh, which at 1080p falls under a pixel somewhere around 800 units — past that it is not
-- a rim, it is an occasional stray pixel on the silhouette edge, and drawing it costs a
-- full extra skinned model submission to produce nothing.
--
-- The default sits well past where it stops reading rather than right at it, so the cut is
-- never what someone notices; the point is to stop paying for outlines nobody can see, not
-- to claw back every last one. The vanishing point moves out as thickness rises, which is
-- why both are exposed together.
--
-- Visible players only. The through-wall fills are a deliberate gameplay reveal and stay
-- unlimited — a readable silhouette at range is the entire point of those, and range-gating
-- them would be a balance change rather than a rendering one, so it is not a player
-- setting.

-- The bone the shell is scaled about. Pelvis because it sits at a humanoid's centre of
-- mass and, unlike OBBCenter, it follows the pose — a crouching or mid-leap player keeps a
-- sensible rim instead of one anchored to a static box.
--
-- A model with non-standard bones just needs this bone renamed in the model rather than a
-- special case in here. Falls back to OBBCenter if the bone is missing, so an odd model
-- degrades to the old behaviour instead of losing its outline.
local OUTLINE_BONE = "ValveBiped.Bip01_Pelvis"

-- Bone index is a property of the model, not the player, so it is resolved once per model
-- rather than per player per frame. `false` marks a model that has no such bone, which has
-- to be distinguished from "not looked up yet".
local outlineBoneCache = {}

local function OutlineCentreLocal(e)
	local mdl = e:GetModel()
	local idx = outlineBoneCache[mdl]

	if idx == nil then
		idx = e:LookupBone(OUTLINE_BONE) or false
		outlineBoneCache[mdl] = idx
	end

	if idx then
		local bonePos = e:GetBonePosition(idx)
		-- nil on the spawn frame, before the bone matrix is set up.
		if bonePos then return e:WorldToLocal(bonePos) end
	end

	return e:OBBCenter()
end


-- Inverted hull. The model is drawn once, scaled up, in flat colour with front faces culled,
-- so only the inside of the far surface renders; the real model then draws inside it and the
-- shell shows as a rim.
--
-- PUBLIC. Called from PrePlayerDraw for live players and from the appearance preview's
-- DModelPanel, which are the same moment in the frame: both fire immediately before the
-- model itself draws, so the shell is guaranteed to land underneath. The preview calls this
-- exact function rather than a copy — a second implementation would drift from the world and
-- the drift would be invisible, since the preview exists precisely to be trusted.
--
-- Works on any entity with bones, not just players. A ClientsideModel in a DModelPanel
-- supports every call below.
function HAS.DrawOutlineAura(e, col)
	local orig = e:GetModelScale()

	render.MaterialOverride(matAura)
	render.SetColorModulation(col.r / 255, col.g / 255, col.b / 255)
	render.CullMode(MATERIAL_CULLMODE_CW)

	drawingAura = true

	-- SetModelScale, not cam.PushModelMatrix. A player is a skinned model: its bones are
	-- absolute world-space transforms, so a pushed model matrix is ignored and the shell
	-- draws at normal size — which is why this rendered as red inside the body instead of
	-- a rim around it.
	--
	-- Restored immediately, so any other use of model scale is untouched: the
	-- engine's real draw a moment later sees the original value.
	-- Scaled about the pelvis, not the entity origin.
	--
	-- SetModelScale scales about the origin, which on a player sits at the feet, so every
	-- vertex moves outward in proportion to its height above that — the head is furthest
	-- away and gets nearly all the rim while the feet get almost none.
	--
	-- Scaling by (orig + T) moves that centre point outward by centre * T, so shifting the
	-- render origin back by exactly that holds the centre in place and splits the rim
	-- evenly around it. LocalToWorld minus GetPos rotates the local offset into world
	-- space, which matters the moment the model is not facing north.
	--
	-- Read once and reused for both, so a mid-draw ConVar change cannot scale the model by
	-- one thickness and offset it by another, which would leave the shell visibly off-centre
	-- for that frame.
	local thickness = HASClientCFG.OutlineThickness
	local shift = e:LocalToWorld(OutlineCentreLocal(e) * -thickness) - e:GetPos()

	e:SetModelScale(orig + thickness, 0)
	e:SetRenderOrigin(e:GetPos() + shift)
	e:SetupBones()
	e:DrawModel()

	e:SetRenderOrigin()
	e:SetModelScale(orig, 0)
	e:SetupBones()

	drawingAura = false

	render.CullMode(MATERIAL_CULLMODE_CCW)
	render.SetColorModulation(1, 1, 1)
	render.MaterialOverride()
end

-- Solid silhouette, drawn through geometry. This is the through-wall indicator only —
-- a filled shape has no distance falloff, unlike a screen-space blur, so a bear at 2000
-- units reads as clearly as one at 200.
--
-- PUBLIC, single entity. Exists so the appearance preview can show a fill without repeating
-- the render state around it — the same reason DrawOutlineAura is public.
--
-- ignoreZ is a parameter rather than always true: through-walls is the point in world, but
-- inside a DModelPanel there is no world geometry to see through and the preview only needs
-- the flat colour.
function HAS.DrawSolidAura(e, col, ignoreZ)
	if not IsValid(e) then return end

	render.MaterialOverride(matAura)
	render.SetColorModulation(col.r / 255, col.g / 255, col.b / 255)
	if ignoreZ then cam.IgnoreZ(true) end

	drawingAura = true
	e:DrawModel()
	drawingAura = false

	if ignoreZ then cam.IgnoreZ(false) end
	render.SetColorModulation(1, 1, 1)
	render.MaterialOverride()
end

-- The list form the aura pass actually uses.
--
-- Deliberately not a loop over HAS.DrawSolidAura: that would set and clear the material
-- override, colour modulation and cam.IgnoreZ once per player instead of once per group.
-- With a full lobby revealed that is the difference between three render state changes and
-- sixty, for identical output.
local function DrawSolidAuraList(ents, n, col)
	render.MaterialOverride(matAura)
	render.SetColorModulation(col.r / 255, col.g / 255, col.b / 255)
	cam.IgnoreZ(true)

	drawingAura = true
	for i = 1, n do
		local e = ents[i]
		if IsValid(e) then e:DrawModel() end
	end
	drawingAura = false

	cam.IgnoreZ(false)
	render.SetColorModulation(1, 1, 1)
	render.MaterialOverride()
end

-- Occlusion test, world geometry only.
--
-- MASK_OPAQUE deliberately ignores other players and props: someone standing between you
-- and a bear should not promote that bear to the through-wall treatment, or a crowd would
-- make everyone flicker between styles.
--
-- Trace table and result table are both reused — this runs once per revealed player per
-- frame, and util.TraceLine allocates a fresh result table when not given one.
-- The real camera position, captured during rendering for the collection pass to use.
--
-- EyePos() is only meaningful inside a render pass, and the collection runs in Think.
-- me:EyePos() is not a substitute: GM:CalcView (shared.lua) delegates to the player class
-- and to the active weapon, either of which can move the camera well away from the
-- player's head. A third-person view sees round corners the player's eyes cannot, so the
-- two disagree exactly at the edges of cover — which is where an occlusion test matters.
--
-- One frame stale, which at 60fps is 16ms of lag on a visibility test. Not noticeable, and
-- the alternative is making the collection depend on the engine's internal render order.
local auraViewPos = nil

hook.Add("PreDrawOpaqueRenderables", "BearAuraViewPos", function(bDrawingDepth, bDrawingSkybox)
	if bDrawingDepth or bDrawingSkybox then return end
	auraViewPos = EyePos()
end)

local occTrace = { mask = MASK_OPAQUE, output = {} }

local function Blocked(from, target)
	occTrace.start  = from
	occTrace.endpos = target:EyePos()
	occTrace.filter = target
	util.TraceLine(occTrace)
	return occTrace.output.Hit
end

-- Occluded only if BOTH the camera and the player's own eyes are blocked.
--
-- Deliberately conservative, because the two failure directions are not symmetric. Calling
-- a visible player occluded puts them in the solid list, and a viewer without wallhack
-- never draws that list — so they vanish. Calling an occluded player visible puts them in
-- the halo list, where a depth-respecting halo simply renders nothing. One costs a few
-- wasted blur passes; the other loses the player entirely.
--
-- Neither position is trustworthy alone. The ULX third-person camera
-- (addons/ulx/.../thirdperson.lua) does no collision check and says so — it can sit inside
-- geometry, which would make every trace from it hit and classify everyone as occluded.
-- The player's eyes are always in valid space but cannot see round the corners third
-- person can.
--
-- The second trace only runs when the first says blocked, so the ordinary first-person
-- case stays at one trace per player and the extra is paid only on the set we are about to
-- draw fills for anyway.
--
-- MASK_OPAQUE ignores players and props on purpose: someone standing in front of a bear
-- should not promote it to the through-wall treatment, or a crowd would make everyone
-- flicker between styles.
local function IsOccluded(viewPos, eyePos, target)
	if not Blocked(viewPos, target) then return false end
	if viewPos ~= eyePos and not Blocked(eyePos, target) then return false end
	return true
end

-- Fills the four scratch groups from a single pass over the player list.
-- Returns nil when there is nothing to draw, otherwise the counts plus the three values
-- the draw step needs. Both backends call this, so the gating and grouping rules live in
-- exactly one place regardless of which one is rendering.
local function CollectAuraGroups()
	local me = LocalPlayer()
	if not IsValid(me) or not me:Alive() then return end

	local myTeam = me:Team()
	local now = CurTime()
	local seekerOut = HAS.SeekerLoose()
	local isSeeker = (myTeam == TEAM_SEEK)

	-- The outline is not decoration in this gamemode. Both teams wear the same models, so
	-- it is the only thing that tells them apart, and every rule below follows from that.
	--
	-- SEEKERS ARE OUTLINED. A seeker is not hiding, they are announced -- marking them
	-- costs nothing and is exactly what the game needs, since "is that person hunting me"
	-- is otherwise unanswerable when everyone looks alike.
	--
	-- HIDERS ARE NEVER OUTLINED, to anyone, ever. That is the one change that would break
	-- the game outright, so it is not a gate that can be flipped: there is no hider group
	-- in this collector at all.
	--
	-- Not during the blind, either. The seeker is standing at a spawn unable to see, and an
	-- outline on them during the hiding window is a free permanent read on where the hunt
	-- starts -- handed to the people whose whole job right now is to get away from it.
	local showSeekers = GetGlobalBool("InRound", false) and not HAS.SeekerBlind()

	-- Line of sight only. The occluded half of the seeker group is collected but not drawn,
	-- so the outline marks a seeker you can already see and shows nothing at all through a
	-- wall. Through-wall would make it a tracker rather than a label, and a hider with a
	-- permanent fix on every seeker is not hiding from anything.
	--
	-- Kept as a named value rather than inlined as `false` because it is what the draw step
	-- reads, and because the endgame reveal below is the one thing allowed to raise it.
	local seekerWallhack = false

	-- Read once. This was fetched separately in the timed-wallhack check, the debug block
	-- and the timed draw below — three lookups of the same global per frame.
	local roundEnd = GetGlobalFloat("RoundEndTime", -1)
	local timeLeft = roundEnd > 0 and (roundEnd - now) or nil

	-- Endgame reveal: seekers see hiders through walls in the closing seconds.
	--
	-- OFF by default, and that is a decision rather than an oversight. It exists to stop a
	-- round stalling with somebody wedged in a vent, which is a real problem -- but a
	-- wallhack is a heavy answer to it, and the round timer already ends a stalled round on
	-- its own. Everything below still works; it is one config flag away if stalling turns
	-- out to matter in play.
	local showTimedWH = false
	if HASCFG.EndgameReveal and seekerOut and isSeeker and timeLeft then
		if timeLeft <= 30 then
			showTimedWH = true
		elseif timeLeft <= 60 then
			local cycle = math.floor(now) % 10
			showTimedWH = (cycle < 2)
		end
	end

	-- Early exit: nothing to draw?
	-- Halo state tracing. This hook runs every frame, so only log when something
	-- actually flips — otherwise it's 60 lines a second and useless. Gives a timeline of
	-- which reveal was active when, which is the only way to tell "not working" apart
	-- from "not currently eligible" (the timed wallhack is gated to the last 60s).
	--
	-- The change test is on the raw values, not on a formatted string. Formatting first and
	-- comparing after meant a string.format plus seven tostring calls every frame just to
	-- decide the line was identical to the last one and throw it away.
	if HASCFG and HASCFG.Debug then
		local secsLeft = timeLeft and math.floor(timeLeft) or -1

		if seekerOut ~= HASHaloDbg_SeekerOut
			or isSeeker ~= HASHaloDbg_Seeker
			or showSeekers ~= HASHaloDbg_Show
			or showTimedWH ~= HASHaloDbg_Timed
			or secsLeft ~= HASHaloDbg_Secs
		then
			HASHaloDbg_SeekerOut = seekerOut
			HASHaloDbg_Seeker    = isSeeker
			HASHaloDbg_Show      = showSeekers
			HASHaloDbg_Timed     = showTimedWH
			HASHaloDbg_Secs      = secsLeft

			COREFW:Dbg("HALO", string.format(
				"seekerOut=%s meSeeker=%s outline=%s endgameWH=%s timeLeft=%d",
				tostring(seekerOut and true or false), tostring(isSeeker),
				tostring(showSeekers), tostring(showTimedWH), secsLeft))
		end
	end

	if not showTimedWH and not showSeekers then return end

	-- Single pass over all players, partitioned by line of sight as it goes.
	--
	-- Each group is split into a visible half and an occluded half, because the two
	-- backends can only render one each: the halo is depth-respecting, so an occluded
	-- member produces no visible pixels while still costing six full-screen blur passes,
	-- and the solid pass is the through-wall indicator so a visible member would paint a
	-- silhouette over someone standing in plain sight.
	--
	-- Splitting here rather than at draw time means one occlusion trace per player per
	-- frame, shared by both stages, and a group with nothing visible skips its draw
	-- entirely rather than setting up render state for an empty result.
	--
	-- Eight reused tables rather than four. They cannot be shared across groups: the outline
	-- pass keeps what it is handed until PrePlayerDraw reads it back later in the frame, so
	-- a second group writing into the same table would overwrite the first.
	local timedVis, timedOcc = HaloVis_Timed, HaloOcc_Timed
	local seekVis,  seekOcc  = HaloVis_Seekers, HaloOcc_Seekers

	-- Squared once per frame rather than per player, and read once so the cut cannot change
	-- partway through a single pass over the player list.
	local maxRange = HASClientCFG.OutlineMaxRange
	local maxRangeSqr = maxRange * maxRange

	local nTimedV, nTimedO = 0, 0
	local nSeekV, nSeekO   = 0, 0

	-- Both reference points for the occlusion test. auraViewPos is the real render camera,
	-- captured during the previous frame's render pass; it is nil until the first one, so
	-- fall back to the player's eyes. See IsOccluded for why both are needed.
	local eyePos  = me:EyePos()
	local viewPos = auraViewPos or eyePos

	local plys = player.GetAll()
	for i = 1, #plys do
		local p = plys[i]
		if p == me or not p:Alive() then continue end

		local pTeam = p:Team()
		local pIsSeeker = (pTeam == TEAM_SEEK)

		-- Which groups is this player in at all? Worked out before the trace so a player
		-- in no group never costs one.
		local inTimed = showTimedWH and pTeam == TEAM_HIDE
		local inSeekers = showSeekers and pIsSeeker

		if not (inTimed or inSeekers) then continue end

		-- Occlusion is tested ONLY when the answer can change something.
		--
		-- The split exists to choose between the two presentations: outline for players in
		-- line of sight, solid fill for occluded ones a group grants wallhack on. A group
		-- with wallhack off never draws its occluded half at all, so for those players the
		-- trace has exactly one possible effect -- moving someone out of the one list that
		-- renders and marking them with nothing.
		--
		-- That is not hypothetical, it is what was happening. Blocked() fires a single ray
		-- at the target's EyePos, so a seeker whose head is behind a doorframe while their
		-- body is in plain view reads as occluded, and with wallhack off they lost their
		-- outline entirely -- while the seeker standing beside them, whose head happened to
		-- be clear, kept theirs. Two seekers side by side, one marked, one not.
		--
		-- Skipping the trace is not a workaround. The outline is real world-space geometry
		-- drawn into the depth buffer, so a seeker genuinely behind a wall has their outline
		-- behind that wall too and it is not visible. The GPU was always doing this job
		-- correctly; the trace was a second, worse opinion on the same question, and it only
		-- ever existed to feed the fill.
		local needTrace = inTimed or (inSeekers and seekerWallhack)
		local visible = not needTrace or not IsOccluded(viewPos, eyePos, p)

		-- Past the player's outline range the rim no longer resolves, so drop them rather
		-- than demote them. Moving a plainly visible player into the occluded half would
		-- paint a solid silhouette over someone standing in the open — louder than the
		-- outline it replaced, and a wallhack handed out for being far away.
		--
		-- Occluded players are untouched, so no through-wall reveal loses range.
		--
		-- Measured from viewPos, not the player's eyes — apparent size is a property of
		-- the camera, and in third person those are not the same place.
		if visible and maxRangeSqr > 0
			and viewPos:DistToSqr(p:GetPos()) > maxRangeSqr then
			continue
		end

		if inTimed then
			if visible then nTimedV = nTimedV + 1 timedVis[nTimedV] = p
			else            nTimedO = nTimedO + 1 timedOcc[nTimedO] = p end
		end

		if inSeekers then
			if visible then nSeekV = nSeekV + 1 seekVis[nSeekV] = p
			else            nSeekO = nSeekO + 1 seekOcc[nSeekO] = p end
		end
	end

	-- Trim whatever the previous frame left past the new counts. Without this a group that
	-- shrinks keeps drawing on stale entries, since the tables are reused.
	for i = nTimedV + 1, #timedVis do timedVis[i] = nil end
	for i = nTimedO + 1, #timedOcc do timedOcc[i] = nil end
	for i = nSeekV  + 1, #seekVis  do seekVis[i]  = nil end
	for i = nSeekO  + 1, #seekOcc  do seekOcc[i]  = nil end

	-- Group sizes, logged only when they change. If a reveal "isn't working", this
	-- separates the two possible causes: the group never populated (server never sent
	-- the reveal, or the gate blocked it), versus it populated and nothing rendered (a
	-- draw problem). Totals rather than the visible/occluded split, since the split moves
	-- constantly as people walk around and would log every frame.
	local nTimed = nTimedV + nTimedO
	local nSeekers = nSeekV  + nSeekO

	if HASCFG and HASCFG.Debug then
		if nTimed ~= HASHaloDbg_NTimed or nSeekers ~= HASHaloDbg_NSeekers then
			HASHaloDbg_NTimed, HASHaloDbg_NSeekers = nTimed, nSeekers
			COREFW:Dbg("HALO", string.format("groups: seekers=%d endgameHiders=%d",
				nSeekers, nTimed))
		end
	end

	if nTimed + nSeekers == 0 then return end

	return nTimedV, nTimedO, nSeekV, nSeekO, seekerWallhack, now, timeLeft
end

-- Walks the groups and hands each one to `draw` with its colour.
--
-- `wallhack` says whether that group grants seeing-through-geometry, which decides whether
-- its occluded half renders at all. It does NOT decide style: that is already settled by
-- the split, with visible members getting the outline and occluded ones the silhouette. A
-- group with wallhack off is an outline-only group.
local function ForEachAuraGroup(a, draw)
	if a.nTimedV + a.nTimedO > 0 then
		-- Endgame reveal, off unless HASCFG.EndgameReveal says otherwise. Cycles faster in
		-- the final 15s to signal the closing window.
		local speed = (a.timeLeft or 60) <= 15 and 6 or 3
		local col = RevealColour(auraColTimed, a.now, speed)
		draw(HaloVis_Timed, a.nTimedV, HaloOcc_Timed, a.nTimedO, col, true)
	end

	if a.nSeekV + a.nSeekO > 0 then
		-- Every seeker, to everyone, for as long as the round is live and the blind is off.
		-- The only marker in the gamemode, and the only thing separating the two teams.
		--
		-- seekerWallhack is always false here, which makes this outline-only: the rim shows
		-- on a seeker you can already see and nothing at all on one you cannot.
		draw(HaloVis_Seekers, a.nSeekV, HaloOcc_Seekers, a.nSeekO,
			SeekerAuraColour(auraColSeekers, a.now), a.seekerWallhack)
	end
end

-- Collected once per frame in Think rather than in either render hook.
--
-- Both stages need the same partition, and they run at different points in the frame
-- (PostDrawTranslucentRenderables before PreDrawHalos). Collecting in one and reading in
-- the other would make this depend on GMod's internal render order; collecting in both
-- would repeat the player scan and every occlusion trace.
local auraActive = false
local aura = {}

hook.Add("Think", "BearAuraCollect", function()
	-- Cleared once per frame so a stuck flag heals itself.
	--
	-- drawingAura only ever needs to be true across a single DrawModel call. But it is raised
	-- before that call and lowered after, and an error in between — a model with no bones, a
	-- bad colour — leaves it raised. GMod catches the error per hook and carries on, so
	-- nothing crashes and nothing is reported after the first frame; the flag just stays true
	-- and every outline for the rest of the session is silently skipped. One transient fault
	-- turning into permanent invisible failure is the worst shape a bug can have.
	drawingAura = false

	local tV, tO, bV, bO, bearWH, now, timeLeft = CollectAuraGroups()

	auraActive = tV ~= nil
	if not auraActive then return end

	aura.nTimedV, aura.nTimedO = tV, tO
	aura.nSeekV, aura.nSeekO   = bV, bO
	aura.seekerWallhack, aura.now, aura.timeLeft = bearWH, now, timeLeft
end)

-- Through-wall pass. The depth/skybox guard matters: this hook also fires for the 3D
-- skybox and for depth prepasses, and drawing there puts a second copy in the sky.
hook.Add("PostDrawTranslucentRenderables", "BearAuraSolid", function(bDrawingDepth, bDrawingSkybox, isDraw3DSkybox)
	if bDrawingDepth or bDrawingSkybox or isDraw3DSkybox then return end
	if not auraActive then return end

	ForEachAuraGroup(aura, function(vis, nVis, occ, nOcc, col, wallhack)
		if wallhack and nOcc > 0 then DrawSolidAuraList(occ, nOcc, col) end
	end)
end)

-- Line-of-sight pass, outline backend.
--
-- PreDrawOpaqueRenderables specifically: the offset copies have to be laid down BEFORE the
-- players render, so the real model draws over the top and covers the middle. Drawing them
-- afterwards would paint solid silhouettes over everyone instead of rims.
-- Which visible players get an outline this frame, and in what colour. Rebuilt each frame
-- before any player is drawn, consumed per player in PrePlayerDraw below.
local outlineColour = {}

hook.Add("PreDrawOpaqueRenderables", "BearAuraOutlineBuild", function(bDrawingDepth, bDrawingSkybox)
	if bDrawingDepth or bDrawingSkybox then return end

	table.Empty(outlineColour)
	if not auraActive then return end

	ForEachAuraGroup(aura, function(vis, nVis, occ, nOcc, col)
		for i = 1, nVis do
			outlineColour[vis[i]] = col
		end
	end)
end)

-- PrePlayerDraw fires immediately before the engine draws that specific player, so the
-- real model is guaranteed to land on top of the shell.
--
-- Deliberately does NOT return true to suppress the engine's draw: that would also stop
-- PostPlayerDraw firing, which is where the pointshop renders accessories.
-- Per-player diagnostic. `has_aura_dump` in the client console prints, for every player,
-- every input the outline depends on -- so "some are outlined and some are not" stops being
-- a thing to reason about and becomes a table to read.
--
-- Exists because this bug survived three rounds of reading the code and guessing. Each of
-- the fields below was, at some point, the thing I was sure it must be.
concommand.Add("has_aura_dump", function()
	local me = LocalPlayer()
	local vp = auraViewPos or me:EyePos()
	MsgN(string.format("aura: active=%s seekersVis=%d loose=%s blind=%s range=%d",
		tostring(auraActive), aura.nSeekV or -1,
		tostring(HAS.SeekerLoose()), tostring(HAS.SeekerBlind()),
		HASClientCFG.OutlineMaxRange or -1))
	MsgN(string.format("%-22s %-5s %-5s %-8s %-7s %s", "name", "team", "alive", "dist", "inList", "model"))
	for _, p in ipairs(player.GetAll()) do
		MsgN(string.format("%-22s %-5d %-5s %-8d %-7s %s",
			string.sub(p:Nick(), 1, 22), p:Team(), tostring(p:Alive()),
			math.floor(vp:Distance(p:GetPos())),
			tostring(outlineColour[p] ~= nil), p:GetModel()))
	end
end)

hook.Add("PrePlayerDraw", "BearAuraOutline", function(ply)
	-- DrawModel on a player re-fires this hook. Without the guard it recurses until the
	-- process runs out of memory.
	if drawingAura then return end

	local col = outlineColour[ply]
	if not col then return end

	HAS.DrawOutlineAura(ply, col)
end)

-- ============================================================================
-- INFECTION CLIENT EFFECTS
-- ============================================================================

local CatchFlashAlpha = 0
local LastHiderFlashAlpha = 0
local LastHiderName = nil
local LastHiderShowTime = 0

-- The seeker has been picked. An EVENT -- a flash and a sound, once.
--
-- This used to also set HAS.SeekerChosen, which the HUD and the aura then read as state.
-- That was the wrong shape: a message missed once leaves the flag wrong until the next
-- round, and it was seen doing exactly that. State is derived now (HAS.SeekerLoose), and
-- this handler does only what a net message is good at.
net.Receive("HAS_SeekerState", function()
	if net.ReadBool() then
		CatchFlashAlpha = 200
		surface.PlaySound("ambient/alarms/warningbell1.wav")
	end
end)

-- Somebody was caught — a red pulse, loudest for the person it happened to.
net.Receive("HAS_Caught", function()
	local ply = net.ReadEntity()
	if IsValid(ply) and ply == LocalPlayer() then
		CatchFlashAlpha = 255
		surface.PlaySound("npc/zombie/zombie_pain1.wav")
	else
		CatchFlashAlpha = math.max(CatchFlashAlpha, 80)
	end
end)

-- Last hider announcement
local IamLastHider = false
local HeartbeatNext = 0

net.Receive("HAS_LastHider", function()
	local lms = net.ReadEntity()
	if IsValid(lms) then
		LastHiderName = lms:Nick()
		LastHiderShowTime = CurTime() + 5
		LastHiderFlashAlpha = 255
		surface.PlaySound("buttons/button17.wav")

		if lms == LocalPlayer() then
			IamLastHider = true
			HeartbeatNext = CurTime() + 1
			surface.PlaySound("ambient/alarms/klaxon1.wav")
		else
			IamLastHider = false
		end
	end
end)

-- Reset on round end
hook.Add("OnRoundEnd", "ResetLastHiderClient", function()
	IamLastHider = false
end)

-- Clear on being caught (stop the heartbeat immediately)
hook.Add("PostPlayerDeath", "ClearLastHiderOnDeath", function()
	IamLastHider = false
end)

-- Scratch colours for the effects below. Reused rather than rebuilt, because these run every
-- frame while an effect is up, and each of them has an alpha that changes per frame while
-- its rgb comes from a player-set palette entry.
local fxFlash  = Color(0, 0, 0)
local fxBanner = Color(0, 0, 0)
local fxTitle  = Color(0, 0, 0)
local fxSub    = Color(0, 0, 0)
local fxGlow   = Color(0, 0, 0)

-- Writes `src`'s rgb and the given alpha into `dst`.
local function FxColour(dst, src, alpha)
	dst.r, dst.g, dst.b, dst.a = src.r, src.g, src.b, alpha
	return dst
end

-- Draw infection screen effects
hook.Add("HUDPaint", "InfectionScreenEffects", function()
	local sw, sh = ScrW(), ScrH()

	-- Scales the three full-screen washes only, never the banners. At 0 the flashes are gone
	-- and every banner is still fully readable — the point is to remove the photosensitivity
	-- hazard without removing the information.
	local flash = HASClientCFG.FlashIntensity

	-- Red flash (infection round start / conversion)
	if CatchFlashAlpha > 1 then
		CatchFlashAlpha = Lerp(FrameTime() * 3, CatchFlashAlpha, 0)
		if flash > 0 then
			draw.RoundedBox(0, 0, 0, sw, sh,
				FxColour(fxFlash, HASClientCFG.CatchFlash, math.floor(CatchFlashAlpha * flash)))
		end
	end

	-- Last hider banner
	if LastHiderName and CurTime() < LastHiderShowTime then
		LastHiderFlashAlpha = Lerp(FrameTime() * 2, LastHiderFlashAlpha, 0)

		local remaining = LastHiderShowTime - CurTime()
		local alpha = math.Clamp(remaining * 80, 0, 255)
		local bannerH = 64
		local bannerY = sh * 0.2

		draw.RoundedBox(8, sw * 0.15, bannerY, sw * 0.7, bannerH,
			FxColour(fxBanner, HASClientCFG.BannerBG, alpha * 0.85))
		draw.SimpleText("LAST HIDER", "BearHUD_Big", sw / 2, bannerY + 16,
			FxColour(fxTitle, HASClientCFG.LastHiderTitle, alpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		-- The player's own name, left white rather than made a setting: it is the one piece
		-- of text on the banner that has to read against whatever the title colour is.
		draw.SimpleText(LastHiderName, "BearHUD_Medium", sw / 2, bannerY + 44,
			FxColour(fxSub, color_white, alpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

		-- Golden glow flash
		if LastHiderFlashAlpha > 1 and flash > 0 then
			draw.RoundedBox(0, 0, 0, sw, sh,
				FxColour(fxGlow, HASClientCFG.LastHiderGlow, math.floor(LastHiderFlashAlpha * 0.3 * flash)))
		end
	end

	-- Last hider: heartbeat and a warning line.
	--
	-- These stay even though the buff package they used to announce is gone. They were never
	-- telling the player about the HP and the speed boost; they were telling them everyone
	-- else is now looking for exactly one person, and that is more true now, not less --
	-- they are also trailing a visible line behind them.
	if IamLastHider and LocalPlayer():Alive() and LocalPlayer():Team() == TEAM_HIDE then
		if CurTime() >= HeartbeatNext then
			surface.PlaySound("player/heartbeat1.wav")
			HeartbeatNext = CurTime() + 1.2
		end

		local pulse = math.abs(math.sin(CurTime() * 2.5)) * 0.6 + 0.2
		local adAlpha = math.floor(pulse * 200 + 55)
		draw.SimpleText("YOU ARE THE LAST ONE", "BearHUD_Small", sw / 2, 70,
			FxColour(fxTitle, HASClientCFG.AdrenalineText, adAlpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end)
