-- GamesOMG Teleport for Subnautica 2 · UE4SS 4.0.0 Lua mod · MIT · https://gamesomg.com/subnautica-2-map/
-- Pick a place. Go there. Get back.
--   F7  opens the panel: paste a /tp line copied from a map pin (Ctrl+V, Enter), or type to find a place and press Enter.
--   F9  takes you back to where you were before your last teleport (press again to swap back). After a death it takes you to
--       where you died first, once; the spot it had before is still there after that.
-- (Subnautica 2 keeps F8 for its feedback form and F10 for its debug settings, so the keys are F7 and F9.)
-- Moves you with the engine's own teleport (Actor:K2_TeleportTo, which refuses a spot inside rock), K2_SetActorLocation as
-- a fallback. Watches the landing for 3 s: if the game shoves you out of the spot, it puts you back where you were. If you die in
-- those 3 s it stops watching and leaves you to the game's own respawn: the way back is then the one to where you died.
-- Swimming only: in a vehicle it says so and does nothing (the survey measured a swimmer's spots, not a sub's).
-- Keys and the spoiler switch live in settings.txt in this mod's folder, which the mod writes at its first start.

local VERSION = "0.3.0"
local TAG = "[GamesOMG Teleport] "
local UEHelpers = require("UEHelpers")

local function log(s) print(TAG .. tostring(s) .. "\n") end

-- ── where this mod lives (settings.txt sits in the mod folder, one up from Scripts) ──────────────────────────────────
local SCRIPTS = (debug.getinfo(1, "S").source or ""):match("^@(.*[\\/])") or ""
local MODDIR = SCRIPTS:gsub("[Ss]cripts[\\/]$", "")

-- settings.txt is the player's file. No zip has it in it (an update would put the usual keys over his): the mod writes this one when there is
-- none, and never touches one that is there
local SETTINGS = [[
; GamesOMG Teleport keys. Any UE4SS key name works: F1-F12, INSERT, HOME, NUM_ZERO...
; Subnautica 2 already uses F8 (its feedback form) and F10 (its debug settings), so these default to F7 and F9.
; Change one if another mod already uses it, then restart the game.
PanelKey = F7
BackKey = F9
; Blackbox, audio log, data card and signal titles, and what the Axum glyphs say, give the story away. no = the list names them
; by kind; yes = the list shows the words.
ShowSpoilers = no
]]
local SET = { PanelKey = "F7", BackKey = "F9", ShowSpoilers = "no" }
do
    local path = MODDIR .. "settings.txt"
    local f, why, code = io.open(path, "r")
    if f then
        for line in f:lines() do
            local k, v = line:match("^%s*([%w_]+)%s*=%s*([^;#]-)%s*$")
            if k and v and v ~= "" then SET[k] = v end
        end
        f:close()
    elseif code == 2 then                               -- 2 = no such file. Anything else (in use, no rights) is one that may well be there
        local w = io.open(path, "w")
        if w and w:write(SETTINGS) and w:close() then log("settings.txt wasn't there: written, with the usual keys")
        else log("settings.txt isn't there and can't be written: the usual keys, F7 and F9") end
    else log("settings.txt can't be read (" .. tostring(why) .. "): the usual keys, F7 and F9") end
end
for k, usual in pairs({ PanelKey = "F7", BackKey = "F9" }) do           -- a key the mod names on screen has to be one that works
    if not Key[SET[k]] and Key[SET[k]:upper()] then SET[k] = SET[k]:upper() end
    if not Key[SET[k]] then log("unknown key '" .. SET[k] .. "' in settings.txt; using " .. usual); SET[k] = usual end
end
local SPOILERS = ({ yes = true, ["true"] = true, on = true, ["1"] = true })[(SET.ShowSpoilers or ""):lower()] == true

local okPlaces, PLACES = pcall(require, "places")
if not okPlaces or type(PLACES) ~= "table" then
    log("places.lua missing or broken: the panel has no list (" .. tostring(PLACES) .. ")")
    PLACES = { places = {}, groups = {} }
end

-- ── colours: the GamesOMG panel palette (the Planet Crafter mod's), given in sRGB and turned linear for UMG ─────────
local function lin(hex, a)
    local function ch(v)
        v = v / 255
        return v <= 0.04045 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4
    end
    return { R = ch((hex >> 16) & 255), G = ch((hex >> 8) & 255), B = ch(hex & 255), A = a or 1.0 }
end
local COL = {
    panel = lin(0x0E1015, 0.86), field = lin(0x21252D), line = lin(0x2B3038),
    text = lin(0xEBF0F5), muted = lin(0x9EABBA), dim = lin(0x6B7685),
    accent = lin(0xFF9E33), orange = lin(0xF08000), bad = lin(0xFF8A80), good = lin(0x8CD99A), deep = lin(0x7FC4FF),
    hover = lin(0xFFFFFF, 0.07), sel = lin(0xFF9E33, 0.22), clear = lin(0x000000, 0.0),
    btn = lin(0xFF9E33, 0.18), btnHover = lin(0xFF9E33, 0.32),
}

-- ── state ───────────────────────────────────────────────────────────────────────────────────────────────────────────
local S = {
    ui = nil, toast = nil, open = false, back = nil, pending = nil,
    vis = {}, sel = 0, lastText = nil, hover = nil, hoverAt = 0, query = "", filt = false,
    toastLeft = 0, prevCursor = false, tick = 0, uiFailed = false,
    death = nil, dead = nil, low = nil, tell = nil, trail = {}, auth = nil, gone = 0, wrote = {},
}

-- ── engine helpers ──────────────────────────────────────────────────────────────────────────────────────────────────
local CLS = {}
local function cls(path)
    if CLS[path] == nil then
        local c = StaticFindObject(path)
        CLS[path] = (c and c:IsValid()) and c or false
    end
    return CLS[path] or nil
end

-- the first of several paths that exists (the game's module name is read in the survey; the others are fallbacks)
local function clsAny(paths)
    for _, p in ipairs(paths) do
        local c = cls(p)
        if c then return c, p end
    end
    return nil
end

local PLAYER = { "/Script/Subnautica2.SN2PlayerCharacter" }
local VEHICLE = { "/Script/Subnautica2.SN2PossessableVehicle", "/Script/UWEVehicle.UWEVehicle" }

local function wbl() return cls("/Script/UMG.Default__WidgetBlueprintLibrary") end

-- a widget we made can be garbage-collected by the engine (a panel taken off screen, a world reload): check before use
local function alive(o)
    local ok, v = pcall(function() return o ~= nil and o:IsValid() end)
    return ok and v == true
end

local function isA(o, paths)
    local c = clsAny(paths)
    if not (c and alive(o)) then return false end
    local ok, r = pcall(function() return o:IsA(c) end)
    return ok and r == true
end

local function className(o)
    local ok, n = pcall(function() return o:GetClass():GetFName():ToString() end)
    return ok and n or ""
end

local function pawnOf()
    local pc = UEHelpers.GetPlayerController()
    if not (pc and pc:IsValid()) then return nil, nil end
    local p = pc.Pawn
    if p and p:IsValid() then return pc, p end
    return pc, nil
end

-- something else that has hold of you: the biobed you wake up on in a new world, say. Moved off it, the body is thrown far out of the sea when the
-- game lets go of it, and stays stiff until the game is restarted (seen 12-13)
local function heldBy(p)
    local ok, par = pcall(function() return p:GetAttachParentActor() end)
    return ok and alive(par)
end

-- the vehicle you're in, if any: the controller possesses it, or the character rides it (attached as its pilot)
local function vehicleOf(p)
    if isA(p, VEHICLE) then return p end
    local ok, par = pcall(function() return p:GetAttachParentActor() end)
    if ok and alive(par) then
        if isA(par, VEHICLE) then return par end
        local n = className(par):lower()
        if n:find("tadpole", 1, true) or n:find("vehicle", 1, true) or n:find("exosuit", 1, true) then return par end
    end
    return nil
end

local function vehicleName(v)
    local n = className(v):lower()
    if n:find("tadpole", 1, true) then return "the Tadpole" end
    return "the vehicle"
end

local function movementMode(p)
    local ok, m = pcall(function() return p.CharacterMovement.MovementMode end)
    return ok and m or -1
end

-- the engine's own pause flag: alone in a world, the game's menu and its respawn screen set it
local function isPaused(o)
    local ok, v = pcall(function() return cls("/Script/Engine.Default__GameplayStatics"):IsGamePaused(o) end)
    return ok and v == true
end

-- a window of the game's own is up: its PDA, a storage box, a fabricator, the pause menu. They show the cursor (our panel does too), and alone in a
-- world the pause menu stops it. While one is up nothing moves you and the input is the game's: a landing can't be watched in a world that
-- stands still, and a mode set under an open window is not the one it needs (12-13)
local function gameWindow(pc)
    local ok, shown = pcall(function() return pc.bShowMouseCursor end)
    return (ok and shown == true and not S.open) or isPaused(pc)
end

local function v3(x, y, z) return { X = x + 0.0, Y = y + 0.0, Z = z + 0.0 } end

-- is there something solid between a and b? nil = this build doesn't answer. The player and the surface of the water don't count
local function solid(p, a, b)
    local hit, c = {}, { R = 0, G = 0, B = 0, A = 0 }
    local ok, was = pcall(function()
        return UEHelpers.GetKismetSystemLibrary():LineTraceSingle(p, v3(a.x, a.y, a.z), v3(b.x, b.y, b.z), 0, false, {}, 0, hit, true, c, c, 0.0)
    end)
    if not ok or type(was) ~= "boolean" then return nil end
    return was, was and hit or nil
end

-- ── widgets, built from Lua (no .pak): a native CommonUserWidget hosts a tree we make ourselves ─────────────────────
local function new(path, outer)
    local c = cls(path)
    if not c then error("no class " .. path) end
    local o = StaticConstructObject(c, outer)
    if not (o and o:IsValid()) then error("could not make " .. path) end
    return o
end

local HOSTS = { "/Script/CommonUI.CommonUserWidget", "/Script/UMG.UserWidget" }
local function makeHost(pc)
    for _, path in ipairs(HOSTS) do
        local c = cls(path)
        if c then
            local ok, w = pcall(function() return wbl():Create(pc, c, pc) end)
            if ok and w and w:IsValid() then
                if not (w.WidgetTree and w.WidgetTree:IsValid()) then
                    w.WidgetTree = new("/Script/UMG.WidgetTree", w)
                end
                return w
            end
        end
    end
    error("no widget class this game lets us create")
end

local FONT = nil   -- the font the panel's text uses, found once
local function findFont()
    if FONT ~= nil then return FONT or nil end
    FONT = false
    local want = SET.Font
    local all = FindAllOf("Font") or {}
    local best, score = nil, -1
    for _, f in ipairs(all) do
        local n = f:GetFullName()
        local s = 0
        if want and n:find(want, 1, true) then s = 100
        elseif n:find("/Engine/EngineFonts/Roboto.Roboto", 1, true) then s = 50   -- Regular + Bold faces, every build
        elseif n:find("Roboto", 1, true) and not n:find("DistanceField", 1, true) then s = 10
        elseif n:lower():find("body", 1, true) or n:lower():find("regular", 1, true) then s = 20 end
        if n:find("/Engine/", 1, true) and s < 10 then s = s + 1 end
        if s > score then best, score = f, s end
    end
    if best then FONT = best; log("font: " .. best:GetFullName()) end
    return FONT or nil
end

local function styleText(tb, size, colour, bold)
    pcall(function()
        local f = tb.Font
        local font = findFont()
        if font then f.FontObject = font end
        f.Size = size
        if bold ~= nil then f.TypefaceFontName = FName(bold and "Bold" or "Regular") end
        tb:SetFont(f)
    end)
    pcall(function() tb:SetColorAndOpacity({ SpecifiedColor = colour, ColorUseRule = 0 }) end)
end

local function text(tree, s, size, colour, bold)
    local tb = new("/Script/UMG.TextBlock", tree)
    tb:SetText(FText(s))
    styleText(tb, size, colour, bold)
    pcall(function() tb:SetVisibility(3) end)    -- HitTestInvisible: the row under it takes the mouse
    return tb
end

-- long text wraps inside its own column and is clipped to it, so it never runs over the text beside it
local function wrapped(tb)
    pcall(function() tb:SetAutoWrapText(true) end)
    pcall(function() tb.AutoWrapText = true end)
    pcall(function() tb:SetClipping(1) end)        -- EWidgetClipping::ClipToBounds
    return tb
end

local function setText(tb, s, colour)
    tb:SetText(FText(s))
    if colour then pcall(function() tb:SetColorAndOpacity({ SpecifiedColor = colour, ColorUseRule = 0 }) end) end
end

local function rounded(border, r)
    pcall(function()
        local b = border.Background
        b.DrawAs = 4                                   -- RoundedBox
        b.OutlineSettings.CornerRadii = { X = r, Y = r, Z = r, W = r }
        b.OutlineSettings.RoundingType = 0             -- FixedRadius
        border:SetBrush(b)
    end)
end

local function box(tree, colour, pad, radius)
    local b = new("/Script/UMG.Border", tree)
    b:SetBrushColor(colour)
    b:SetPadding(pad)
    if radius then rounded(b, radius) end
    return b
end

local function M(l, t, r, b) return { Left = l, Top = t, Right = r or l, Bottom = b or t } end

local function vadd(vb, w, pad, fill)
    local s = vb:AddChildToVerticalBox(w)
    if pad then s:SetPadding(pad) end
    if fill then s:SetSize({ SizeRule = 1, Value = 1.0 }) end
    return s
end

local function hadd(hb, w, pad, fill)
    local s = hb:AddChildToHorizontalBox(w)
    if pad then s:SetPadding(pad) end
    if fill then s:SetSize({ SizeRule = 1, Value = 1.0 }) end
    s:SetVerticalAlignment(2)
    return s
end

local function centre(canvas, w, sx, sy, ay, py)
    local s = canvas:AddChildToCanvas(w)
    s:SetAnchors({ Minimum = { X = 0.5, Y = ay or 0.5 }, Maximum = { X = 0.5, Y = ay or 0.5 } })
    s:SetAlignment({ X = 0.5, Y = ay or 0.5 })
    if sx then s:SetSize({ X = sx, Y = sy }) else s:SetAutoSize(true) end
    s:SetPosition({ X = 0, Y = py or 0 })
    return s
end

-- the sea we know: the edge-of-world ring (build 26494769) is X -374,410..-102,625, Y 291,027..481,904, plus a margin
local SEA = { x0 = -390000, x1 = -90000, y0 = 280000, y1 = 500000, zlo = -120000, zhi = 20000 }
local function inSea(x, y, z) return x >= SEA.x0 and x <= SEA.x1 and y >= SEA.y0 and y <= SEA.y1 and z >= SEA.zlo and z <= SEA.zhi end

-- ── my places + ticks: plain text files next to the mod (My places hold across your saves: one sea; ticks don't) ──────
local MINE_FILE, TICK_FILE = MODDIR .. "my-places.txt", MODDIR .. "ticks.txt"
S.saved, S.ticks, S.shared, S.sections = {}, {}, {}, nil
do
    local f = io.open(MINE_FILE, "r")
    if f then
        for line in f:lines() do
            local n, x, y, z, yaw = line:match("^(.-)\t(%-?[%d.]+)\t(%-?[%d.]+)\t(%-?[%d.]+)\t(%-?[%d.]+)%s*$")
            if n then S.saved[#S.saved + 1] = { n = n, x = tonumber(x), y = tonumber(y), z = tonumber(z), yaw = tonumber(yaw) } end
        end
        f:close()
    end
end

local function readTicks(path)
    local out = {}
    local t = io.open(path, "r")
    if t then
        for line in t:lines() do
            local id = line:match("^%s*(.-)%s*$")
            if id ~= "" then out[id] = true end
        end
        t:close()
    end
    return out
end

local function writeLines(path, lines)
    local f = io.open(path, "w")
    if not f then log("can't write " .. path); return false end
    for _, l in ipairs(lines) do f:write(l, "\n") end
    f:close()
    return true
end

local function saveMine()
    local L = {}
    for _, p in ipairs(S.saved) do
        L[#L + 1] = string.format("%s\t%.0f\t%.0f\t%.0f\t%.0f", (p.n:gsub("[\t\r\n]", " ")), p.x, p.y, p.z, p.yaw or 0)
    end
    return writeLines(MINE_FILE, L)
end

local function writeTicks(path, ...)
    local all, L = {}, {}
    for _, ids in ipairs({ ... }) do for id in pairs(ids) do all[id] = true end end
    for id in pairs(all) do L[#L + 1] = id end
    table.sort(L)
    return writeLines(path, L)
end
local function saveTicks()
    if S.tickFile then return writeTicks(S.tickFile, S.ticks) end
    return writeTicks(TICK_FILE, S.ticks, S.shared)     -- a world with no name: what is in there from before stays in there
end

-- a file put aside under a name the mod never reads: ticks-old.txt, then ticks-old2.txt
local function aside(path)
    local stem = path:match("^(.*)%.txt$")
    for i = 1, 99 do
        local to = stem .. "-old" .. (i > 1 and i or "") .. ".txt"
        local f = io.open(to, "r")
        if f then f:close() else return os.rename(path, to) and to:match("[^\\/]+$") or nil end
    end
end

-- ticks are kept per save (two games share the sea, not their finds; a guest's go by themselves, see useWorld), keyed by the save slot the game loaded or started
-- the world with: the travel URL carries "?SaveSlotName=<slot>" (savegame_0 is the first save's file, savegame_0.sav)
local function slotFrom(s)
    if type(s) ~= "string" then return nil end
    local v = s:match("[?&]SaveSlotName=([^?&]+)")
    if v and v ~= "" then return v end
    return nil
end

local NEW_WORLD = "the save system, a new world"
local function worldKey()
    local id, via
    pcall(function()
        local gm = UEHelpers.GetGameModeBase()
        if alive(gm) then id = slotFrom(gm.OptionsString:ToString()); if id then via = "GameMode.OptionsString" end end
    end)
    if not id then
        pcall(function()
            local w = UEHelpers.GetWorld()
            if alive(w) then
                local u = w.URL
                for i = 1, #u.Op do
                    local o = u.Op[i]:ToString()
                    local v = o:match("^SaveSlotName=(.+)$")
                    if v and v ~= "" then id, via = v, "World.URL"; break end
                end
            end
        end)
    end
    -- a world you started just now carries no slot in its URL. The save system has one for it from the first moment
    if not id and (S.slotAsks or 0) < 15 then           -- (it walks the game's objects: not for ever)
        S.slotAsks = (S.slotAsks or 0) + 1
        pcall(function()
            local c = FindFirstOf("UWESaveGameSubsystem").SaveContext.SaveGameCollection
            local v = alive(c) and c.ContainerInfo.SlotName:ToString() or ""
            if v ~= "" and v ~= "Empty" then id, via = v, NEW_WORLD end
        end)
    end
    if id then id = id:gsub("[^%w_%-%.]", "_") end
    return id, via
end

-- whose world is it: true = yours (alone, or hosting), false = you're a guest in it, nil = the game can't say yet. A guest's own body is never his to
-- decide about, and only the host's game has a game mode
local function hosting(p)
    local ok, v = pcall(function() return p:HasAuthority() end)
    if ok and type(v) == "boolean" then return v end
    local fine, gm = pcall(function() return alive(UEHelpers.GetGameModeBase()) end)
    if fine and gm then return true end
    return nil
end

-- the world you are in, by the engine's name for its game mode: the same for as long as you stay, another one for the next world
local function worldName()
    local ok, n = pcall(function() local gm = UEHelpers.GetGameModeBase(); return alive(gm) and gm:GetFullName() end)
    return ok and n or "?"
end

-- ── where you died: one spot per save, in death-<save slot>.txt, until you've been back or died again ──────────────────
-- A line per thing known, tabs between: `died` x y z · `box` x y z (where the game left your things) · `heat` degrees (the water there) ·
-- `go` x y z yaw floor heat how (where the mod puts you, on a floor or not, the water there; the next one is for when that doesn't hold).
-- Anything else is skipped, and a file with no `died` or no `go` that reads is no death at all
local function deathFile() return S.auth and S.worldKey and S.worldKey ~= "all" and (MODDIR .. "death-" .. S.worldKey .. ".txt") or nil end
local function hotOf(v) return v and v >= 50 and math.floor(v + 0.5) or nil end       -- water worth a warning, in whole degrees
local function readDeath(path)
    local f = path and io.open(path, "r")
    if not f then return nil end
    local d = { go = {} }
    for line in f:lines() do
        local w = {}
        for t in line:gmatch("[^\t\r]+") do w[#w + 1] = t end
        local x, y, z = tonumber(w[2]), tonumber(w[3]), tonumber(w[4])
        local there = x and y and z and inSea(x, y, z)
        if w[1] == "died" and there then d.x, d.y, d.z = x, y, z
        elseif w[1] == "box" and there then d.box = { x = x, y = y, z = z }
        elseif w[1] == "heat" then d.heat = hotOf(x)
        elseif w[1] == "go" and there then d.go[#d.go + 1] = { x = x, y = y, z = z, yaw = tonumber(w[5]) or 0, floor = w[6] == "1", heat = hotOf(tonumber(w[7])), how = w[8] or "?" } end
    end
    f:close()
    return d.x and d.go[1] and d or nil
end
local function keepDeath(d)
    S.death = d
    local path = deathFile()
    if not path then return end                        -- the game didn't say which save: kept until you leave it
    if not d then
        if not os.remove(path) and next(readTicks(path)) then writeLines(path, {}) end      -- (it was there, and stays: then empty)
        return
    end
    local L = { string.format("died\t%.0f\t%.0f\t%.0f", d.x, d.y, d.z) }
    if d.box then L[#L + 1] = string.format("box\t%.0f\t%.0f\t%.0f", d.box.x, d.box.y, d.box.z) end
    if d.heat then L[#L + 1] = string.format("heat\t%d", d.heat) end
    for _, g in ipairs(d.go) do L[#L + 1] = string.format("go\t%.0f\t%.0f\t%.0f\t%.0f\t%d\t%d\t%s", g.x, g.y, g.z, g.yaw, g.floor and 1 or 0, g.heat or 0, g.how) end
    writeLines(path, L)
end

local function count(ids) local n = 0; for _ in pairs(ids) do n = n + 1 end; return n end

-- ticks.txt is the list of no world in particular. 0.1.x and 0.2.0 wrote the ticks of every world you had just started into it, and of every game
-- you were a guest in, all in one, and showed them in the next one (such a world has no save name in its URL, and they knew no other place to
-- look). Nobody can say now whose they are: they stay out of every world until you put them in one yourself (the row on top of the Found drawer,
-- takeShared below). The mod still writes there when it can't find out which of your saves it is in, and reads none of it back by itself either.
-- A guest has a list of his own, one for all the games he joins (the host's save has no name he could know): ticks-guest.txt

-- the ticks of the world you are in. True when it changed. Until the game has said whose world it is, nothing is read and nothing written
local GUEST = "guest"
local function useWorld()
    if S.auth == nil then return false end
    local key, via = GUEST, "you're a guest here"
    if S.auth then key, via = worldKey(); key = key or "all" end
    if key == S.worldKey then return false end
    local noted = S.worldKey == "all" and S.death and S.death.body == S.meName and S.death or nil     -- before the game said which save
    -- a world you started just now has nothing yet: a file under its name is from a world that had this slot before and is gone
    local world = worldName()
    local fresh = via == NEW_WORLD and S.wrote[key] ~= world
    if via == NEW_WORLD then S.wrote[key] = world end
    local early = S.auth and S.worldKey == "all" and S.world == world and S.ticks or {}            -- ticked before the game said which save
    S.worldKey, S.world = key, world
    S.tickFile = key ~= "all" and (MODDIR .. "ticks-" .. key .. ".txt") or nil
    S.ticks = S.tickFile and readTicks(S.tickFile) or {}
    if fresh and next(S.ticks) then
        local to = aside(S.tickFile)
        log("save " .. key .. " is new: " .. count(S.ticks) .. " ticks of an older world in that slot " .. (to and ("are in " .. to .. " now") or "left out"))
        S.ticks = {}
    end
    if next(early) then
        for id in pairs(early) do S.ticks[id] = true end
        if saveTicks() then writeTicks(TICK_FILE, S.shared) end
    else S.shared = readTicks(TICK_FILE) end
    if noted then keepDeath(noted)
    elseif fresh then keepDeath(nil)
    else S.death = readDeath(deathFile()) end
    log("save " .. key .. (via and (" (read via " .. via .. ")") or " (the game didn't say which save: what you tick goes to ticks.txt)")
        .. ": " .. count(S.ticks) .. " found" .. (next(S.shared) and (", " .. count(S.shared) .. " in ticks.txt from a world with no name") or "")
        .. (S.death and ", a death to go back to" or ""))
    if S.sections then S.sections = nil end
    return true
end

-- where a place is, for its row: its area, how deep, and how far from you
local function depthOf(z)
    local d = math.floor(-z / 100 + 0.5)
    if d < 2 then return "at the surface" end
    return d .. " m down"
end

local function placeKey(p) return p.id or (p.n .. "@" .. math.floor(p.x) .. "," .. math.floor(p.y)) end

-- a story row (blackbox, audio log, data card), an Axum glyph or a signal carries its kind: shown instead of its title
-- unless spoilers are on
local function nameOf(p)
    if p.kind and not SPOILERS then return p.kind end
    return p.n
end

-- water past 50 °C hurts without the Heat Tolerance adaptation, which takes you to 100. The whole Graveyard is 85 (read on the game's
-- own gauge). p.h = the water where you land, when it is past 50: the row, a pasted line and the arrival message all say it
-- Without it 85 °C took 10 of 100 health every 2 s (a new Survival game, 12-13): dead 21 s after the first stroke. The game's second line
-- is 75; between 50 and 75 nobody has timed it, so there the message only says what to bring
local NEED, TOP, BURN = "Heat Tolerance", 100, 75
local function hotRow(h) return string.format("%d °C water: bring %s", h, NEED) end
local function hotHere(h, where)
    return string.format("The water %s is %d °C" .. (h > TOP and ", too hot even with %s." or h >= BURN and ". Without %s you last about 20 seconds." or ". Bring %s."),
        where or "here", h, NEED)
end

-- a place whose landing is not beside it (the things in the hot cave, where the water is hotter still) lands at a mouth, p.m, one of
-- PLACES.mouths: its name. The row, the toast and a pasted line all say it, from these fields: p.swim metres to swim, p.to which way
-- ("" = right below), p.dn metres further down, p.t the water at the thing
local function mouthOf(p) return p.m and (PLACES.mouths or {})[p.m] or nil end
local function wayText(p)
    local s, dn = string.format("%d m to swim, ", p.swim), p.dn or 0
    local depth = string.format("%d m %s%s", math.abs(dn), p.to == "" and "straight " or "", dn >= 0 and "down" or "up")
    if p.to == "" then return s .. depth end
    return s .. p.to .. (math.abs(dn) >= 3 and (" and " .. depth) or "")
end
-- how hot it is at the thing, and whether the adaptation is enough for it
local function thereText(p)
    return string.format("%d °C at the thing%s", p.t, p.t > TOP and (", too hot even with " .. NEED) or "")
end
-- the line across the foot of a row: how hot the water is, or that you land short of the thing. Nil in cool water
local function noteOf(p)
    local M = mouthOf(p)
    if M then return string.format("Lands at %s: %s. %d °C where you land, %s.%s", M.n, wayText(p), p.h, thereText(p), p.t > TOP and "" or (" Bring " .. NEED .. ".")) end
    return p.h and hotRow(p.h) or nil
end

-- ── the list, as data: the panel draws a page of it at a time, so its length costs nothing ─────────────────────────────
-- PAGE rows of a heading, then a "Show more" row. Headings that open together (all the ones a search hits, all the ones in the
-- Found drawer) share SHARED rows, never fewer than SHARE_MIN each. Counts and searches always cover the whole list.
local PAGE, SHARED, SHARE_MIN = 40, 60, 3
local function shareOf(headings) return math.max(SHARE_MIN, math.min(PAGE, SHARED // math.max(1, headings))) end

-- from where you were when the panel opened, squared, in cm
local function distTo(p)
    local h = S.here
    return h and ((p.x - h.x) ^ 2 + (p.y - h.y) ^ 2 + (p.z - h.z) ^ 2) or 0
end

local function entryOf(p, s)
    local shown = s.mine and p.n or nameOf(p)
    local e = { p = p, sec = s, id = placeKey(p), shown = shown, name = shown:lower(), d = distTo(p) }
    local M = mouthOf(p)
    e.key = (shown .. " " .. (p.a or "") .. " " .. (p.k or "") .. " " .. (p.c or "") .. (M and (" " .. M.n .. " " .. NEED) or "")):lower()
    if SPOILERS and p.kind then e.key = e.key .. " " .. p.kind:lower() end
    return e
end

local function remine(s)
    s.items = {}
    for _, p in ipairs(S.saved) do s.items[#s.items + 1] = entryOf(p, s) end
end

-- sections: My places first (open), then the list's groups, closed until you open one or type
local function sections()
    if S.sections then return S.sections end
    local secs = { { id = "mine", label = "My places", open = true, mine = true } }
    remine(secs[1])
    local byG = {}
    local function add(id, label)
        local s = { id = id, label = label, open = false, items = {} }
        secs[#secs + 1] = s
        byG[id] = s
        return s
    end
    for _, g in ipairs(PLACES.groups or {}) do add(g.id, g.label) end
    for _, p in ipairs(PLACES.places or {}) do
        local s = byG[p.g] or add(p.g, p.g)
        s.items[#s.items + 1] = entryOf(p, s)
    end
    -- Found: a ticked place leaves its group and sits in a closed drawer at the bottom, under the same
    -- heading, in the same order; unticked, it goes back
    S.drawer = { id = "found", label = "Found", open = false, drawer = true }
    for i, s in ipairs(secs) do
        if i > 1 then s.found = { id = s.id .. "-found", label = s.label, open = true, parent = S.drawer, twin = s } end
    end
    S.sections = secs
    return secs
end

local function nearer(a, b)
    if a.d ~= b.d then return a.d < b.d end
    if a.name ~= b.name then return a.name < b.name end
    return a.id < b.id
end

-- how far each place is from where you are, and every heading nearest first (My places keep the order you saved them in).
-- Done when the panel opens, so nothing changes places while you read it
local function measure(here)
    S.here = here and { x = here.X, y = here.Y, z = here.Z } or nil
    for _, s in ipairs(sections()) do
        for _, e in ipairs(s.items) do e.d = distTo(e.p) end
        if not s.mine then table.sort(s.items, nearer) end
    end
end

-- back to a first page under every heading
local function firstPages()
    for _, s in ipairs(sections()) do
        s.extra, s.shut = 0, false
        if s.found then s.found.extra, s.found.shut = 0, false end
    end
    S.drawer.shut = false
end

local function cleanQuery(q) return ((q or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")) end

-- what the panel shows for q (cleaned): its rows from the top, and the row Enter goes to. A row is a heading, a hint, a place,
-- "Show more", or the ticks of a world with no name (`shared`: how many); a heading's hits hold every place that matches, its rows only the first pages of them.
-- In a search the places CALLED that come first (the exact name, then names with it in them), then the ones that only share
-- an area, a kind or their contents; nearest first each time. So Enter's target is always the first row of its heading
local function plan(q)
    local filt = q ~= "" and not q:match("^/?tp%s")
    local secs, drawer = sections(), S.drawer
    drawer.total, drawer.match = 0, 0
    local best, withHits, inDrawer = nil, 0, 0
    for _, s in ipairs(secs) do
        local f = s.found
        local buckets = { [s] = { {}, {}, {} } }
        s.total = 0
        if f then f.total, buckets[f] = 0, { {}, {}, {} } end
        for _, e in ipairs(s.items) do
            local t = (f and S.ticks[e.id]) and f or s
            t.total = t.total + 1
            local rank = 1
            if filt then
                rank = (e.name == q and 1) or (e.name:find(q, 1, true) and 2) or (e.key:find(q, 1, true) and 3) or nil
            end
            if rank then
                local b = buckets[t][rank]
                b[#b + 1] = e
                if filt and (not best or rank < best.rank or (rank == best.rank and e.d < best.e.d)) then best = { e = e, rank = rank } end
            end
        end
        for t, b in pairs(buckets) do
            t.hits = b[1]
            for k = 2, 3 do for _, e in ipairs(b[k]) do t.hits[#t.hits + 1] = e end end
            t.match = #t.hits
            if t.match > 0 then withHits = withHits + 1 end
        end
        if s.mine and filt and #s.hits > 1 then              -- saved order is not nearest first: the target leads here too
            for i, e in ipairs(s.hits) do
                if best and e == best.e then table.insert(s.hits, 1, table.remove(s.hits, i)); break end
            end
        end
        if f then
            drawer.total, drawer.match = drawer.total + f.total, drawer.match + f.match
            if f.total > 0 then inDrawer = inDrawer + 1 end
        end
    end
    local function isOpen(s)
        if filt then return s.match > 0 and not s.shut end
        return s.open
    end
    local rows, sel = {}, 0
    local function head(s, count) rows[#rows + 1] = { head = true, sec = s, open = isOpen(s), count = filt and (s.match .. " matching") or count } end
    local function body(s)
        if not isOpen(s) then return end
        if s.mine and s.total == 0 and not filt then
            rows[#rows + 1] = { hint = "Type a name above and press Save here (or just press it).", sec = s }
        end
        local n = math.min(#s.hits, ((filt and shareOf(withHits)) or (s.parent and shareOf(inDrawer)) or PAGE) + (s.extra or 0))
        for i = 1, n do
            rows[#rows + 1] = { e = s.hits[i], p = s.hits[i].p, sec = s }
            if filt and best and s.hits[i] == best.e then sel = #rows end
        end
        if n < #s.hits then rows[#rows + 1] = { more = #s.hits - n, sec = s } end
    end
    for _, s in ipairs(secs) do
        local f = s.found and s.found.total or 0
        if (filt and s.match > 0) or (not filt and (s.mine or s.total > 0)) then
            head(s, s.mine and tostring(s.total) or (f .. " / " .. (s.total + f) .. " found"))
            body(s)
        end
    end
    local shared = not filt and count(S.shared) or 0
    if shared > 0 or (drawer.total > 0 and (not filt or drawer.match > 0)) then
        head(drawer, tostring(drawer.total))
        if isOpen(drawer) then
            if shared > 0 then rows[#rows + 1] = { shared = shared, sec = drawer } end
            for _, s in ipairs(secs) do
                local f = s.found
                if f and ((filt and f.match > 0) or (not filt and f.total > 0)) then head(f, tostring(f.total)); body(f) end
            end
        end
    end
    return rows, sel, filt
end

-- how far, in words
local function farText(m)
    if m < 995 then return string.format("%d m from you", math.floor(m / 10 + 0.5) * 10) end
    return string.format("%.1f km from you", m / 1000)
end

local function sized(tree, w, width, height)
    local sb = new("/Script/UMG.SizeBox", tree)
    if width then sb:SetWidthOverride(width) end
    if height then sb:SetHeightOverride(height) end
    sb:SetContent(w)
    return sb
end

-- ── the rows on screen: a pool of slots, made as they are first needed and used again for whatever row lands there ──────
-- A slot holds up to five faces (a heading, a place, a hint, Show more, the ticks with no world), shows one, and is never taken out of the list
local FACE = {}

function FACE.head(tree)
    local hb = new("/Script/UMG.HorizontalBox", tree)
    local f = { root = hb, pad = M(8, 9, 10, 6), vis = 0 }
    f.arrow = text(tree, "+", 14, COL.accent, true)      -- + closed, – open: Roboto has no ▸ ▾
    hadd(hb, sized(tree, f.arrow, 18), nil)
    f.label = text(tree, "", 13, COL.accent, true)
    hadd(hb, f.label, M(4, 0, 0, 0), true)
    f.count = text(tree, "", 12, COL.muted)
    hadd(hb, f.count, M(8, 0, 0, 0))
    return f
end

function FACE.hint(tree)
    local f = { pad = M(14, 2, 10, 8), vis = 3 }
    f.root = wrapped(text(tree, "", 13, COL.dim))
    return f
end

function FACE.more(tree)
    local f = { pad = M(40, 7, 10, 9), vis = 3 }
    f.root = text(tree, "", 14, COL.accent, true)
    return f
end

function FACE.shared(tree)
    local f = { pad = M(14, 7, 10, 9), vis = 3 }
    f.root = wrapped(text(tree, "", 14, COL.accent, true))
    return f
end

-- a place: [tick] name (wraps), what's in it under that  ·  area, depth on the right, and under it how far it is from you. Across the
-- foot, the whole width: how hot it is there (in the name's column it took seven lines, 12-13)
function FACE.place(tree)
    local hb = new("/Script/UMG.HorizontalBox", tree)
    local f = { root = new("/Script/UMG.VerticalBox", tree), pad = M(10, 6, 10, 6), vis = 0 }
    vadd(f.root, hb)
    f.note = wrapped(text(tree, "", 11, COL.accent))
    vadd(f.root, f.note, M(30, 1, 0, 0))
    f.dot = sized(tree, text(tree, "●", 12, COL.orange), 22)
    hadd(hb, f.dot, M(0, 0, 8, 0))
    f.tick = box(tree, COL.field, M(0, 0), 4)
    f.mark = text(tree, "", 15, COL.accent, true)
    pcall(function() f.tick:SetHorizontalAlignment(2); f.tick:SetVerticalAlignment(2) end)
    f.tick:SetContent(f.mark)
    pcall(function() f.tick:SetVisibility(0) end)
    f.tickBox = sized(tree, f.tick, 22, 22)
    hadd(hb, f.tickBox, M(0, 0, 8, 0))
    local left = new("/Script/UMG.VerticalBox", tree)
    f.name = wrapped(text(tree, "", 16, COL.text))
    vadd(left, f.name)
    f.holds = wrapped(text(tree, "", 11, COL.dim))
    vadd(left, f.holds)
    hadd(hb, left, nil, true)                      -- the name takes what the labels leave, and wraps in it
    local right = new("/Script/UMG.VerticalBox", tree)
    f.where = text(tree, "", 12, COL.muted)
    vadd(right, f.where)
    f.far = text(tree, "", 11, COL.dim)
    vadd(right, f.far)
    hadd(hb, right, M(10, 0, 0, 0))
    f.del = box(tree, COL.clear, M(7, 0), 4)
    f.del:SetContent(text(tree, "×", 17, COL.dim, true))
    hadd(hb, f.del, M(6, 0, 0, 0))
    return f
end

local function slotAt(i)
    local pool = S.ui.pool
    if not pool[i] then
        local w = box(S.ui.tree, COL.clear, M(0, 0), 6)
        local body = new("/Script/UMG.VerticalBox", S.ui.tree)
        w:SetContent(body)
        S.ui.list:AddChild(w)
        pool[i] = { w = w, body = body, faces = {}, painted = COL.clear }
    end
    return pool[i]
end

-- nothing is sent to the engine that it already shows: a keystroke that keeps a row keeps its text
local function show(o, w, v) if o.shown ~= v then w:SetVisibility(v); o.shown = v end end
local function put(f, k, s, colour)
    f.had = f.had or {}
    if f.had[k] ~= s or (colour and f.had[k .. "#"] ~= colour) then
        setText(f[k], s, colour)
        f.had[k], f.had[k .. "#"] = s, colour or f.had[k .. "#"]
    end
end

local function faceOf(sl, kind)
    local f = sl.faces[kind]
    if sl.kind ~= kind then
        if sl.kind then show(sl.faces[sl.kind], sl.faces[sl.kind].root, 1) end
        if not f then
            f = FACE[kind](S.ui.tree)
            vadd(sl.body, f.root, f.pad)
            sl.faces[kind] = f
        end
        show(f, f.root, f.vis)
        sl.kind = kind
    end
    return f
end

local function bind(sl, r)
    if r.head then
        local f = faceOf(sl, "head")
        put(f, "arrow", r.open and "–" or "+")
        put(f, "label", string.upper(r.sec.label))
        put(f, "count", r.count)
    elseif r.hint then
        put(faceOf(sl, "hint"), "root", r.hint)
    elseif r.more then
        put(faceOf(sl, "more"), "root", string.format("Show %d more  ·  %d left", math.min(PAGE, r.more), r.more))
    elseif r.shared then
        put(faceOf(sl, "shared"), "root", (r.shared == 1 and "1 tick" or (r.shared .. " ticks")) .. " from a world that had no name yet. Put " .. (r.shared == 1 and "it" or "them") .. " here")
    else
        local f, p, mine = faceOf(sl, "place"), r.p, r.sec.mine == true
        if f.mine ~= mine then
            f.dot:SetVisibility(mine and 0 or 1)
            f.tickBox:SetVisibility(mine and 1 or 0)
            f.del:SetVisibility(mine and 0 or 1)
            f.mine = mine
        end
        put(f, "name", r.e.shown)
        local under, note, z = p.c, noteOf(p), mouthOf(p) and p.pz or p.z      -- the depth is the thing's own where you land short of it
        if f.holding ~= (under ~= nil) then f.holding = under ~= nil; f.holds:SetVisibility(f.holding and 3 or 1) end
        if under then put(f, "holds", under) end
        if f.noting ~= (note ~= nil) then f.noting = note ~= nil; f.note:SetVisibility(f.noting and 3 or 1) end
        if note then put(f, "note", note) end
        put(f, "where", ((p.a and p.a ~= "") and (p.a .. " · ") or "") .. depthOf(z), -z / 100 >= 200 and COL.deep or COL.muted)
        put(f, "far", S.here and farText(math.sqrt(r.e.d) / 100) or "")
        -- found places MOVE to the Found drawer; never dimmed or struck through (the GamesOMG panel standard)
        if not mine then put(f, "mark", S.ticks[r.e.id] and "✓" or "") end
        if mine then r.del = f.del else r.tick = f.tick end
    end
    show(sl, sl.w, r.hint and 3 or 0)
    r.w, r.slot = sl.w, sl
end

local HEAD_H = 40.0                     -- a heading's height and a bit: what stays in sight above the picked row
local PANEL_W, SHUT = 480, 540          -- width; the slot's x when slid out of sight (alignment = its right edge)
-- F7 closes just the panel. Esc closes it too, but the game also takes Esc and opens its pause menu (seen 12-02)
local UI_HINT = "Enter go  ·  ↑ ↓ pick  ·  ← → fold  ·  " .. SET.PanelKey .. " close"

local function buildPanel(pc)
    local w = makeHost(pc)
    local tree = w.WidgetTree
    local canvas = new("/Script/UMG.CanvasPanel", tree)
    tree.RootWidget = canvas

    -- the right edge, full height, slid in from the side (the Planet Crafter panel's place and feel)
    local panel = box(tree, COL.panel, M(20, 18, 20, 14), 14)
    local slot = canvas:AddChildToCanvas(panel)
    slot:SetAnchors({ Minimum = { X = 1, Y = 0 }, Maximum = { X = 1, Y = 1 } })
    slot:SetAlignment({ X = 1, Y = 0 })
    slot:SetOffsets({ Left = SHUT, Top = 40, Right = PANEL_W, Bottom = 40 })
    local vb = new("/Script/UMG.VerticalBox", tree)
    panel:SetContent(vb)

    local top = new("/Script/UMG.HorizontalBox", tree)
    vadd(vb, top, M(0, 0, 0, 2))
    local mark = box(tree, COL.orange, M(9, 2), 6)
    mark:SetContent(text(tree, "G", 18, lin(0x111111), true))
    hadd(top, mark, M(0, 0, 10, 0))
    hadd(top, text(tree, "GamesOMG Teleport", 21, COL.text, true), nil, true)
    hadd(top, text(tree, SET.PanelKey .. " close", 12, COL.dim), M(10, 0, 0, 0))
    vadd(vb, text(tree, "Pick a place. Go there. Get back.", 14, COL.muted), M(0, 0, 0, 12))

    local field = box(tree, COL.field, M(14, 10), 8)
    vadd(vb, field, M(0, 0, 0, 8))
    local edit = new("/Script/UMG.EditableText", tree)
    pcall(function()
        local st = edit.WidgetStyle
        local font = findFont()
        if font then st.Font.FontObject = font end
        st.Font.Size = 17
        st.ColorAndOpacity = { SpecifiedColor = COL.text, ColorUseRule = 0 }
    end)
    pcall(function() edit.ClearKeyboardFocusOnCommit = false end)
    pcall(function() edit.RevertTextOnEscape = false end)
    edit:SetHintText(FText("Paste a /tp line, or type a place"))
    field:SetContent(edit)

    local btns = new("/Script/UMG.HorizontalBox", tree)
    vadd(vb, btns, M(0, 0, 0, 6))
    local saveBtn = box(tree, COL.btn, M(14, 7), 6)
    saveBtn:SetContent(text(tree, "Save here", 14, COL.text, true))
    pcall(function() saveBtn:SetVisibility(0) end)
    hadd(btns, saveBtn, M(0, 0, 8, 0))
    local backBtn = box(tree, COL.btn, M(14, 7), 6)
    local backText = text(tree, SET.BackKey .. "  Back", 14, COL.text, true)
    backBtn:SetContent(backText)
    pcall(function() backBtn:SetVisibility(0) end)
    hadd(btns, backBtn)

    local status = wrapped(text(tree, UI_HINT, 12, COL.dim))
    vadd(vb, status, M(2, 2, 0, 6))

    -- after a death, on top of the list until you've been back
    local deathBtn = box(tree, COL.btn, M(14, 8), 6)
    local db = new("/Script/UMG.VerticalBox", tree)
    deathBtn:SetContent(db)
    vadd(db, text(tree, SET.BackKey .. "  Back to where you died", 14, COL.accent, true))
    local deathNote = wrapped(text(tree, "", 11, COL.accent))
    vadd(db, deathNote, M(0, 2, 0, 0))
    vadd(vb, deathBtn, M(0, 0, 0, 8))
    pcall(function() deathBtn:SetVisibility(1) end)

    local list = new("/Script/UMG.ScrollBox", tree)
    vadd(vb, list, M(0, 0, 0, 8), true)
    vadd(vb, wrapped(text(tree, "Copy Teleport on any pin at\ngamesomg.com/subnautica-2-map", 12, COL.dim)), M(2, 0, 0, 0))
    return { w = w, tree = tree, slot = slot, edit = edit, status = status, list = list, saveBtn = saveBtn, backBtn = backBtn, btnC = {},
             backText = backText, deathBtn = deathBtn, deathNote = deathNote,
             pool = {} }
end

local function buildToast(pc)
    local w = makeHost(pc)
    local tree = w.WidgetTree
    local canvas = new("/Script/UMG.CanvasPanel", tree)
    tree.RootWidget = canvas
    local b = box(tree, COL.panel, M(18, 10), 10)
    centre(canvas, b, nil, nil, 0.0, 178)          -- under the game's compass and depth, over its key prompts
    local hb = new("/Script/UMG.HorizontalBox", tree)
    b:SetContent(hb)
    local mark = box(tree, COL.orange, M(7, 0), 5)
    mark:SetContent(text(tree, "G", 14, lin(0x111111), true))
    hadd(hb, mark, M(0, 0, 10, 0))
    local t = text(tree, "", 17, COL.text)
    hadd(hb, t)
    pcall(function() w:SetVisibility(3) end)
    return { w = w, t = t }
end

-- ── toast: one line at the top of the screen for a few seconds ──────────────────────────────────────────────────────
local function toast(msg, colour, secs)
    log(msg)
    local pc = UEHelpers.GetPlayerController()
    if not (pc and pc:IsValid()) then return end
    if S.toast == false then return end
    if not (S.toast and alive(S.toast.w) and alive(S.toast.t)) then
        local ok, t = pcall(buildToast, pc)
        if not ok then log("toast UI failed: " .. tostring(t)); S.toast = false; return end
        S.toast = t
    end
    setText(S.toast.t, msg, colour or COL.text)
    if not S.toast.w:IsInViewport() then S.toast.w:AddToViewport(1000) end
    S.toast.w:SetVisibility(3)
    S.toastLeft = math.floor((secs or 3.5) * 10)
end

-- ── where you died, in words: how deep, how far, how hot. The button and the line say it the way a row does ────────────
local DEEP = 200                                       -- metres: from here a trip says to watch your air
local function deathNote(d)
    local s = depthOf(d.z) .. (S.here and ("  ·  " .. farText(math.sqrt(distTo(d)) / 100)) or "")
    if -d.z / 100 >= DEEP then s = s .. ": watch your air" end
    if d.heat then s = s .. "\n" .. (d.heat > TOP and string.format("%d °C water, too hot even with %s", d.heat, NEED) or hotRow(d.heat)) end
    return s
end
local function deathLine(d)
    local s = "Press " .. SET.BackKey .. " to go back to where you died."
    local more = {}
    if -d.z / 100 >= DEEP then more[1] = "It's " .. depthOf(d.z) .. ": watch your air." end
    if d.heat then more[#more + 1] = hotHere(d.heat, "there") end
    return s .. (more[1] and ("\n" .. table.concat(more, " ")) or "")
end
-- what the key does next, at the end of a line about a trip: while a death waits it goes there first
local function keyWords(usual) return SET.BackKey .. ((S.auth and S.death) and " goes to where you died first." or usual) end
-- the button is there while there is a death to go back to; until then the Back key goes there first, so Back loses its key's name
local function showDeath()
    if not S.ui then return end
    local d = S.auth and S.death or nil
    if d then setText(S.ui.deathNote, deathNote(d)) end
    S.ui.deathBtn:SetVisibility(d and 0 or 1)
    setText(S.ui.backText, d and "Back" or (SET.BackKey .. "  Back"))
end

-- ── the list: what shows, selection, hover ──────────────────────────────────────────────────────────────────────────
local function paint()
    for i, r in ipairs(S.vis) do
        local c = (i == S.sel) and COL.sel or (i == S.hover and COL.hover or COL.clear)
        if r.slot.painted ~= c then r.w:SetBrushColor(c); r.slot.painted = c end
    end
end

-- draw the list for the text in the box. A new text starts on first pages and picks its target; keep = same text, stay on
-- the row you are on (a tick, a fold, Show more)
local function refresh(q, keep)
    q = cleanQuery(q)
    if q ~= S.query then
        S.query, keep = q, false
        firstPages()
    end
    local rows, target, filt = plan(q)
    for i, r in ipairs(rows) do bind(slotAt(i), r) end
    for i = #rows + 1, #S.ui.pool do show(S.ui.pool[i], S.ui.pool[i].w, 1) end
    S.vis, S.filt = rows, filt
    if S.hover and S.hover > #rows then S.hover = nil end
    S.sel = keep and math.min(S.sel, #rows) or target
    paint()
    if filt and not keep and S.sel > 0 then
        pcall(function() S.ui.list:ScrollWidgetIntoView(S.vis[S.sel].w, false, 0, HEAD_H) end)
    end
end

local function status(msg, colour)
    if not S.ui then return end
    setText(S.ui.status, msg or UI_HINT, colour or COL.dim)
end

-- ── /tp lines ───────────────────────────────────────────────────────────────────────────────────────────────────────
local function parseTp(s)
    s = (s or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local body = s:match("^/?[Tt][Pp]%s+(.+)$")
    if not body then return nil end
    local n = {}
    for t in body:gmatch("[^%s,]+") do
        local v = tonumber((t:gsub("^[XxYyZz]:", "")))
        if not v and t:match("^[XxYyZz]:$") then v = false end
        if v == nil then return nil, "That line has something that isn't a number in it." end
        if v then n[#n + 1] = v end
    end
    if #n < 3 or #n > 4 then return nil, "A /tp line is three numbers (and an optional facing): /tp X Y Z" end
    if not inSea(n[1], n[2], n[3]) then
        return nil, "Those numbers are outside the sea. Copy the line again from the map."
    end
    return { x = n[1], y = n[2], z = n[3], yaw = n[4] }
end

-- headings that don't name a spot: "Near Stool" says nothing
local SMALL = { base = true, decor = true, supplies = true, materials = true }

local function nearestName(x, y, z, radius)
    local best, d2 = nil, (radius or 3000) ^ 2
    for _, p in ipairs(PLACES.places or {}) do
        if not SMALL[p.g] then
            local d = (p.x - x) ^ 2 + (p.y - y) ^ 2 + (p.z - z) ^ 2
            if d < d2 then best, d2 = p, d end
        end
    end
    if not best then return nil end
    local M = mouthOf(best)
    return M and M.n or nameOf(best)
end

-- the place that lands exactly there, if it lands at a mouth
local function mouthAt(x, y, z)
    for _, p in ipairs(PLACES.places or {}) do
        if p.m and math.abs(p.x - x) <= 1 and math.abs(p.y - y) <= 1 and math.abs(p.z - z) <= 1 then return mouthOf(p) end
    end
    return nil
end

-- how hot the water is where a pasted line lands, when it is a landing of ours: nil = not past 50, or not one we know
local function heatAt(x, y, z)
    for _, p in ipairs(PLACES.places or {}) do
        if p.h and math.abs(p.x - x) <= 1 and math.abs(p.y - y) <= 1 and math.abs(p.z - z) <= 1 then return p.h end
    end
    return nil
end

-- what a pasted line points at: the place that lands exactly there. Several things can share one landing: then the one that
-- names a spot, and if that still leaves two names, none
local function nameAt(x, y, z)
    local M = mouthAt(x, y, z)
    if M then return M.n end                       -- many things share it, and it is beside none of them
    local big, small = {}, {}
    for _, p in ipairs(PLACES.places or {}) do
        if math.abs(p.x - x) <= 1 and math.abs(p.y - y) <= 1 and math.abs(p.z - z) <= 1 then
            (SMALL[p.g] and small or big)[nameOf(p)] = true
        end
    end
    local function only(t) local n = next(t); return n and next(t, n) == nil and n or nil end
    if next(big) then return only(big) end
    if next(small) then return only(small) end
    return nearestName(x, y, z)
end

-- ── open / close: slides in from the right; hidden, never removed (off screen the engine frees it) ─────────────────
S.anim, S.slideX = nil, SHUT
local function slideTo(target, after)
    S.anim = { from = S.slideX or SHUT, to = target, t = 0, n = 9, after = after }
end

local DOWN = "Not while you're down."
-- the input our panel took, back to the game. While a window of the game's is up it is owed (S.owe), and tick() pays it the moment that window is
-- gone: at once, the window would lose its cursor; never, and you couldn't move any more (both seen 12-13)
local function gameInput(pc)
    S.owe = nil
    pcall(function() wbl():SetInputMode_GameOnly(pc, false) end)
    pcall(function() pc.bShowMouseCursor = S.prevCursor end)
end

local function closePanel()
    if not S.open then return end
    S.open = false
    local pc = UEHelpers.GetPlayerController()
    if pc and pc:IsValid() then
        if isPaused(pc) then S.owe = true else gameInput(pc) end     -- (Esc: the pause menu is up by now, and the cursor is its)
    end
    slideTo(SHUT, function() pcall(function() S.ui.w:SetVisibility(1) end) end)
end

local function openPanel()
    local pc, p = pawnOf()
    if not p then toast("Load into a game first.", COL.bad); return end
    if S.low or (S.dead and S.dead.up == 0) then toast(DOWN, COL.muted); return end
    if gameWindow(pc) then toast("Close the game's menu first, then press " .. SET.PanelKey .. ".", COL.muted); return end
    useWorld()
    if S.ui and not (alive(S.ui.w) and alive(S.ui.edit) and alive(S.ui.list) and alive(S.ui.slot)) then S.ui = nil end
    local fresh = S.ui == nil
    local ok, err = pcall(function()
        if fresh then S.ui, S.slideX = buildPanel(pc), SHUT end
        local here = nil
        pcall(function() here = p:K2_GetActorLocation() end)
        measure(here)
        firstPages()
        S.hover = nil
        refresh("")
        showDeath()
    end)
    if not ok then
        log("panel UI failed: " .. tostring(err))
        S.ui = nil
        toast("The panel couldn't open on this game build: see the mod's log.", COL.bad, 6)
        return
    end
    S.prevCursor = false
    if not S.ui.w:IsInViewport() then S.ui.w:AddToViewport(900) end
    S.ui.w:SetVisibility(4)                            -- SelfHitTestInvisible: its rows take the mouse
    S.open = true
    S.ui.edit:SetText(FText(""))
    S.lastText, S.refocusBox = "", 0
    pcall(function() S.ui.list:ScrollToStart() end)
    status()
    slideTo(-18)
    pcall(function() wbl():SetInputMode_UIOnlyEx(pc, S.ui.edit, 0, false) end)
    pcall(function() pc.bShowMouseCursor = true end)
    pcall(function() S.ui.edit:SetKeyboardFocus() end)
end

-- ── the teleport ────────────────────────────────────────────────────────────────────────────────────────────────────
local function hereOf(pc, p)
    local l = p:K2_GetActorLocation()
    local yaw = 0
    pcall(function() yaw = pc:GetControlRotation().Yaw end)
    -- still where the last trip landed (within 5 m): Back can say where that was
    local n = nil
    local L = S.lastDest
    if L and (L.x - l.X) ^ 2 + (L.y - l.Y) ^ 2 + (L.z - l.Z) ^ 2 < 500 * 500 then n = L.n end
    return { x = l.X, y = l.Y, z = l.Z, yaw = yaw, n = n }
end

local function move(pc, p, x, y, z, yaw)
    local loc = v3(x, y, z)
    local rot = { Pitch = 0.0, Yaw = (yaw or 0) + 0.0, Roll = 0.0 }
    local ok, ret = pcall(function() return p:K2_TeleportTo(loc, rot) end)
    if not ok or ret == false then
        log("K2_TeleportTo " .. (ok and "returned false (the spot is blocked)" or ("failed: " .. tostring(ret))))
        if ok then return false, "blocked" end
        ok, ret = pcall(function() return p:K2_SetActorLocation(loc, false, {}, true) end)
    end
    if ok and ret ~= false and yaw then
        pcall(function() pc:SetControlRotation(rot) end)
    end
    return ok and ret ~= false, ret
end

-- the way back to a death has more than one spot (dest.alts): the next one, for when a spot is blocked or doesn't hold
local function nextSpot(dest)
    local s = table.remove(dest.alts or {}, 1)
    if s then s.n, s.death, s.alts = dest.n, dest.death, dest.alts end
    return s
end
local function moveTo(pc, p, dest)
    local ok, why = move(pc, p, dest.x, dest.y, dest.z, dest.yaw)
    while not ok and why == "blocked" do
        local other = nextSpot(dest)
        if not other then break end
        dest = other
        ok, why = move(pc, p, dest.x, dest.y, dest.z, dest.yaw)
    end
    return ok, why, dest
end

local function teleport(dest, isBack)
    local pc, p = pawnOf()
    if not p then toast("Load into a game first.", COL.bad); return false end
    if S.low or (S.dead and S.dead.up == 0) then toast(DOWN, COL.muted); return false end
    if gameWindow(pc) then toast("Close the game's window first.", COL.muted); return false end
    local v = vehicleOf(p)
    if v then
        toast("Get out of " .. vehicleName(v) .. " first." .. ((dest.death or S.death) and "" or (" " .. SET.BackKey .. " brings you back to it afterwards.")), COL.bad, 5)
        return false
    end
    if not isA(p, PLAYER) and clsAny(PLAYER) then toast("Swimming only: get out of whatever you're in first.", COL.bad); return false end
    if heldBy(p) then toast("Something has hold of you. Stand up, or get free, first.", COL.bad, 5); return false end
    local auth = true
    pcall(function() auth = p:HasAuthority() end)
    if not auth then toast("In co-op only the host can teleport (the host's game decides where everyone is).", COL.bad, 5); return false end
    if S.pending then toast("Still arriving. One second.", COL.muted); return false end
    local from = hereOf(pc, p)
    local ok, why
    ok, why, dest = moveTo(pc, p, dest)
    if not ok then
        log("teleport refused: " .. tostring(why))
        toast(why == "blocked" and "Something solid is in that spot, so you stayed put." or "The game refused that teleport.", COL.bad)
        return false
    end
    local at = p:K2_GetActorLocation()
    S.pending = { dest = dest, from = from, prevBack = S.back, t = 0, pawn = p:GetFullName(), isBack = isBack,
                  last = { x = at.X, y = at.Y, z = at.Z } }
    -- going back to a death leaves the spot Back has alone. With none yet, it is where you came back to life
    if not (dest.death and S.back) then S.back = from end
    log(string.format("teleport to %s (%.0f %.0f %.0f), arrived at (%.0f %.0f %.0f), from (%.0f %.0f %.0f)", dest.n or "?",
        dest.x, dest.y, dest.z, at.X, at.Y, at.Z, from.x, from.y, from.z))
    local M = dest.mouth
    toast(isBack and "Going back…" or ("Going to " .. (M and M.n or dest.n or "the spot you copied") .. "…"), COL.text, 30)
    return true
end

local function goBack()
    if S.open then closePanel() end
    if not S.back then toast("Nowhere to go back to yet. Teleport somewhere first.", COL.muted); return end
    local b = S.back
    teleport({ x = b.x, y = b.y, z = b.z, yaw = b.yaw, n = b.n }, true)
end

-- back to where you died. False when there is no death to go back to
local function goToDeath()
    local d = S.auth and S.death or nil
    if not d then return false end
    if S.open then closePanel() end
    local alts = {}
    for _, g in ipairs(d.go) do alts[#alts + 1] = { x = g.x, y = g.y, z = g.z, yaw = g.yaw, floor = g.floor, heat = g.heat, how = g.how } end
    teleport(nextSpot({ n = "where you died", death = d, alts = alts }))
    return true
end

local function refocus(pc)
    if S.open or gameWindow(pc) then return end         -- opened since you left
    pcall(function() wbl():SetInputMode_GameOnly(pc, false) end)
end

-- the landing guard, every tick (100 ms) for 3 s after a teleport. Swimming, you can move 1 m a tick at most, so a jump
-- of 5 m in one tick is the game moving you: its stuck rescue ("CMC stuck detected. Teleporting back to the last valid
-- location") or its push out of something solid. Either means the spot didn't hold: back where you were.
local GUARD_TICKS, JUMP = 30, 500
local FLOOR_TICKS = 60                                 -- how long it holds you over a floor that hasn't loaded yet
local arrived                                          -- what it says when you are back where you died (below, with the rest of it)
local function watch()
    local P = S.pending
    if not P then return end
    local pc, p = pawnOf()
    if p and isPaused(p) then return end                -- the pause menu: nothing moves, so there is nothing to judge until the world runs again
    P.t = P.t + 1
    if not p or p:GetFullName() ~= P.pawn then
        -- another world, or another body: nothing to judge. (A death mid-trip ends it too: lifeTick drops the trip before this runs, because
        -- the same body is moved to the respawn, and that is no landing that failed)
        S.pending = nil
        return
    end
    local l = p:K2_GetActorLocation()
    local failed = false
    if P.dest.floor and not P.ground then
        -- a death in a base or on land: its floor is there only once the area has loaded. Until then you are held where you will stand
        local d = P.dest
        if solid(p, d, { x = d.x, y = d.y, z = d.z - 300 }) ~= false then
            P.ground = true
        elseif P.t <= FLOOR_TICKS then
            pcall(function() p:K2_SetActorLocation(v3(d.x, d.y, d.z), false, {}, true) end)
            P.last = { x = d.x, y = d.y, z = d.z }
            return
        else failed = true end
        P.t = 1
    end
    local step = math.sqrt((l.X - P.last.x) ^ 2 + (l.Y - P.last.y) ^ 2 + (l.Z - P.last.z) ^ 2)
    P.last = { x = l.X, y = l.Y, z = l.Z }
    if step > JUMP or failed then
        log(string.format("landing failed: %s (you are at %.0f %.0f %.0f)", failed and "no floor there" or string.format("the game moved you %.0f cm in one tick", step), l.X, l.Y, l.Z))
        local other = nextSpot(P.dest)
        if other then
            local ok, _, dest = moveTo(pc, p, other)
            if ok then
                local at = p:K2_GetActorLocation()
                log(string.format("the next spot: %.0f %.0f %.0f (%s)", dest.x, dest.y, dest.z, tostring(dest.how)))
                P.dest, P.t, P.ground, P.last = dest, 0, nil, { x = at.X, y = at.Y, z = at.Z }
                return
            end
        end
        S.pending = nil
        local f = P.from
        move(pc, p, f.x, f.y, f.z, f.yaw)
        S.back = P.prevBack
        refocus(pc)
        toast(P.dest.death and "No spot near where you died held, so you're back where you were." or "That spot didn't hold, so you're back where you were.", COL.bad, 5)
        return
    end
    if P.t == 2 then refocus(pc) end
    if P.t >= GUARD_TICKS then
        S.pending = nil
        if P.dest.death then arrived(p, P.dest, { x = l.X, y = l.Y, z = l.Z }); return end
        local M, H = P.dest.mouth, P.dest.hot
        S.lastDest = { x = l.X, y = l.Y, z = l.Z, n = M and M.n or P.dest.n }
        if P.isBack then
            toast((P.dest.n and ("Back at " .. P.dest.n) or "Back where you were") .. ".  " .. keyWords(" swaps again."), COL.good, 4)
        elseif M then
            -- not beside the thing: where it is from here, and what the water does, before the first stroke
            local far = P.dest.far
            toast("You're at " .. M.n .. "." .. (far and (" " .. P.dest.n .. ": " .. wayText(far) .. ", " .. thereText(far) .. ".") or "") .. "\n"
                .. (H and (hotHere(H) .. "  ") or "") .. keyWords(" takes you back."), COL.accent, 12)
        elseif H then
            toast("You're at " .. (P.dest.n or "the spot you copied") .. ".  " .. keyWords(" takes you back.") .. "\n" .. hotHere(H), COL.accent, 8)
        else
            local d = -l.Z / 100
            local where = "You're at " .. (P.dest.n or "the spot you copied")
            if d >= DEEP then
                toast(where .. ", " .. depthOf(l.Z) .. ": watch your air.  " .. keyWords(" takes you back."), COL.deep, 6)
            else
                toast(where .. ".  " .. keyWords(" takes you back."), COL.good, 4)
            end
        end
    end
end

-- ── seeing a death ──────────────────────────────────────────────────────────────────────────────────────────────────
-- Only the host's own death: a guest can't be teleported, so for a guest nothing here runs. Two things say it, both read every tick:
--   · the character's RespawnComponent.RespawnData, which the game fills in when it sends you to a respawn: where you died and why.
--     Its "unstuck" button goes the same road with RespawnReason.Unstuck: that is no death
--   · health gone (HealthSetComponent), then the body moved far in one tick, or a new body: for a build that keeps the first to itself
-- Being down and up again, by yourself or with help, is neither. The game keeps the same body through a death and moves it.
-- Every name here can change with a game update: each read is on its own, and one that fails is a thing not known, never an error
local function spotOf(v)                                -- an engine vector, or nil when it isn't one or is all zeros (= never set)
    local ok, x, y, z = pcall(function() return v.X, v.Y, v.Z end)
    if not ok or type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" or (x == 0 and y == 0 and z == 0) then return nil end
    return { x = x, y = y, z = z }
end
local function whereIs(o) return spotOf(o:K2_GetActorLocation()) or { x = 0, y = 0, z = 0 } end
local function apart(a, b) return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 + (a.z - b.z) ^ 2) end

local function healthLeft(p)                            -- true, false (down, or dead), nil = not known
    local ok, v = pcall(function()
        local h = p.HealthSetComponent
        if alive(h) then return h:IsAlive() end
    end)
    if ok and type(v) == "boolean" then return v end
    return nil
end

local function respawnOf(p, all)                         -- where you died; with `all`, also why and where you wake up
    local ok, d = pcall(function()
        local c = p.RespawnComponent
        if alive(c) then return c.RespawnData end
    end)
    if not ok or d == nil then return nil end
    local R = {}
    local function tag(k) local fine, t = pcall(function() return d[k].TagName:ToString() end); return fine and type(t) == "string" and t or nil end
    pcall(function() R.at = spotOf(d.DeathLocation) end)
    if not all then return R end
    pcall(function() R.to = spotOf(d.RespawnLocation) end)
    R.why, R.by = tag("RespawnReason"), tag("DeathReason")
    return R
end

-- the water round you, the game's own gauge. It works the number out when you move, so it is read while you swim, not after
local GAUGES = { "TemperatureTrackerComponent", "TemperatureRegionTracker" }
local function waterOf(p)
    for _, k in ipairs(GAUGES) do
        local ok, v = pcall(function() local c = p[k]; if alive(c) then return c:GetTemperature() end end)
        if ok and type(v) == "number" then return v end
    end
    return nil
end

-- the box the game leaves your things in, the nearest one within reach. Another player's is not yours. It walks every object the game
-- has, so it is asked a few times round a death and once when you are back, never in play
local BOXES, BOX_REACH = { "SN2PlayerDeathbox", "BP_PlayerDied_Blackbox_Proto_C" }, 5000
local function thingsNear(p, at)
    local best, reach, mine = nil, BOX_REACH, nil
    pcall(function() mine = p.PlayerState:GetFullName() end)
    for _, kind in ipairs(BOXES) do
        local ok, all = pcall(FindAllOf, kind)
        for _, o in ipairs(ok and type(all) == "table" and all or {}) do
            pcall(function()
                if not alive(o) then return end
                local whose
                pcall(function() if alive(o.OwningPlayerState) then whose = o.OwningPlayerState:GetFullName() end end)
                if whose and mine and whose ~= mine then return end
                local l = spotOf(o:K2_GetActorLocation())
                if l and apart(l, at) < reach then best, reach = l, apart(l, at) end
            end)
        end
        if best then return best end
    end
    return nil
end

-- Where the mod puts you for things at `a`: up to four spots, the first that holds is it.
--   way    a place you were yourself on your way there, 2.5 to 12 m off, with nothing solid between it and the things
--   round  open water (or a floor with room to stand) 3 or 4.5 m from them, when you never moved there yourself
--   back   the nearest place you were, however far
--   list   the nearest landing of the list, always a place a swimmer fits. Of these two the nearer one goes first
-- Worked out while you lie there, because only then is the sea round it loaded
local NEAR, FAR = 250, 1200
local function spotsFor(p, a, trail, swam, heat)
    local out = {}
    local function add(s, how)
        for _, o in ipairs(out) do if apart(o, s) < 300 then return end end
        local warm = s.water                           -- a place you were: what it was there. The list knows its own (h); round the things, theirs
        if how == "list" then warm = s.h elseif how == "round" or (how == "way" and not warm) then warm = heat end
        out[#out + 1] = { x = s.x, y = s.y, z = s.z, floor = s.floor or false, how = how, heat = hotOf(warm),
                          yaw = math.deg(math.atan(a.y - s.y, a.x - s.x)) }
    end
    -- the trace stops half a metre short of the things: their own box is no wall
    local function short(s) local k = math.max(0, 1 - 50 / math.max(1, apart(s, a))); return { x = s.x + (a.x - s.x) * k, y = s.y + (a.y - s.y) * k, z = s.z + (a.z - s.z) * k } end
    for i = #trail, 1, -1 do
        local t = trail[i]
        local d = apart(t, a)
        if d >= NEAR and d <= FAR and solid(p, t, short(t)) ~= true then add(t, "way") end
        if #out == 2 then break end
    end
    if #out == 0 then
        local function clear(s, x, y, z) return solid(p, s, { x = x, y = y, z = z }) == false end
        for _, r in ipairs({ 300, 450 }) do
            for deg = 0, 315, 45 do
                local cx, cy = math.cos(math.rad(deg)), math.sin(math.rad(deg))
                local s = { x = a.x + r * cx, y = a.y + r * cy, z = a.z }
                if #out == 0 and clear({ x = a.x + 50 * cx, y = a.y + 50 * cy, z = a.z }, a.x + (r + 60) * cx, a.y + (r + 60) * cy, a.z) then
                    if swam then
                        if clear(s, s.x, s.y, s.z + 100) and clear(s, s.x, s.y, s.z - 100) then add(s, "round") end
                    else
                        local hit, where = solid(p, s, { x = s.x, y = s.y, z = s.z - 300 })
                        local ok, z, up = pcall(function() return where.ImpactPoint.Z, where.ImpactNormal.Z end)
                        if hit and ok and type(z) == "number" and up >= 0.75 and clear({ x = s.x, y = s.y, z = z + 10 }, s.x, s.y, z + 190) then
                            add({ x = s.x, y = s.y, z = z + 95, floor = true }, "round")
                        end
                    end
                end
            end
        end
    end
    local function nearest(L, least)
        local best, d2 = nil, math.huge
        for _, q in ipairs(L) do local d = apart(q, a); if d >= least and d < d2 then best, d2 = q, d end end
        return best
    end
    local t, q = nearest(trail, NEAR), nearest(PLACES.places or {}, NEAR)
    if t and not (q and apart(q, a) < apart(t, a)) then add(t, "back"); t = nil end
    if q then add(q, "list") end
    if t then add(t, "back") end
    return out
end

local function dropTrip()                               -- the trip you were on ends where you went down, and its "Going to" goes with it
    if not S.pending then return end
    S.pending = nil
    S.toastLeft = math.min(S.toastLeft, 1)
    log("you went down on the way: that landing is not judged")
end

-- what is known about the death so far, into the save's file. Done at once, so quitting on the respawn screen loses nothing, and again
-- when the box turns up
local function noteDeath(p)
    local D = S.dead
    local a = D.box or D.at
    local go = spotsFor(p, a, D.trail, D.swam, D.heat)
    if not go[1] then log("death: nowhere to put you near it"); keepDeath(nil); return end
    keepDeath({ x = D.at.x, y = D.at.y, z = D.at.z, box = D.box and { x = a.x, y = a.y, z = a.z } or nil, heat = D.heat, go = go, body = S.meName })
    log(string.format("death: you go back to %.0f %.0f %.0f (%s), %.0f cm from %s; %d more to try", go[1].x, go[1].y, go[1].z, go[1].how,
        apart(go[1], a), D.box and "your things" or "where you died", #go - 1))
end

local function say(v) return v and string.format("%.0f %.0f %.0f", v.x, v.y, v.z) or "not read" end
local function boxWords(D) return string.format("death: your things are in a box at %s, %.0f cm from where you died", say(D.box), apart(D.box, D.at)) end
local function died(p, R, told)
    dropTrip()
    local shut = S.open
    if shut then                                        -- the respawn screen has the keyboard by now: only take the panel away
        S.open = false
        slideTo(SHUT, function() pcall(function() S.ui.w:SetVisibility(1) end) end)
    end
    local last = S.dead and S.dead.last or S.low and S.low.last or S.at or whereIs(p)
    local at, from = R.at, "the game's own record"
    if not at then at, from = last, "where you last were"
    elseif apart(at, last) > 10000 then
        log("death: the game's record is " .. math.floor(apart(at, last) / 100) .. " m from where you last were, so it isn't used")
        at, from = last, "where you last were"
    end
    local water = S.still and 0 or math.max(S.water or 0, waterOf(p) or 0)      -- (not moved here yet: the gauge has the last place's)
    S.dead = { at = at, to = R.to, trail = S.trail, swam = S.swam ~= false, heat = hotOf(water),
               t = 0, up = 0, awake = 0, looks = 0, shut = shut, moved = not R.at, last = whereIs(p), box = thingsNear(p, at) }      -- (no record: seen by the move itself)
    S.trail, S.tell = {}, nil
    log(string.format("death (%s; %s, %s): the game's record %s, you were last at %s, respawn at %s. Used: %s. Water %s",
        told, R.why or "no reason read", R.by or "no cause read", say(R.at), say(last), say(R.to), from, water > 0 and string.format("%.0f °C", water) or "not read"))
    log(S.dead.box and boxWords(S.dead) or "death: no box yet")
    noteDeath(p)
end

-- from the death until you are up again: the box, the move to the respawn, and three seconds on your feet (the respawn screen takes two)
local UP_TICKS = 30
local function lying(p, l, left)
    local D = S.dead
    D.t = D.t + 1
    if not D.moved then
        D.moved = apart(l, D.last) > JUMP or (D.to ~= nil and apart(D.to, D.at) > 1000 and apart(l, D.to) < 500)
        if D.moved then log("death: moved to the respawn, " .. say(l)) end
    end
    D.last = l
    if not D.box and not D.moved and D.looks < 12 and D.t % 5 == 1 then
        D.looks = D.looks + 1
        local b = thingsNear(p, D.at)
        if b then
            D.box = b
            log(boxWords(D))
            noteDeath(p)
        elseif D.looks == 12 then log("death: no box seen") end
    end
    -- up: health back (or not readable), the world runs, and you have been moved to the respawn. Alone in a world the respawn screen pauses
    -- the game; with friends in it nothing does, so it is the move that counts. Never waited for longer than a minute (ten seconds when the
    -- respawn is right there, or its place can't be read): the mod must not stay shut for a move it missed
    local awake = left ~= false and not isPaused(p)
    if awake then D.awake = D.awake + 1 end
    local up = awake and (D.moved or D.awake > ((D.to and apart(D.to, D.at) > 1000) and 600 or 100))
    D.up = up and D.up + 1 or 0
    if D.up >= UP_TICKS then
        if D.shut then S.owe = true end                  -- (the game took its cursor away with the respawn screen: one that is there is a window's)
        S.dead, S.low = nil, nil
        S.tell = { now = true, t = 0 }
    end
end

-- the line at the top. After a respawn at once; in a world you just loaded with a death still waiting, when you first move (the loading
-- screen would hide it before that)
local function tellDeath(l)
    local T = S.tell
    if not S.death then S.tell = nil; return end
    if S.dead or S.low or S.pending or S.open or isPaused(S.me) then return end
    T.t = T.t + 1
    local step = T.from and apart(l, T.from) or 0
    if step > JUMP then T.from, step = l, 0 end         -- still being put in its place
    T.from = T.from or l
    if T.now or step >= 50 or T.t >= 150 then
        S.tell = nil
        toast(deathLine(S.death), COL.accent, 15)
    end
end

local function leftWorld()                             -- the next body is another life, even under the same name
    S.me, S.meName, S.dead, S.low, S.tell, S.worldKey, S.death, S.slotAsks = nil, nil, nil, nil, nil, nil, nil, nil
    S.auth, S.ticks, S.shared, S.owe = nil, {}, {}, nil
end
-- the lists of the world you turn out to be in, also under a panel that is open already
local function settle(l)
    if not useWorld() then return end
    if S.open and S.ui then
        measure({ X = l.x, Y = l.y, Z = l.z })
        refresh(S.lastText or "", true)
        showDeath()
    end
end
local function lifeTick()
    local _, p = pawnOf()
    if not p then                                       -- between two bodies (a moment), or between two worlds
        S.gone = S.gone + 1
        if S.gone > 30 then leftWorld() end
        return
    end
    if not isA(p, PLAYER) then
        if not isA(p, VEHICLE) then leftWorld(); return end      -- the main menu
        p = S.me                                        -- piloting: the body is the one that got in
        if not alive(p) then return end
    end
    local l, name = whereIs(p), p:GetFullName()
    if name ~= S.meName then
        local same, low = S.meName ~= nil, S.low
        S.me, S.meName, S.lived, S.seen, S.deaf = p, name, nil, nil, nil
        S.auth = hosting(p)
        settle(l)
        if same and S.dead then S.dead.moved = true
        elseif same and low and S.auth then died(p, {}, "a new body after you went down")
        else S.dead, S.tell = nil, S.death and { t = 0, from = l } or nil end
        S.low, S.at, S.trail = nil, l, {}
    end
    S.me, S.gone = p, 0
    if S.auth == nil then                               -- asked again until the game says whose world it is
        S.auth = hosting(p)
        settle(l)
        if S.death then S.tell = { t = 0, from = l } end
    end
    if not S.auth then return end
    if S.worldKey == "all" and S.tick % 20 == 0 and not S.open then useWorld() end      -- asked before the game knew which save
    local left = healthLeft(p)
    if left then S.lived = true elseif left == false and (not S.lived or S.deaf) then left = nil end  -- a "no" counts once it has said "yes"

    local R = respawnOf(p)
    if R then
        local at = R.at or { x = 0, y = 0, z = 0 }
        if S.seen and R.at and apart(at, S.seen) > 1 then
            R = respawnOf(p, true)
            if (R.why or ""):find("Unstuck", 1, true) then
                log("the game's own unstuck: not a death")
                if S.low then S.low.last = nil end
            elseif not S.dead or S.dead.moved then died(p, R, "the game's respawn record") end      -- (moved: up, and dead again)
        end
        S.seen = at
    end

    if left == false and not S.low and not S.dead then
        S.low = { at = l, last = l }
        if S.open then closePanel() end
        dropTrip()
        log("down at " .. say(l))
    end
    local L = S.low
    if L and not S.dead then
        if L.last and apart(l, L.last) > 2000 then died(p, {}, "you were moved after you went down")
        elseif left then S.low = nil; log("up again where you went down: no death")
        elseif left == nil then                         -- the game stopped saying: never keep the mod shut for it
            L.blind = (L.blind or 0) + 1
            if L.blind > 20 then S.low = nil end
        elseif apart(l, L.at) > 2000 then               -- nor for a "down" that swims
            S.low, S.deaf = nil, true
            log("the health reading says down, and you swim: it isn't used for this body")
        end
        L.last = l
    end
    if S.dead then lying(p, l, left) end
    if S.dead or S.low then return end

    -- a trip, or the respawn: the gauge still has the water you left until your first stroke, so it isn't taken for this place's
    if S.at and apart(l, S.at) > JUMP then S.water, S.still = nil, l end
    if S.still and apart(l, S.still) > 100 then S.still = nil end
    S.at = l
    if not S.pending then
        -- the way you came: places you were, swimming or standing, 1.5 m apart, the last ninety metres of it
        local mode, before = movementMode(p), S.trail[#S.trail]
        if mode ~= 0 and mode ~= 3 and S.tick % 2 == 0 and (not before or apart(before, l) >= 150) then
            if not heldBy(p) then                       -- in a vehicle, or in something's mouth: not a place you swam
                S.trail[#S.trail + 1] = { x = l.x, y = l.y, z = l.z, floor = mode == 1 or mode == 2, water = S.water }
                if #S.trail > 60 then table.remove(S.trail, 1) end
            end
        end
        if mode ~= 0 and mode ~= 3 then S.swam = mode ~= 1 and mode ~= 2 end
        if S.tick % 5 == 0 and not S.still then S.water = waterOf(p) end
        -- back there without the mod is back there too, once you have been away from it
        local d = S.death
        if d then
            local m = apart(l, d.box or d)
            if m > 2500 then d.away = true
            elseif d.away and m < 500 then
                keepDeath(nil)
                showDeath()
                log("back where you died, by yourself: done with it")
            end
        end
    end
    if S.tell then tellDeath(l) end
end

-- where b is from a: "6 m southeast, 3 m down". North on the map is the game's minus Y
local WAYS = { [0] = "north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest" }
local function wayTo(a, b)
    local e, n = b.x - a.x, a.y - b.y
    local across, dn = math.sqrt(e * e + n * n) / 100, math.floor((a.z - b.z) / 100 + 0.5)
    local deep = string.format("%d m %s", math.abs(dn), dn >= 0 and "down" or "up")
    if across < 1 then return dn >= 0 and "right below you, " .. deep or "right above you, " .. deep end
    return string.format("%d m %s", math.floor(across + 0.5), WAYS[math.floor(math.deg(math.atan(e, n)) / 45 + 0.5) % 8]) .. (math.abs(dn) >= 2 and (", " .. deep) or "")
end

function arrived(p, dest, l)
    local d = dest.death
    local things = thingsNear(p, d.box or d)
    local far = apart(l, d.box or d) > 1500
    log(string.format("back at a death: you are at %s (%s), it was at %s, the box %s", say(l), tostring(dest.how), say(d), things and ("is at " .. say(things)) or "isn't there"))
    keepDeath(nil)
    S.tell, S.lastDest = nil, nil                       -- a spot with no name: Back says "Back where you were"
    local s = far and ("This is the nearest safe spot to " .. (things and "your things: they're " or "where you died: it's ") .. wayTo(l, things or d) .. ".")
        or ("You're where you died." .. (things and ("  Your things: " .. wayTo(l, things) .. ".") or ""))
    local deep = -l.z / 100 >= DEEP and ("You're " .. depthOf(l.z) .. ": watch your air.  ") or ""
    toast(s .. "\n" .. (dest.heat and (hotHere(dest.heat) .. "  ") or "") .. deep .. SET.BackKey .. " takes you back.",
        dest.heat and COL.accent or deep ~= "" and COL.deep or COL.good, 10)
end

-- ── actions from the panel ──────────────────────────────────────────────────────────────────────────────────────────
local function boxText() return (S.ui and S.ui.edit:GetText():ToString()) or "" end

local function saveHere()
    local pc, p = pawnOf()
    if not (p and S.ui) then return end
    local here = hereOf(pc, p)
    local s = boxText():gsub("^%s+", ""):gsub("%s+$", "")
    local name
    if s ~= "" and not s:match("^/?[Tt][Pp]%s") then
        local n = utf8.len(s)                          -- 48 letters, never half of one (a name typed in any language)
        if n == nil then name = s:sub(1, 48)
        elseif n <= 48 then name = s
        else name = s:sub(1, utf8.offset(s, 49) - 1) end
    else
        local near = nearestName(here.x, here.y, here.z, 5000)
        name = near and ("Near " .. near) or ("Spot, " .. depthOf(here.z))
    end
    table.insert(S.saved, 1, { n = name, x = here.x, y = here.y, z = here.z, yaw = here.yaw })
    local ok = saveMine()
    local mine = sections()[1]
    mine.open = true
    remine(mine)
    S.ui.edit:SetText(FText(""))
    S.lastText = ""
    refresh("")
    status(ok and ("Saved: " .. name) or "Saved for this session; the file couldn't be written (see the log).", ok and COL.good or COL.bad)
    pcall(function() S.ui.edit:SetKeyboardFocus() end)
end

local function deleteSaved(p)
    for i, q in ipairs(S.saved) do
        if q == p then table.remove(S.saved, i); break end
    end
    saveMine()
    remine(sections()[1])
    refresh(S.lastText, true)
    status("Removed: " .. p.n, COL.muted)
end

local function unsettled()                              -- the first moments in a world: whose is it? No list is touched before that is known
    if S.auth ~= nil and S.worldKey then return false end
    status("The game hasn't said yet whose world this is. Try again in a second.", COL.muted)
    return true
end
local function toggleTick(r)
    if unsettled() then return end
    local k = r.e.id
    S.ticks[k] = (not S.ticks[k]) or nil
    saveTicks()
    -- it moves: into Found under its heading, or back up to its group
    refresh(S.lastText, true)
    status((S.ticks[k] and "Found: " or "Back in the list: ") .. r.e.shown, COL.muted)
end

-- the ticks of no world in particular, into the list of the world you are in. They are in its file before ticks.txt gets another name, so
-- whatever goes wrong on the way, none is lost
local function takeShared()
    if unsettled() then return end
    local took, new = S.shared, {}
    local n, had = count(took), 0
    for id in pairs(took) do if S.ticks[id] then had = had + 1 else new[#new + 1] = id; S.ticks[id] = true end end
    local there = saveTicks() and readTicks(S.tickFile or TICK_FILE) or {}
    for id in pairs(took) do
        if not there[id] then
            for _, k in ipairs(new) do S.ticks[k] = nil end
            refresh(S.lastText, true)
            status("The list couldn't be written, so nothing moved (see the log).", COL.bad)
            return
        end
    end
    S.shared = {}
    local kept = S.tickFile and aside(TICK_FILE) or nil
    log(string.format("%d ticks from ticks.txt put in %s (%d were in it already); ticks.txt is %s", n, S.worldKey, had,
        kept and (kept .. " now") or S.tickFile and "still there: it couldn't be renamed" or "still their file"))
    refresh(S.lastText, true)
    status((n == 1 and "1 tick is" or (n .. " ticks are")) .. (S.auth and " in this world's list now" or " in your list as a guest now") .. (had > 0 and (", " .. had .. " of them already " .. (had == 1 and "was" or "were")) or "") .. "."
        .. (kept and (" The old file is kept as " .. kept .. ".") or not S.tickFile and " The game doesn't say which save this is, so it's for this visit." or ""), COL.good)
end

-- fold or unfold a heading. In a search every heading with a match is open; folding one lasts as long as that search
local function setOpen(s, open)
    if S.filt then s.shut = not open else s.open = open end
    refresh(S.lastText, true)
end

local function showMore(r)
    r.sec.extra = (r.sec.extra or 0) + PAGE
    refresh(S.lastText, true)
end

local function fold(open)
    local it = S.vis[S.sel]
    if S.open and it and it.head and it.open ~= open then setOpen(it.sec, open) end
end

-- what a row does, from Enter or a click on it
local function act(it)
    if it.head then setOpen(it.sec, not it.open); return end
    if it.more then showMore(it); return end
    if it.shared then takeShared(); return end
    closePanel()
    local M = mouthOf(it.p)
    teleport({ x = it.p.x, y = it.p.y, z = it.p.z, yaw = it.p.yaw, n = it.e.shown, mouth = M, far = M and it.p or nil, hot = it.p.h })
end

local function go()
    if not (S.open and S.ui) then return end
    local s = boxText()
    -- Enter can beat the 100 ms tick (type fast, Enter at once): filter first
    if s ~= S.lastText then S.lastText = s; refresh(s) end
    if s:match("^%s*/?[Tt][Pp][%s]") then
        local t, err = parseTp(s)
        if not t then status(err, COL.bad); return end
        t.n, t.mouth = nameAt(t.x, t.y, t.z) or "the spot you copied", mouthAt(t.x, t.y, t.z)
        t.hot = heatAt(t.x, t.y, t.z)
        closePanel()
        teleport(t)
        return
    end
    local it = S.vis[S.sel]
    if not it or it.hint then
        status(s ~= "" and "Nothing called that. Try fewer letters, or paste a /tp line." or "Pick a place, or paste a /tp line.", COL.bad)
        return
    end
    act(it)
end

local function step(d)
    if not S.open or #S.vis == 0 then return end
    local i = S.sel
    repeat i = i + d until i < 1 or i > #S.vis or not S.vis[i].hint
    if i < 1 or i > #S.vis then return end
    S.sel = i
    paint()
    pcall(function() S.ui.list:ScrollWidgetIntoView(S.vis[S.sel].w, false, 0, HEAD_H) end)
end

local function hov(w)
    local ok, v = pcall(function() return w:IsHovered() end)
    return ok and v == true
end

-- the row under the mouse, nil when there is none. The one it was on last is asked first; then at most HOVER_ROWS others a
-- tick, carrying on next tick where it stopped
local HOVER_ROWS = 60
local function hoverScan()
    local n = #S.vis
    if n == 0 then return nil end
    if S.hover and S.vis[S.hover] and hov(S.vis[S.hover].w) then return S.hover end
    for _ = 1, math.min(n, HOVER_ROWS) do
        S.hoverAt = S.hoverAt % n + 1
        local it = S.vis[S.hoverAt]
        if not it.hint and hov(it.w) then return S.hoverAt end
    end
    return nil
end

-- the engine gives the keyboard to the list a click lands in, after this ran: what you type next would go nowhere. So the box gets it
-- back on the next two ticks (the click itself may still be on its way through the engine on the first one)
local function click()
    if not (S.open and S.ui) then return end
    S.refocusBox = 2
    if hov(S.ui.saveBtn) then saveHere(); return end
    if S.death and hov(S.ui.deathBtn) then goToDeath(); return end
    if hov(S.ui.backBtn) then goBack(); return end
    for i, it in ipairs(S.vis) do
        if not it.hint and hov(it.w) then
            S.sel = i
            if it.tick and hov(it.tick) then
                toggleTick(it)
            elseif it.del and hov(it.del) then
                deleteSaved(it.p)
            else
                paint()
                act(it)
            end
            return
        end
    end
end

-- ── the loops: hover, typing, the landing guard, the toast clock (100 ms); the slide (16 ms, only while it moves) ──
local function tick()
    S.tick = S.tick + 1
    local ok, err = pcall(lifeTick)                    -- nothing the game renames here may stop the rest of the mod
    if not ok and not S.lifeFailed then S.lifeFailed = true; log("death watch ERROR " .. tostring(err)) end
    watch()
    if S.owe and not S.open then
        local pc = pawnOf()
        if pc and not gameWindow(pc) then gameInput(pc) end
    end
    if S.toastLeft > 0 then
        S.toastLeft = S.toastLeft - 1
        if S.toastLeft == 0 and S.toast then pcall(function() S.toast.w:SetVisibility(1) end) end
    end
    if S.open and S.ui and not alive(S.ui.edit) then S.open, S.ui = false, nil end
    if S.open and S.ui then
        if (S.refocusBox or 0) > 0 then
            S.refocusBox = S.refocusBox - 1
            pcall(function() S.ui.edit:SetKeyboardFocus() end)
        end
        local s = boxText()
        if s ~= S.lastText then
            S.lastText = s
            refresh(s)
            if s:match("^%s*/?[Tt][Pp][%s]") then
                local t, err = parseTp(s)
                if t then
                    local n, H = nameAt(t.x, t.y, t.z), heatAt(t.x, t.y, t.z)
                    status("Enter to go" .. (n and (" to " .. n) or " there") .. ", " .. depthOf(t.z) .. "." .. (H and (" " .. hotRow(H) .. ".") or ""), H and COL.accent or COL.good)
                elseif err then status(err, COL.bad) end
            else
                status()
            end
        end
        local h = hoverScan()
        if h ~= S.hover then S.hover = h; paint() end
        for _, b in ipairs({ S.ui.saveBtn, S.ui.backBtn, S.ui.deathBtn }) do
            local c = hov(b) and COL.btnHover or COL.btn
            if S.ui.btnC[b] ~= c then S.ui.btnC[b] = c; pcall(function() b:SetBrushColor(c) end) end
        end
    end
end

local function slideTick()
    local A = S.anim
    if not A then return end
    if not (S.ui and alive(S.ui.slot)) then S.anim = nil; return end
    A.t = A.t + 1
    local k = math.min(1, A.t / A.n)
    local e = 1 - (1 - k) * (1 - k)
    S.slideX = A.from + (A.to - A.from) * e
    S.ui.slot:SetOffsets({ Left = S.slideX, Top = 40, Right = PANEL_W, Bottom = 40 })
    if k >= 1 then
        S.anim = nil
        if A.after then A.after() end
    end
end

-- ── keys ────────────────────────────────────────────────────────────────────────────────────────────────────────────
local function onGame(fn) return function() ExecuteInGameThread(function()
    local ok, err = pcall(fn)
    if not ok then log("ERROR " .. tostring(err)) end
end) end end

RegisterKeyBind(Key[SET.PanelKey], onGame(function() if S.open then closePanel() else openPanel() end end))
RegisterKeyBind(Key[SET.BackKey], onGame(function() if not goToDeath() then goBack() end end))
RegisterKeyBind(Key.RETURN, onGame(function() if S.open then go() end end))
RegisterKeyBind(Key.ESCAPE, onGame(function() if S.open then closePanel() end end))
RegisterKeyBind(Key.UP_ARROW, onGame(function() step(-1) end))
RegisterKeyBind(Key.DOWN_ARROW, onGame(function() step(1) end))
RegisterKeyBind(Key.LEFT_ARROW, onGame(function() fold(false) end))
RegisterKeyBind(Key.RIGHT_ARROW, onGame(function() fold(true) end))
RegisterKeyBind(Key.LEFT_MOUSE_BUTTON, onGame(click))

LoopInGameThreadWithDelay(100, function()
    local ok, err = pcall(tick)
    if not ok then log("tick ERROR " .. tostring(err)) end
end)
LoopInGameThreadWithDelay(16, function()
    local ok, err = pcall(slideTick)
    if not ok then log("slide ERROR " .. tostring(err)); S.anim = nil end
end)

-- build the panel without a world (the harness's `uitest`: proves the UI path at the main menu)
local function uiTest()
    local pc = UEHelpers.GetPlayerController()
    if not (pc and pc:IsValid()) then log("uitest: no controller"); return end
    local ok, ui = pcall(buildPanel, pc)
    log("uitest: panel " .. tostring(ok) .. (ok and "" or (" " .. tostring(ui))))
    if not ok then return end
    S.ui = ui
    ui.w:AddToViewport(900)
    local okl, err = pcall(function() measure(nil); firstPages(); refresh("") end)
    log("uitest: list " .. tostring(okl) .. " " .. tostring(err) .. ", closed view " .. #S.vis .. " rows (heads only + My places)")
    if not okl then return end
    refresh("welcome")
    log("uitest: 'welcome' -> " .. #S.vis .. " rows, selected " .. tostring(S.vis[S.sel] and S.vis[S.sel].e and S.vis[S.sel].e.shown))
    refresh("")
    ui.w:SetVisibility(1)
    toast("GamesOMG Teleport " .. VERSION .. " ui test", COL.text, 2)
end

-- the test harness, only in a test install (never in the release zip)
GOMG_TP = { uiTest = uiTest, S = S, teleport = teleport, back = goBack, open = openPanel, close = closePanel, go = go, step = step,
            toast = toast, parseTp = parseTp, pawnOf = pawnOf, move = move, movementMode = movementMode, saveHere = saveHere,
            toggleTick = toggleTick, takeShared = takeShared, setOpen = setOpen, showMore = showMore, sections = sections, measure = measure, plan = plan,
            cleanQuery = cleanQuery, hoverScan = hoverScan, nameAt = nameAt, heatAt = heatAt, hotHere = hotHere, PAGE = PAGE, vehicleOf = vehicleOf, worldKey = worldKey, slotFrom = slotFrom,
            depthOf = depthOf, farText = farText, noteOf = noteOf, mouthOf = mouthOf, nameOf = nameOf, nearestName = nearestName, isA = isA, PLAYER = PLAYER,
            VEHICLE = VEHICLE, clsAny = clsAny, className = className, goToDeath = goToDeath, healthLeft = healthLeft, respawnOf = respawnOf,
            waterOf = waterOf, thingsNear = thingsNear, spotsFor = spotsFor, readDeath = readDeath, deathFile = deathFile, solid = solid,
            filter = refresh, log = log, version = VERSION, places = PLACES, findFont = findFont, SET = SET }
pcall(require, "dev")

log(string.format("%s loaded: %d places, %d of mine; %s opens the panel, %s goes back; spoilers %s", VERSION,
    #(PLACES.places or {}), #S.saved, SET.PanelKey, SET.BackKey, SPOILERS and "shown" or "hidden"))
