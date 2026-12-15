-- GamesOMG Teleport for Grounded 2 · UE4SS 4.0.0 Lua mod · MIT · https://gamesomg.com/grounded-2-map/
-- Pick a place. Go there. Get back.
--   F7  opens the panel: paste a /tp line copied from a map pin (Ctrl+V, Enter), or type to find a place and press Enter.
--   F8  takes you back to where you stood before your last teleport (press again to swap back). After a death it takes you
--       to where you died, once.
-- Moves you with the game's own fast-travel call (SurvivalPlayerCharacter:TeleportToNocheck, the one the PTS uses), the
-- engine's K2_TeleportTo as a fallback. Watches the landing: a spot that doesn't hold (you keep falling, or the area never
-- loads) puts you back where you were. Nothing hurts you while a trip holds you, nor for 5 s after. Keys live in
-- settings.txt next to this mod's folder name.

local VERSION = "0.4.2"
local TAG = "[GamesOMG Teleport] "
local UEHelpers = require("UEHelpers")

local function log(s) print(TAG .. tostring(s) .. "\n") end

-- ── where this mod lives (settings.txt sits in the mod folder, one up from Scripts) ──────────────────────────────────
local SCRIPTS = (debug.getinfo(1, "S").source or ""):match("^@(.*[\\/])") or ""
local MODDIR = SCRIPTS:gsub("[Ss]cripts[\\/]$", "")

local SET = { PanelKey = "F7", BackKey = "F8", AutoFound = "on" }
do
    local f = io.open(MODDIR .. "settings.txt", "r")
    if f then
        for line in f:lines() do
            local k, v = line:match("^%s*([%w_]+)%s*=%s*([^;#]-)%s*$")
            if k and v and v ~= "" then SET[k] = v end
        end
        f:close()
    else
        -- not in the download: an update dropped over the mod would put your keys back to these
        f = io.open(MODDIR .. "settings.txt", "w")
        if f then
            f:write("; GamesOMG Teleport keys. Any UE4SS key name works: F1-F12, INSERT, HOME, NUM_ZERO...\n",
                "; Change one if another mod already uses it, then restart the game.\n",
                "PanelKey = F7\nBackKey = F8\n",
                "; on: what this world has already collected goes to Found by itself (the switch at the bottom of the panel). off: only your own ticks.\n",
                "AutoFound = on\n")
            f:close()
        end
    end
end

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
    accent = lin(0xFF9E33), orange = lin(0xF08000), bad = lin(0xFF8A80), good = lin(0x8CD99A),
    hover = lin(0xFFFFFF, 0.07), sel = lin(0xFF9E33, 0.22), clear = lin(0x000000, 0.0),
    btn = lin(0xFF9E33, 0.18), btnHover = lin(0xFF9E33, 0.32),
}

-- ── state ───────────────────────────────────────────────────────────────────────────────────────────────────────────
local S = {
    ui = nil, toast = nil, open = false, back = nil, pending = nil,
    vis = {}, sel = 0, lastText = nil, hovered = nil, queue = {}, cut = 0,
    toastLeft = 0, prevCursor = false, tick = 0, uiFailed = false,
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

local function wbl() return cls("/Script/UMG.Default__WidgetBlueprintLibrary") end

local function pawnOf()
    local pc = UEHelpers.GetPlayerController()
    if not (pc and pc:IsValid()) then return nil, nil end
    local p = pc.Pawn
    if p and p:IsValid() then return pc, p end
    return pc, nil
end

local function isPlayerChar(p)
    local c = cls("/Script/Maine.SurvivalPlayerCharacter")
    if not c then return true end           -- can't check: let the call decide
    local ok, r = pcall(function() return p:IsA(c) end)
    return (not ok) or r
end

local function movementMode(p)
    local ok, m = pcall(function() return p.CharacterMovement.MovementMode end)
    return ok and m or -1
end

-- under water you sink to the bottom and walk there: that's no fall
local function falling(p, mode)
    if mode ~= 3 then return false end
    local ok, wet = pcall(function() return p.CharacterMovement:IsUnderWater() end)
    return not (ok and wet == true)
end

-- 0 alive, 1 down, 2 dead
local function healthOf(c)
    local ok, v = pcall(function() return c.HealthComponent.HealthState end)
    if ok and type(v) == "number" then return v end
    return nil
end

local function v3(x, y, z) return { X = x + 0.0, Y = y + 0.0, Z = z + 0.0 } end

-- a widget we made can be garbage-collected by the engine (a panel taken off screen, a world reload): check before use
local function alive(o)
    local ok, v = pcall(function() return o ~= nil and o:IsValid() end)
    return ok and v == true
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

local FONT = nil   -- the font the game's own UI text uses, found once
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

-- long text wraps inside its own column and is clipped to it, so it never runs over the text beside it (0.2.0 drew long
-- names over the PTS / N · E / UNDER WATER labels). The clip covers the first frame, before the wrap width is known.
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

-- ── my places + ticks: plain text files next to the mod (My places hold across your worlds: one map; ticks don't) ─────
local MINE_FILE, TICK_FILE = MODDIR .. "my-places.txt", MODDIR .. "ticks.txt"
S.saved, S.ticks, S.emptied, S.auto, S.sections = {}, {}, {}, {}, nil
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

-- ticks are kept per world (two worlds share the yard, not their finds), keyed by the game's own id for the loaded world:
-- the game state's PlaythroughGuid, the same id the world's save folders carry ("(ID-<32 hex>)…")
-- a line is a place ticked by hand; "-" before it: put back by hand, so the game doesn't tick it again; "~": a chest or
-- a body the game showed empty
local function readTicks(path)
    local out, emptied = {}, {}
    local t = io.open(path, "r")
    if t then
        for line in t:lines() do
            local how, id = line:match("^%s*([%-~]?)(.-)%s*$")
            if id ~= "" then
                if how == "~" then emptied[id] = true else out[id] = how == "" end
            end
        end
        t:close()
    end
    return out, emptied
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

local function saveTicks()
    local L = {}
    for id, on in pairs(S.ticks) do L[#L + 1] = (on and "" or "-") .. id end
    for id in pairs(S.emptied) do L[#L + 1] = "~" .. id end
    table.sort(L)
    return writeLines(S.tickFile or TICK_FILE, L)
end

-- 0.2.0 read SaveLoadManager.CurrentPlaythroughSharedSaveID: that is a Shared World's cloud id, empty for a world on your
-- own PC, so every world fell back to one list. The game state holds the world's id whichever kind it is.
local function guidHex(g)
    local out = {}
    for _, f in ipairs({ "A", "B", "C", "D" }) do
        local v = g[f]
        if type(v) ~= "number" then return nil end
        out[#out + 1] = string.format("%08X", math.floor(v) & 0xFFFFFFFF)
    end
    local s = table.concat(out)
    if s:match("^0+$") then return nil end         -- no world yet (main menu), or a guest the host didn't tell
    return s
end

local function worldKey()
    local gs = UEHelpers.GetGameStateBase()
    if not alive(gs) then return nil end
    local id, name
    pcall(function() id = guidHex(gs.PlaythroughGuid) end)
    pcall(function() name = gs.PlaythroughName:ToString() end)
    if not id then return nil, nil, name end
    return id, "PlaythroughGuid", name
end

-- ── where you died ──────────────────────────────────────────────────────────────────────────────────────────────────
-- Kept per world, in death-<world id>.txt, until you've gone back or died again. Your own death only.
S.death, S.me, S.trail = nil, nil, {}
local function deathFile() return S.worldKey and (MODDIR .. "death-" .. S.worldKey .. ".txt") or nil end
local function loadDeath()
    S.death = nil
    local f = deathFile() and io.open(deathFile(), "r")
    if not f then return end
    local x, y, z, yaw = (f:read("*l") or ""):match("^(%-?[%d.]+)\t(%-?[%d.]+)\t(%-?[%d.]+)\t(%-?[%d.]+)")
    f:close()
    if x then S.death = { x = tonumber(x), y = tonumber(y), z = tonumber(z), yaw = tonumber(yaw) } end
end
local function keepDeath(d)
    S.death = d
    local path = deathFile()
    if not path then return end
    if d then writeLines(path, { string.format("%.0f\t%.0f\t%.0f\t%.0f", d.x, d.y, d.z, d.yaw or 0) }) else os.remove(path) end
end

-- the ticks "Match my save" took away in this world, until they are brought back or it is pressed again: matched-<world id>.txt
S.matched = nil
local function matchedFile() return S.worldKey and (MODDIR .. "matched-" .. S.worldKey .. ".txt") or nil end
local function loadMatched()
    S.matched = nil
    local f = matchedFile() and io.open(matchedFile(), "r")
    if not f then return end
    local ids = {}
    for line in f:lines() do
        local id = line:match("^%s*(%w+)%s*$")
        if id then ids[#ids + 1] = id end
    end
    f:close()
    if ids[1] then S.matched = ids end
end
local function keepMatched(ids)
    local path = matchedFile()
    if not path then return false end
    if ids then if not writeLines(path, ids) then return false end else os.remove(path) end
    S.matched = ids
    return true
end

local function countTicks() local n = 0; for _, on in pairs(S.ticks) do if on then n = n + 1 end end; return n end

-- the loaded world's ticks; the old one-file ticks carry into whichever world loads first. True when it changed
local function useWorld()
    local key, via, wname = worldKey()
    key = key or "all"
    if key == S.worldKey then return false end
    S.worldKey = key
    S.tickFile = (key == "all") and TICK_FILE or (MODDIR .. "ticks-" .. key .. ".txt")
    S.ticks, S.emptied = readTicks(S.tickFile)
    S.auto, S.asked, S.fresh = {}, nil, 0
    S.ev, S.arm = nil, nil
    loadDeath()
    loadMatched()
    if key ~= "all" and next(S.ticks) == nil then
        local legacy = readTicks(TICK_FILE)
        if next(legacy) then
            S.ticks = legacy
            if saveTicks() then os.rename(TICK_FILE, MODDIR .. "ticks-carried-into-" .. key .. ".txt") end
            log("the old ticks file was carried into world " .. key)
        end
    end
    log("world " .. key .. ((wname and wname ~= "") and (" \"" .. wname .. "\"") or "")
        .. (via and (" (read via " .. via .. ")") or " (the game didn't say which world: one list for all)") .. ": " .. countTicks() .. " ticked")
    return true
end

-- the game's own map coordinates (the GamesOMG map's fit, 2026-10-20); the Abyss prints none
local function neOf(x, y)
    if x > 150000 and y > 80000 then return "The Abyss" end
    return string.format("%d N · %d E", math.floor(-5.971359e-4 * x - 55.9781 + 0.5), math.floor(-6.007775e-4 * y + 18.2186 + 0.5))
end

local function whereText(p)
    if p.ne then return string.format("%d N · %d E", p.ne[1], p.ne[2]) end
    if p.where and p.where ~= "" then return p.where end
    return neOf(p.x, p.y)
end

local function placeKey(p) return p.id or (p.n .. "@" .. math.floor(p.x) .. "," .. math.floor(p.y)) end

-- what each row says and what typing finds, worked out once. In a group where every place has the same name ("Milk Molar")
-- the row is its area: the heading already says what it is, and N / E tell two in one area apart
local function pad(s) return (s:lower():gsub("%d+", function(d) return string.format("%05d", tonumber(d)) end)) end
do
    local byG = {}
    for _, g in ipairs(PLACES.groups or {}) do byG[g.id] = g end
    for _, p in ipairs(PLACES.places or {}) do
        local g = byG[p.g] or {}
        p.title = (g.area and p.a) or p.n
        p.sub = g.sub and p.a or nil
        p.full = (g.area and p.a) and (p.n .. ", " .. p.a) or p.n
        p.sort = pad(p.title) .. (p.ne and string.format("|%04d", 500 - p.ne[1]) or "|") .. (p.id or "")
        p.key = (p.n .. " " .. (p.s or "") .. " " .. (p.a or "") .. " " .. (p.r or "") .. " " .. (g.label or "") .. (p.u and " underground" or "") .. (p.air and " mid-air" or "") .. " " .. (p.tag or "")):lower()
    end
end
local function nameOf(p) return p.full or p.n end

-- favorites: places of the list with a star, newest on top, in a section of their own under My places. Like My places they
-- hold in every world: it's the same yard. One line each in favorites.txt; a line no place answers to (a later version took
-- it out) stays in the file
local FAV_FILE = MODDIR .. "favorites.txt"
S.favs, S.isFav, S.favLost = {}, {}, {}
do
    local f = io.open(FAV_FILE, "r")
    if f then
        local at = {}
        for _, p in ipairs(PLACES.places or {}) do at[placeKey(p)] = p end
        for line in f:lines() do
            local k = line:match("^%s*(.-)%s*$")
            if at[k] and not S.isFav[k] then S.favs[#S.favs + 1] = at[k]; S.isFav[k] = true
            elseif k ~= "" and not at[k] then S.favLost[#S.favLost + 1] = k end
        end
        f:close()
    end
end
local function saveFavs()
    local L = {}
    for _, p in ipairs(S.favs) do L[#L + 1] = placeKey(p) end
    for _, k in ipairs(S.favLost) do L[#L + 1] = k end
    return writeLines(FAV_FILE, L)
end
-- places with a name of their own (the rest are things lying about in them)
local OWN = { outposts = true, labs = true, mixr = true, wonders = true, bosses = true }

-- ── what this world has already collected, asked of the game ─────────────────────────────────────────────────────────
-- A place counts only when the game says collected, never "discovered" (a molar is that as soon as you've been near it).
-- Which thing the game remembers where comes with the list (finds.py in our map tools):
--   TrackedCollectibles     molars and flavor schemes, a state each: 2 = collected
--   OwnedKeyItems           disks, notes, logs, recipes, keys: a row no two places share (a disk by its tech tree too)
--   bIsOpen                 O.R.C. Transmitters: the flag is up
--   DiscoveredPointsOfInterest   Critter Capz: there is nothing to pick up, discovering one is what the game counts
--   the spawn list          things placed once per world, also the ones with a record of their own; their id there is our own
--                           id. Spot still listed, thing gone = taken. Not for molars: one you broke leaves the list while its
--                           core still floats there, waiting to be taken (in game, 12-14)
--   no molar, no core       a molar the game never counted, with nothing left at its spot (two of 66 in a world of 139 days):
--                           seen when you stand there, and remembered like an empty chest
--   IsInventoryEmpty        chests and remains stay in the world: asked when you're near one, and remembered
-- What grows back (eggs, toenails, weak spots) and places you travel to are never ticked by the game.
local FOUND = {}
do
local COLLECT = { molar = true, mega = true, moldy = true, scab = true }
local ONCE = { uniques = true, upgrades = true, orc = true, quest = true, gum = true, cracked = true, gunked = true }
local LOOT = { chests = true, remains = true }
local MOLAR = { molar = true, mega = true, moldy = true }
local BY = { id = {}, item = {}, tree = {}, poi = {}, flag = {}, once = {}, loot = {}, collect = {} }
for _, p in ipairs(PLACES.places or {}) do
    if p.id then
        BY.id[p.id] = p
        for _, k in ipairs({ "item", "tree", "poi", "flag" }) do if p[k] then BY[k][p[k]] = p end end
        if (COLLECT[p.g] and not MOLAR[p.g]) or ONCE[p.g] or p.item then table.insert(BY.once, p) end
        if LOOT[p.g] and p.at then table.insert(BY.loot, p) end
        if COLLECT[p.g] and p.at then table.insert(BY.collect, p) end
    end
end

local function autoOn()
    local v = tostring(SET.AutoFound):lower()
    return not (v == "off" or v == "no" or v == "false" or v == "0")
end

-- who says a place is found: "hand", "game", or nobody. What you did by hand always wins, both ways
local function foundBy(p)
    local k = placeKey(p)
    local h = S.ticks[k]
    if h ~= nil then return h and "hand" or nil end
    return S.auto[k] and "game" or nil
end

local function hex8(v) return string.format("%08x", math.floor(v) & 0xFFFFFFFF) end
local function each(arr, fn) arr:ForEach(function(_, e) fn(e:get()) end) end

-- a collectible whose id isn't one of ours: the one of our places it lies at (within 3 m), looked up once
S.lies = {}
local function liesAt(id, w)
    if S.lies[id] == nil then
        local best, d2 = false, 300 * 300
        for _, p in ipairs(BY.collect) do
            local d = (p.at[1] - w.X) ^ 2 + (p.at[2] - w.Y) ^ 2 + (p.at[3] - w.Z) ^ 2
            if d < d2 then best, d2 = p, d end
        end
        S.lies[id] = best
    end
    return S.lies[id] or nil
end

S.mute = {}
local function ask()
    local gs = UEHelpers.GetGameStateBase()
    if not alive(gs) then return nil end
    local out, said = {}, {}
    -- ev: the other half of the answer, what the game says is NOT collected yet. Only "Match my save" uses it
    local ev = { rec = 0, poi = 0, flag = {}, left = 0, all = 0, got = 0, off = 0 }
    local function from(what, fn)                       -- one source the game won't answer doesn't stop the others
        local ok, r = pcall(fn)
        said[#said + 1] = what .. " " .. (ok and tostring(r) or "?")
        if not ok and not S.mute[what] then S.mute[what] = true; log("the game doesn't answer about " .. what .. ": " .. tostring(r)) end
    end
    local function row(list, by, name)
        local n = 0
        each(list, function(e) local p = by[name(e)]; if p then out[p.id] = true; n = n + 1 end end)
        return n
    end

    local yes = {}
    from("molars and schemes", function()
        local n = 0
        each(gs.TrackedCollectibles, function(c)
            local id = hex8(c.ID.A)
            local p = BY.id[id] or liesAt(id, c.WorldPos)
            ev.rec = ev.rec + 1
            if p then
                if c.State == 2 then yes[p.id], out[p.id], n = true, true, n + 1 end
            end
        end)
        return n
    end)
    from("key items", function() return row(gs.PartyComponent.OwnedKeyItems, BY.item, function(h) ev.rec = ev.rec + 1; return h.RowName:ToString() end) end)
    from("disks handed in", function() return row(gs.PartyComponent.UnlockedTechTrees, BY.tree, function(h) return h.RowName:ToString() end) end)
    from("capz", function()
        return row(UEHelpers.GetPlayerController().PlayerState.DiscoveredPointsOfInterest, BY.poi, function(o) ev.poi = ev.poi + 1; return o:GetFName():ToString() end)
    end)
    from("transmitters", function()
        if not (S.flags and S.flags[1] and alive(S.flags[1])) then S.flags = FindAllOf("BP_Burgle_Quest_Flag_C") or {} end
        local n = 0
        for _, f in ipairs(S.flags) do
            local p = BY.flag[hex8(f.ObsidianIDComponent.ID.A)]
            if p then
                ev.flag[p.id] = f.OCLComponent.bIsOpen
                if ev.flag[p.id] == true then out[p.id] = true; n = n + 1 end
            end
        end
        return n
    end)
    from("things placed once", function()
        if not alive(S.spawner) then S.spawner, S.spots = FindFirstOf("BP_ItemSpawnManager_C"), nil end
        local here, n, all = {}, 0, 0
        each(S.spawner.TrackedGroupSpawns, function(g)
            if g.ItemSpawnGroupData:GetFullName():find("SG_Augusta_Once", 1, true) then
                g.TrackedSpawns:ForEach(function(k) here[hex8(k:get().Guid.A)] = true; n = n + 1 end)
                if not S.spots then
                    S.spots = {}
                    each(g.SpawnPoints.SpawnPointDatas, function(d) S.spots[hex8(d.Guid.A)] = true end)
                end
            end
        end)
        -- taken = the game still has the spot, and nothing lies there any more. Left alone when the list can't be trusted: a
        -- guest has none, a molar the game calls collected must be gone from it, and one that's nearly empty is still loading
        -- unless ten such molars prove it is this save's (chests and bodies never leave it, the rest of a cleared yard does)
        for _ in pairs(S.spots or {}) do all = all + 1 end
        local got, off = 0, 0
        for id in pairs(yes) do got = got + 1; if here[id] then off = off + 1 end end
        ev.here, ev.left, ev.all, ev.got, ev.off = here, n, all, got, off
        if n == 0 or (n * 10 < all and got < 10) then return "left alone, " .. n .. " of " .. all .. " there" end
        if off * 50 > got then return "left alone, " .. off .. " of " .. got .. " collected molars still there" end
        local t = 0
        for _, p in ipairs(BY.once) do
            local left = here[p.id] or not S.spots[p.id]
            for _, q in ipairs(p.also or {}) do left = left or here[q] end
            if not left and not out[p.id] then out[p.id] = true; t = t + 1 end
        end
        return t
    end)
    for id in pairs(S.emptied) do out[id] = true end
    return out, table.concat(said, ", "), ev
end

-- asks again; true when the list has to change
local function checkFound()
    if not autoOn() then
        local had = next(S.auto) ~= nil
        S.auto = {}
        return had
    end
    local t = os.clock()
    local now, said, ev = ask()
    S.ev = ev
    if not now then return false end
    S.asked = S.tick
    local changed, n = false, 0
    for id in pairs(now) do
        n = n + 1
        if not S.auto[id] then changed = true; if S.ticks[id] == nil then S.fresh = (S.fresh or 0) + 1 end end
    end
    for id in pairs(S.auto) do if not now[id] then changed = true end end
    S.auto = now
    if changed or not S.said then
        S.said = true
        log(string.format("the game says %d are collected (%s) in %.0f ms", n, said, (os.clock() - t) * 1000))
    end
    return changed
end

-- a chest or a body you stand near: the game's own "Empty". Twice, a second apart, so one still being filled isn't taken for
-- looted. The host only: a guest may not be sent what's inside
S.bags, S.sawEmpty = {}, {}
local function bagAt(me, p)
    if alive(S.bags[p.id]) then return S.bags[p.id] end
    local got = {}
    UEHelpers.GetKismetSystemLibrary():SphereOverlapActors(me, v3(p.at[1], p.at[2], p.at[3]), 120.0, { 0, 1, 2, 3, 4, 5 }, cls("/Script/Maine.LootBag"), {}, got)
    for _, e in ipairs(got) do
        local a = e:get()
        local n = a:GetFullName()
        if n:find("Body", 1, true) or n:find("body", 1, true) or n:find("Chest", 1, true) then S.bags[p.id] = a; return a end
    end
end
local function nearLoot(me)
    if S.tick % 10 ~= 0 or not S.at or not autoOn() or S.mute.loot then return end
    for _, p in ipairs(BY.loot) do
        local a = p.at
        if math.abs(a[1] - S.at.x) < 1500 and math.abs(a[2] - S.at.y) < 1500 and math.abs(a[3] - S.at.z) < 1500 then
            local ok, err = pcall(function()
                if not me:HasAuthority() then return end
                local bag = bagAt(me, p)
                if not bag then return end
                local empty = bag.InventoryComponent:IsInventoryEmpty() == true
                S.sawEmpty[p.id] = empty and (S.sawEmpty[p.id] or 0) + 1 or 0
                if empty and S.sawEmpty[p.id] >= 2 and not S.emptied[p.id] then
                    S.emptied[p.id], S.auto[p.id] = true, true
                    saveTicks()
                    log("empty: " .. nameOf(p) .. " " .. p.id)
                elseif not empty and S.emptied[p.id] then        -- an older save of this world was loaded
                    S.emptied[p.id], S.auto[p.id] = nil, nil
                    saveTicks()
                end
            end)
            if not ok then S.mute.loot = true; log("the game doesn't answer about chests: " .. tostring(err)); return end
        end
    end
end

-- "Match my save": the ticks made by hand for things the game shows are still out there. A tick goes only on that, never
-- because the game is silent, or has it down as not collected (a molar can be gone and never have been counted):
--   things placed once       the thing still lies at its spot: molars, schemes, disks, notes, logs, recipes, keys and the rest
--   transmitters             its flag is down
--   Critter Capz             not among what you've discovered
-- Not asked: what grows back, places you travel to, chests and bodies (one can hold what you left in it), and Gunked-Up Doors
-- (never seen leaving the list, and the readme tells you to tick them yourself)
local function stillThere(p, ev)
    if p.poi then return ev.poi > 0 end
    if p.flag then return ev.flag[p.id] == false end
    if p.g == "gunked" or not (COLLECT[p.g] or ONCE[p.g] or p.item) then return false end
    if ev.here[p.id] then return true end
    for _, q in ipairs(p.also or {}) do if ev.here[q] then return true end end
    return false
end

-- nil and why when the save can't be asked (nothing may change then), else the ids, and in words what they are
local function wrongTicks()
    if not autoOn() then return nil, "Switch on \"Tick off what I've already collected\" first. That's how the mod reads your save." end
    if S.worldKey == nil or S.worldKey == "all" or S.askAt or not alive(S.me) then return nil, "Your save is still loading. Try again in a few seconds." end
    local host = false
    pcall(function() host = S.me:HasAuthority() == true end)
    if not host then return nil, "You're a guest here, and the save is on the host's PC. Nothing was changed." end
    local ev = S.ev
    if not ev then return nil, "Your save is still loading. Try again in a few seconds." end
    -- the list of what's left has to be there and be this save's, by the same rule as above
    if not ev.here or ev.left == 0 or ev.off * 50 > ev.got or (ev.left * 10 < ev.all and ev.got < 10) then
        return nil, "The game doesn't say what's left in this world right now. Nothing was changed."
    end
    if ev.rec == 0 then return nil, "The game has no finds on record for this world yet. Nothing was changed." end
    local ids, n = {}, {}
    for id, on in pairs(S.ticks) do
        local p = on and not S.auto[id] and BY.id[id]
        if p and stillThere(p, ev) then ids[#ids + 1] = id; n[p.g] = (n[p.g] or 0) + 1 end
    end
    table.sort(ids)
    -- up to three by name: one misclick, and you have no idea which it was (Jason 2026-12-14)
    if #ids > 0 and #ids <= 3 then
        local names = {}
        for i, id in ipairs(ids) do local p = BY.id[id]; names[i] = p.full == p.n and p.a and (p.n .. ", " .. p.a) or p.full end
        return ids, table.concat(names, "; ")
    end
    local words, more = {}, 0
    for _, g in ipairs(PLACES.groups or {}) do
        if n[g.id] then
            if #words < 4 then words[#words + 1] = g.label .. " " .. n[g.id] else more = more + n[g.id] end
        end
    end
    return ids, table.concat(words, ", ") .. (more > 0 and (", and " .. more .. " more") or "")
end

-- a molar you stand near that the game hasn't counted: the molar there, its core, or nothing. Nothing for five seconds in a
-- row, and gone from the spawn list too: found. The host only, like the chests
local TOOTH = { "BP_Milk_Nugget_Personal_C", "BP_Milk_Nugget_Party_C", "BP_Milk_Nugget_Buggies_C",
                "BP_UpgradeCollectible_C", "BP_PartyUpgradeCollectible_C", "BP_BuggyUpgradeCollectible_C" }
S.sawNone = {}
local function toothAt(a)
    for _, k in ipairs(TOOTH) do
        for _, o in ipairs(FindAllOf(k) or {}) do
            local ok, l = pcall(function() return o:K2_GetActorLocation() end)
            if ok and l and math.abs(l.X - a[1]) < 400 and math.abs(l.Y - a[2]) < 400 and math.abs(l.Z - a[3]) < 600 then return true end
        end
    end
    return false
end
local function nearMolar(me)
    if S.tick % 10 ~= 5 or not S.at or S.pending or S.askAt or not autoOn() or S.mute.teeth then return end
    for _, p in ipairs(BY.collect) do
        local a = p.at
        if MOLAR[p.g] and (not S.auto[p.id] or S.emptied[p.id]) and math.abs(a[1] - S.at.x) < 1500 and math.abs(a[2] - S.at.y) < 1500 and math.abs(a[3] - S.at.z) < 1500 then
            local ok, err = pcall(function()
                if not me:HasAuthority() then return end
                local there = toothAt(a)
                S.sawNone[p.id] = (not there) and (S.sawNone[p.id] or 0) + 1 or 0
                if there and S.emptied[p.id] then                       -- an older save of this world was loaded
                    S.emptied[p.id], S.auto[p.id] = nil, nil
                    saveTicks()
                elseif S.sawNone[p.id] == 5 and not S.emptied[p.id] then
                    checkFound()
                    local ev = S.ev
                    if ev and ev.here and not ev.here[p.id] and S.spots[p.id] and not S.auto[p.id] then
                        S.emptied[p.id], S.auto[p.id] = true, true
                        saveTicks()
                        log("nothing left of it: " .. nameOf(p) .. " " .. p.id)
                        if S.ticks[p.id] == nil then S.gone = p end
                    end
                end
            end)
            if not ok then S.mute.teeth = true; log("the game doesn't answer about molars near you: " .. tostring(err)); return end
        end
    end
end

-- a setting changed in the panel, written into settings.txt; the rest of the file stays as it is
local function keepSetting(k, v)
    SET[k] = v
    local L, there = {}, false
    local f = io.open(MODDIR .. "settings.txt", "r")
    if f then
        for line in f:lines() do
            line = line:gsub("\r$", "")
            if line:match("^%s*" .. k .. "%s*=") then line, there = k .. " = " .. v, true end
            L[#L + 1] = line
        end
        f:close()
    end
    if not there then L[#L + 1] = k .. " = " .. v end
    return writeLines(MODDIR .. "settings.txt", L)
end
FOUND.autoOn = autoOn
FOUND.foundBy = foundBy
FOUND.ask = ask
FOUND.checkFound = checkFound
FOUND.nearLoot = nearLoot
FOUND.nearMolar = nearMolar
FOUND.keepSetting = keepSetting
FOUND.wrongTicks = wrongTicks
FOUND.bagAt = bagAt
FOUND.hex8 = hex8
FOUND.each = each
FOUND.by = BY
end

-- sections: My places first (open), then the map's groups, closed until you open one or type
local function sections()
    if S.sections then return S.sections end
    local secs = { { id = "mine", label = "My places", open = true, mine = true, items = S.saved },
                   { id = "favorites", label = "Favorites", open = true, fav = true, items = S.favs } }
    local byG = {}
    for _, g in ipairs(PLACES.groups or {}) do
        local s = { id = g.id, label = g.label, open = false, items = {} }
        secs[#secs + 1] = s
        byG[g.id] = s
    end
    for _, p in ipairs(PLACES.places or {}) do
        local s = byG[p.g]
        if not s then
            s = { id = p.g, label = p.g, open = false, items = {} }
            secs[#secs + 1] = s
            byG[p.g] = s
        end
        table.insert(s.items, p)
    end
    for i, s in ipairs(secs) do
        if i > 2 then table.sort(s.items, function(a, b) return a.sort < b.sort end) end
    end
    -- Found: a ticked place leaves its group and sits in a closed drawer at the bottom, under the same
    -- heading, in the same order; unticked, it goes back
    S.drawer = { id = "found", label = "Found", open = false, drawer = true }
    for i, s in ipairs(secs) do
        if i > 2 then s.found = { id = s.id .. "-found", label = s.label, open = true, parent = S.drawer, twin = s } end
    end
    S.sections = secs
    return secs
end

local function sized(tree, w, width, height)
    local sb = new("/Script/UMG.SizeBox", tree)
    if width then sb:SetWidthOverride(width) end
    if height then sb:SetHeightOverride(height) end
    sb:SetContent(w)
    return sb
end

-- one heading, made once per group
local function headRow(tree, s)
    local row = box(tree, COL.clear, M(8, 7, 10, 5), 6)
    pcall(function() row:SetVisibility(0) end)
    local hb = new("/Script/UMG.HorizontalBox", tree)
    row:SetContent(hb)
    local arrow = text(tree, "+", 14, COL.accent, true)   -- + closed, – open: Roboto has no ▸ ▾ (0.2.0 showed a box)
    hadd(hb, sized(tree, arrow, 18), nil)
    hadd(hb, text(tree, string.upper(s.label), 13, COL.accent, true), M(4, 0, 0, 0), true)
    local count = text(tree, "", 12, COL.muted)
    hadd(hb, count, M(8, 0, 0, 0))
    return { w = row, arrow = arrow, count = count }
end

local function hintRow(tree, msg)
    local row = box(tree, COL.clear, M(14, 2, 10, 8), 6)
    row:SetContent(wrapped(text(tree, msg, 13, COL.dim)))
    return { w = row }
end

-- an empty row of a group: bind() gives it a place to show, and another one when the list changes. Rows are made once and
-- reused, so ticking a place or typing never rebuilds the list (up to 0.2.1 every tick rebuilt every row)
local function emptyRow(tree, s)
    local row = box(tree, COL.clear, M(10, 6, 10, 6), 6)
    local hb = new("/Script/UMG.HorizontalBox", tree)
    row:SetContent(hb)
    local r = { w = row }
    if s.mine then
        hadd(hb, sized(tree, text(tree, "●", 12, COL.orange), 22), M(0, 0, 8, 0))
    else
        local tb = box(tree, COL.field, M(0, 0), 4)
        local mark = text(tree, "", 15, COL.accent, true)
        pcall(function() tb:SetHorizontalAlignment(2); tb:SetVerticalAlignment(2) end)
        tb:SetContent(mark)
        pcall(function() tb:SetVisibility(0) end)
        hadd(hb, sized(tree, tb, 22, 22), M(0, 0, 8, 0))
        r.tick, r.mark = tb, mark
    end
    local col = new("/Script/UMG.VerticalBox", tree)
    r.name = wrapped(text(tree, "", 16, COL.text))
    vadd(col, r.name)
    r.sub = wrapped(text(tree, "", 12, COL.muted))
    vadd(col, r.sub)
    -- what to know before you go, in red under the name: UNDER WATER (suit up), IN MID-AIR, who else is there. Beside it, two
    -- of them left no room for the name
    r.water = wrapped(text(tree, "", 11, COL.bad, true))
    vadd(col, r.water, M(0, 1, 0, 0))
    hadd(hb, col, nil, true)                       -- the name takes what the labels leave, and wraps in it
    r.right = text(tree, "", 12, COL.muted)
    hadd(hb, r.right, M(10, 0, 0, 0))
    if not s.mine then
        local sb = box(tree, COL.clear, M(4, 0), 4)
        r.starText = text(tree, "☆", 17, COL.dim)
        sb:SetContent(r.starText)
        pcall(function() sb:SetVisibility(0) end)
        hadd(hb, sb, M(6, 0, 0, 0))
        r.star = sb
        r.fav = s.fav
    end
    if s.mine then
        local del = box(tree, COL.clear, M(7, 0), 4)
        del:SetContent(text(tree, "×", 17, COL.dim, true))
        pcall(function() del:SetVisibility(0) end)
        hadd(hb, del, M(6, 0, 0, 0))
        r.del = del
    end
    return r
end

local function show(w, on, as) pcall(function() w:SetVisibility(on and (as or 0) or 1) end) end

local function bind(r, p)
    if r.waterOn == nil then show(r.water, false); r.waterOn = false end       -- a new row
    if r.p ~= p then
        r.p = p
        -- among the favorites there is no heading to say what it is: the name, and its area under it
        local title, sub = p.title or p.n, p.sub or false
        if r.fav then title, sub = p.n, p.a or false end
        setText(r.name, title)
        if r.subOn ~= sub then
            if sub then setText(r.sub, sub) end
            show(r.sub, sub, 3)
            r.subOn = sub
        end
        local says = p.water and "UNDER WATER" or (p.air and "IN MID-AIR") or false
        if p.tag then says = (says and (says .. "  ·  ") or "") .. p.tag end       -- who else is there
        if r.waterOn ~= says then
            if says then setText(r.water, says) end
            show(r.water, says, 3)
            r.waterOn = says
        end
        setText(r.right, (p.s and (p.s .. "   ") or "") .. (p.u and "underground   " or "") .. whereText(p))
    end
    if r.tick then
        local on = FOUND.foundBy(p)
        -- found places MOVE to the Found drawer; never dimmed or struck through (the GamesOMG panel standard)
        if r.on ~= on then setText(r.mark, on and "✓" or "", on == "game" and COL.good or COL.accent); r.on = on end   -- green: the game's
    end
    if r.star then
        local on = S.isFav[placeKey(p)] == true
        if r.starOn ~= on then setText(r.starText, on and "★" or "☆", on and COL.accent or COL.dim); r.starOn = on end
    end
    if not r.shown then show(r.w, true); r.shown = true end
end

local PANEL_W, SHUT = 460, 520          -- width; the slot's x when slid out of sight (alignment = its right edge)
local UI_HINT = "Enter go  ·  ↑ ↓ pick  ·  ← → fold  ·  Esc close"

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
    edit:SetHintText(FText("Paste a /tp line, or type a place"))   -- one that fits the box (0.2.0's was cut off)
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

    -- after a death, on top of everything else in the panel until it is used
    local deathBtn = box(tree, COL.btn, M(14, 8), 6)
    deathBtn:SetContent(text(tree, SET.BackKey .. "  Back to where you died", 14, COL.accent, true))
    vadd(vb, deathBtn, M(0, 0, 0, 6))
    pcall(function() deathBtn:SetVisibility(1) end)

    local status = wrapped(text(tree, UI_HINT, 12, COL.dim))
    vadd(vb, status, M(2, 2, 0, 6))

    local list = new("/Script/UMG.ScrollBox", tree)
    vadd(vb, list, M(0, 0, 0, 8), true)
    local autoBtn = box(tree, COL.clear, M(2, 5, 10, 5), 6)
    local ah = new("/Script/UMG.HorizontalBox", tree)
    autoBtn:SetContent(ah)
    local ab = box(tree, COL.field, M(0, 0), 4)
    local autoMark = text(tree, FOUND.autoOn() and "✓" or "", 15, COL.good, true)
    pcall(function() ab:SetHorizontalAlignment(2); ab:SetVerticalAlignment(2); ab:SetVisibility(3) end)
    ab:SetContent(autoMark)
    hadd(ah, sized(tree, ab, 22, 22), M(0, 0, 8, 0))
    hadd(ah, text(tree, "Tick off what I've already collected", 14, COL.muted), nil, true)
    pcall(function() autoBtn:SetVisibility(0) end)
    vadd(vb, autoBtn, M(0, 0, 0, 2))
    -- hand ticks the save doesn't have, put back in the list: two presses, and one to undo it
    -- the words stand ABOVE the buttons: under them they pushed the button up as they grew, and the second press missed it
    local matchNote = wrapped(text(tree, "", 12, COL.dim))
    vadd(vb, matchNote, M(2, 2, 0, 4))
    local mh = new("/Script/UMG.HorizontalBox", tree)
    vadd(vb, mh, M(0, 0, 0, 10))
    local matchBtn = box(tree, COL.btn, M(14, 6), 6)
    local matchText = text(tree, "Match my save", 14, COL.text, true)
    matchBtn:SetContent(matchText)
    pcall(function() matchBtn:SetVisibility(0) end)
    hadd(mh, matchBtn, M(0, 0, 8, 0))
    local undoBtn = box(tree, COL.btn, M(14, 6), 6)
    local undoText = text(tree, "", 14, COL.text, true)
    undoBtn:SetContent(undoText)
    pcall(function() undoBtn:SetVisibility(1) end)
    hadd(mh, undoBtn)
    vadd(vb, wrapped(text(tree, "Copy Teleport on any pin at\ngamesomg.com/grounded-2-map", 12, COL.dim)), M(2, 0, 0, 0))
    return { autoBtn = autoBtn, autoMark = autoMark, w = w, tree = tree, slot = slot, edit = edit, status = status, list = list, saveBtn = saveBtn, backBtn = backBtn, backText = backText, deathBtn = deathBtn,
        matchBtn = matchBtn, matchText = matchText, undoBtn = undoBtn, undoText = undoText, matchNote = matchNote, btnC = {} }
end

-- the list: one heading and one empty body per group; rows come when a group is shown
local HINT_MINE = "Type a name above and press Save here (or just press it)."
local function addSection(s)
    local ui = S.ui
    s.hw = headRow(ui.tree, s)
    s.body = new("/Script/UMG.VerticalBox", ui.tree)
    s.pool, s.want = {}, 0
    s.show = s.show or {}          -- refresh() may have worked it out just before making the drawer's headings
    ui.list:AddChild(s.hw.w)
    if s.mine then S.hintW = hintRow(ui.tree, HINT_MINE); ui.list:AddChild(S.hintW.w) end
    ui.list:AddChild(s.body)
end

local function buildList()
    S.ui.list:ClearChildren()
    S.vis, S.sel, S.hovered, S.queue = {}, 0, nil, {}
    local secs = sections()
    for _, s in ipairs(secs) do addSection(s); if s.found then s.found.hw = nil end end
    addSection(S.drawer)
end

-- the drawer's own headings are made the first time it has to show them
local function buildDrawer()
    for _, s in ipairs(sections()) do
        if s.found and not s.found.hw then addSection(s.found) end
    end
end

-- the widget of a line of the list: a heading's, the hint's, or the row its group has made for it (nil: not made yet)
local function rowOf(it)
    if it.head then return it.sec.hw end
    if it.hint then return S.hintW end
    return it.sec.pool[it.i]
end

local function makeRow(s)
    local r = emptyRow(S.ui.tree, s)
    s.pool[#s.pool + 1] = r
    s.body:AddChildToVerticalBox(r.w)
    bind(r, s.show[#s.pool])
end

-- rows a group still has to make, a few per frame, so opening a long one never holds the game up
local function makeSome()
    local t = os.clock()
    while S.queue[1] do
        local s = S.queue[1]
        if #s.pool >= s.want then table.remove(S.queue, 1)
        else
            makeRow(s)
            if os.clock() - t > 0.004 then return end
        end
    end
end

local function buildToast(pc)
    local w = makeHost(pc)
    local tree = w.WidgetTree
    local canvas = new("/Script/UMG.CanvasPanel", tree)
    tree.RootWidget = canvas
    local b = box(tree, COL.panel, M(18, 10), 10)
    centre(canvas, b, nil, nil, 0.0, 90)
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

-- ── the list: what shows, selection, hover ──────────────────────────────────────────────────────────────────────────
local function paint()
    for i, it in ipairs(S.vis) do
        local r = rowOf(it)
        if r then
            local c = (i == S.sel) and COL.sel or (it == S.hovered and COL.hover or COL.clear)
            if (r.painted or COL.clear) ~= c then r.w:SetBrushColor(c); r.painted = c end
        end
    end
end

-- a line of the list into view; its row is made now if it is still waiting
local function reveal(it)
    if not it then return end
    if it.i then while #it.sec.pool < it.i do makeRow(it.sec) end end
    local r = rowOf(it)
    if r then pcall(function() S.ui.list:ScrollWidgetIntoView(r.w, false, 0, 24.0) end) end
end

local MOST = 200        -- rows shown while you type; more than that and one more letter is quicker than scrolling
local FIRST = 24        -- rows made at once (a screenful); the rest follow a few per frame

local function refresh(q)
    q = (q or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local filt = q ~= "" and not q:match("^/?tp%s")
    local words = {}
    if filt then for w in q:gmatch("%S+") do words[#words + 1] = w end end
    local function hit(p)
        if not filt then return true end
        local k = p.key or p.n:lower()
        for _, w in ipairs(words) do if not k:find(w, 1, true) then return false end end
        return true
    end
    local secs = sections()
    local d = S.drawer
    d.total, d.match = 0, 0
    for _, s in ipairs(secs) do
        local f = s.found
        s.total, s.match, s.show = 0, 0, {}
        s.favs, s.favFound = 0, 0
        if f then f.total, f.match, f.show = 0, 0, {} end
        for _, p in ipairs(s.items) do
            if f and S.isFav[placeKey(p)] then             -- it sits in Favorites, found or not; its group still counts it
                s.favs = s.favs + 1
                if FOUND.foundBy(p) then s.favFound = s.favFound + 1 end
            else
                local t = (f and FOUND.foundBy(p)) and f or s
                t.total = t.total + 1
                if hit(p) then t.match = t.match + 1; t.show[t.match] = p end
            end
        end
        if f then d.total, d.match = d.total + f.total, d.match + f.match end
    end
    local function isOpen(s) return (filt and s.match > 0) or ((not filt) and s.open) end
    if isOpen(d) and d.total > 0 then buildDrawer() end

    S.vis, S.queue, S.cut = {}, {}, 0
    S.hovered = nil
    local left, now = filt and MOST or math.huge, FIRST
    local function lay(s, headOn, count, open)
        if not s.hw then return end                       -- a drawer heading that was never needed
        show(s.hw.w, headOn)
        if headOn then
            setText(s.hw.count, count)
            setText(s.hw.arrow, open and "–" or "+")
            S.vis[#S.vis + 1] = { head = true, sec = s }
        end
        if s.mine then
            local hint = headOn and open and (not filt) and #s.items == 0
            show(S.hintW.w, hint, 3)
            if hint then S.vis[#S.vis + 1] = { hint = true, sec = s } end
        end
        if s.drawer then return end
        local n = (headOn and open) and math.min(#s.show, left) or 0
        if headOn and open then S.cut = S.cut + #s.show - n end
        left = left - n
        s.want = n
        show(s.body, n > 0, 4)
        for i = 1, n do
            if not s.pool[i] and now > 0 then now = now - 1; makeRow(s)
            elseif s.pool[i] then bind(s.pool[i], s.show[i]) end
            S.vis[#S.vis + 1] = { p = s.show[i], sec = s, i = i }
        end
        if n > 0 then
            for i = n + 1, #s.pool do local r = s.pool[i]; if r.shown then show(r.w, false); r.shown = false end end
            if #s.pool < n then S.queue[#S.queue + 1] = s end
        end
    end
    for _, s in ipairs(secs) do
        local f = (s.found and s.found.total or 0) + s.favFound
        -- Favorites belongs to My places: folded away with it, and not there at all until something has a star
        lay(s, (filt and s.match > 0) or ((not filt) and (s.mine or (s.total > 0 and (not s.fav or secs[1].open)))),
            filt and (s.match .. " matching") or ((s.mine or s.fav) and tostring(s.total) or (f .. " / " .. (s.total + s.favs + (s.found and s.found.total or 0)) .. " found")), isOpen(s))
    end
    lay(d, d.total > 0 and ((not filt) or d.match > 0), filt and (d.match .. " matching") or tostring(d.total), isOpen(d))
    for _, s in ipairs(secs) do
        local f = s.found
        if f then lay(f, isOpen(d) and ((filt and f.match > 0) or ((not filt) and f.total > 0)), filt and (f.match .. " matching") or tostring(f.total), isOpen(f)) end
    end
    if filt then
        -- Enter goes to the place whose NAME you typed, even from the Found drawer, before a place that only shares its
        -- area ("pergola" with Pergola found picked Crow's Nest, in Pergola Area, in 0.2.0). An outpost or a wonder goes
        -- before a disk or a note of the same name
        local best, rank = 0, 0
        for i, it in ipairs(S.vis) do
            if it.p then
                local n = it.p.n:lower()
                local k = n:find(q, 1, true) and ((it.sec.mine or OWN[it.p.g]) and 4 or 3) or ((it.p.title or ""):lower():find(q, 1, true) and 2 or 1)
                if k > rank then best, rank = i, k end
            end
        end
        S.sel = best
    elseif S.wasFilt or S.sel > #S.vis then
        S.sel = S.wasFilt and 0 or #S.vis           -- the box is empty again: nothing is picked
    end
    S.wasFilt = filt
    paint()
    if filt and S.sel > 0 and S.ui then reveal(S.vis[S.sel]) end
end

local function status(msg, colour)
    if not S.ui then return end
    if not msg and S.cut > 0 then msg = "Showing the first " .. MOST .. ". Type more to narrow it down." end
    setText(S.ui.status, msg or UI_HINT, colour or COL.dim)
end

local function ticksWord(n) return n .. (n == 1 and " tick" or " ticks") end
local MATCH_HINT = "Removes ticks for things you haven't collected."
local function showMatch(msg, colour)
    if not S.ui then return end
    setText(S.ui.matchText, S.arm and ("Yes, remove " .. ticksWord(S.arm.n)) or "Match my save", S.arm and COL.accent or COL.text)
    local undo = S.matched and not S.arm
    if undo then setText(S.ui.undoText, "Bring " .. #S.matched .. " back") end
    show(S.ui.undoBtn, undo)
    setText(S.ui.matchNote, msg or MATCH_HINT, colour or COL.dim)
end
local function disarm()
    if S.arm then S.arm = nil; showMatch() end
end

-- ── /tp lines ───────────────────────────────────────────────────────────────────────────────────────────────────────
local function parseTp(s)
    s = (s or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local body = s:match("^/?[Tt][Pp]%s+(.+)$")
    if not body then return nil end
    local n = {}
    for t in body:gmatch("[^%s,]+") do
        local v = tonumber(t)
        if not v then return nil, "That line has something that isn't a number in it." end
        n[#n + 1] = v
    end
    if #n < 3 or #n > 4 then return nil, "A /tp line is three numbers (and an optional facing): /tp X Y Z" end
    if math.abs(n[1]) > 400000 or math.abs(n[2]) > 400000 or math.abs(n[3]) > 120000 then
        return nil, "Those numbers are outside the yard. Copy the line again from the map."
    end
    return { x = n[1], y = n[2], z = n[3], yaw = n[4] }
end

-- what stands at a spot: the place whose landing it is, else the nearest within reach. own = true (naming a saved spot)
-- prefers a place with a name of its own over the molar or the chest beside it
local function nearestName(x, y, z, radius, own)
    local best, d2, named, n2 = nil, (radius or 1500) ^ 2, nil, (radius or 1500) ^ 2
    for _, p in ipairs(PLACES.places or {}) do
        local dx, dy, dz = p.x - x, p.y - y, (p.z - z) * 2
        local d = dx * dx + dy * dy + dz * dz
        if d < d2 then best, d2 = p, d end
        if own and OWN[p.g] and d < n2 then named, n2 = p, d end
    end
    best = named or best
    return best and nameOf(best) or nil
end

-- ── open / close: slides in from the right; hidden, never removed (off screen the engine frees it: 11-20) ───────────
S.anim, S.slideX = nil, SHUT
local function slideTo(target, after)
    S.anim = { from = S.slideX or SHUT, to = target, t = 0, n = 9, after = after }
end

local function gameInput(pc)
    pcall(function() wbl():SetInputMode_GameOnly(pc, false) end)
    pcall(function() pc.bShowMouseCursor = S.prevCursor end)
end

local function closePanel()
    if not S.open then return end
    disarm()
    S.open = false
    local pc = UEHelpers.GetPlayerController()
    if pc and pc:IsValid() then gameInput(pc) end
    slideTo(SHUT, function() pcall(function() S.ui.w:SetVisibility(1) end) end)
end

local function openPanel()
    local pc, p = pawnOf()
    if not p then toast("Load into a world first.", COL.bad); return end
    local cursorOn = false
    pcall(function() cursorOn = pc.bShowMouseCursor end)
    if cursorOn and not S.anim then toast("Close the game's menu first, then press " .. SET.PanelKey .. ".", COL.muted); return end
    useWorld()
    if S.ui and not (alive(S.ui.w) and alive(S.ui.edit) and alive(S.ui.list) and alive(S.ui.slot)) then S.ui = nil end
    if not S.ui then
        local ok, ui = pcall(buildPanel, pc)
        if ok then
            S.ui = ui
            ok, ui = pcall(buildList)
        end
        if not ok then
            log("panel UI failed: " .. tostring(ui))
            S.ui = nil
            toast("The panel couldn't open on this game build: see the mod's log.", COL.bad, 6)
            return
        end
        S.slideX = SHUT
    end
    S.prevCursor = false
    if not S.ui.w:IsInViewport() then S.ui.w:AddToViewport(900) end
    S.ui.w:SetVisibility(4)                            -- SelfHitTestInvisible: its rows take the mouse
    S.open = true
    S.ui.edit:SetText(FText(""))
    S.lastText = ""
    if S.tick - (S.asked or -100) > 10 then FOUND.checkFound() end
    refresh("")
    if (S.fresh or 0) > 0 then status(S.fresh .. " you've already collected went to Found.", COL.good) else status() end
    S.fresh, S.arm = 0, nil
    showMatch()
    show(S.ui.deathBtn, S.death ~= nil)
    setText(S.ui.backText, S.death and "Back" or (SET.BackKey .. "  Back"))     -- the key goes to the death first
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
    -- still standing where the last trip landed (within 5 m): Back can say where that was
    local n = nil
    local L = S.lastDest
    if L and (L.x - l.X) ^ 2 + (L.y - l.Y) ^ 2 + (L.z - l.Z) ^ 2 < 500 * 500 then n = L.n end
    return { x = l.X, y = l.Y, z = l.Z, yaw = yaw, n = n }
end

local function move(pc, p, x, y, z, yaw)
    local loc = v3(x, y, z)
    local rot = { Pitch = 0.0, Yaw = (yaw or 0) + 0.0, Roll = 0.0 }
    local auth = true
    pcall(function() auth = p:HasAuthority() end)
    local ok, ret
    if auth then
        ok, ret = pcall(function() return p:TeleportToNocheck(loc, rot) end)
        if not ok or ret == false then
            log("TeleportToNocheck " .. (ok and "returned false" or ("failed: " .. tostring(ret))) .. "; trying K2_TeleportTo")
            ok, ret = pcall(function() return p:K2_TeleportTo(loc, rot) end)
        end
    else
        -- a co-op guest asks the host, the way the game's own teleporters do (untested with a second player)
        ok, ret = pcall(function() p:ServerRequestTeleport(loc, rot) end)
        if ok then ret = true end
    end
    if ok and ret ~= false and yaw then
        pcall(function() pc:SetControlRotation(rot) end)
    end
    return ok and ret ~= false, ret
end

-- Nothing hurts you from the jump until 5 s after you stand there: held, you can't move, and what lives there can bite
-- (0.4.1 left you to it). It's the engine's own switch on your character. Whatever ends the trip, it goes back on; found off
-- already (god mode), it's somebody else's and left alone. A guest's own switch may not count: the host decides (not tested)
local SAFE = 50
local function canBeHurt(p)
    local ok, v = pcall(function() return p.bCanBeDamaged end)
    if ok then return v end
end
local function setHurt(p, on) pcall(function() p.bCanBeDamaged = on end) end

local function uncover()
    local C = S.cover
    S.cover = nil
    if C and alive(C.p) then setHurt(C.p, true); log("you can be hurt again") end
end

local function cover(p)
    local name = p:GetFullName()
    if S.cover and S.cover.name ~= name then uncover() end
    if not S.cover then
        local was = canBeHurt(p)
        if was == false then return end
        if was then setHurt(p, false) end
        if canBeHurt(p) ~= false then                  -- the trip goes on without it
            if was then setHurt(p, true) end
            if not S.noCover then S.noCover = true; log("this game build doesn't let the mod keep you from harm on a trip") end
            return
        end
        S.cover = { p = p, name = name }
    end
    S.cover.left = SAFE
end

-- every tick, before anything that could go wrong: it always runs out. watch() winds it up again while the trip holds you
local function coverTick()
    local C = S.cover
    if not C then return end
    local _, p = pawnOf()
    if not (p and alive(C.p)) or p:GetFullName() ~= C.name or healthOf(p) == 2 then uncover(); return end
    if C.back and movementMode(p) == 0 then C.left = SAFE              -- sent home: held there too while it loads
    else C.back, C.left = nil, C.left - 1 end
    if C.left <= 0 then uncover()
    elseif canBeHurt(p) then setHurt(p, false) end     -- the game put it back on
end

local function teleport(dest, isBack, isDeath)
    local pc, p = pawnOf()
    if not p then toast("Load into a world first.", COL.bad); return false end
    if not isPlayerChar(p) then toast("Get off your mount or out of the buggy first.", COL.bad); return false end
    if S.pending then toast("Still landing. One second.", COL.muted); return false end
    local from = hereOf(pc, p)
    cover(p)
    local ok, why = move(pc, p, dest.x, dest.y, dest.z, dest.yaw)
    if not ok then
        uncover()
        log("teleport refused: " .. tostring(why))
        toast("The game refused that teleport.", COL.bad)
        return false
    end
    S.pending = { dest = dest, from = from, prevBack = S.back, t = 0, phase = "hold", fall = 0, stood = 0, pawn = p:GetFullName(), isBack = isBack, isDeath = isDeath }
    -- Back survives a death: going to where you died keeps the spot you had; with none, it is where you came back to life
    if not (isDeath and S.back) then S.back = from end
    log(string.format("teleport to %s (%.0f %.0f %.0f) from (%.0f %.0f %.0f)", dest.n or "?", dest.x, dest.y, dest.z, from.x, from.y, from.z))
    toast(isBack and "Going back…" or ("Going to " .. (dest.n or "the spot you copied") .. "…"), COL.text, 30)
    return true
end

local function goToDeath()
    if S.open then closePanel() end
    local d = S.death
    if not d then return false end
    teleport({ x = d.x, y = d.y, z = d.z, yaw = d.yaw, n = "where you died" }, false, d)
    return true
end

local function goBack()
    if S.open then closePanel() end
    if not S.back then toast("Nowhere to go back to yet. Teleport somewhere first.", COL.muted); return end
    local b = S.back
    teleport({ x = b.x, y = b.y, z = b.z, yaw = b.yaw, n = b.n }, true)
end

-- a window of the game's own is up (a note, the backpack, the map): taking the keyboard back from it would leave it stuck open
local function gameWindow(pc)
    local on = false
    pcall(function() on = pc.bShowMouseCursor == true end)
    return on and not S.open
end
local function refocus(pc)
    if gameWindow(pc) then return end
    pcall(function() wbl():SetInputMode_GameOnly(pc, false) end)
end

-- the landing guard, every tick (100 ms) while a teleport is pending
local function watch()
    local P = S.pending
    if not P then return end
    local pc, p = pawnOf()
    P.t = P.t + 1
    if not p or p:GetFullName() ~= P.pawn or healthOf(p) == 2 then
        -- died or reloaded mid-trip: nothing to judge, and "Going to ..." comes off the screen
        S.pending = nil
        S.toastLeft = math.min(S.toastLeft, 1)
        return
    end
    local mode = movementMode(p)
    local falls = falling(p, mode)
    local z = p:K2_GetActorLocation().Z
    if S.cover and (mode == 0 or (falls and P.stood == 0)) then S.cover.left = SAFE end     -- the 5 s start once you stand there
    local function bad(why)
        log("landing failed (" .. why .. "): back to the start")
        S.pending = nil
        local f = P.from
        move(pc, p, f.x, f.y, f.z, f.yaw)
        if S.cover then S.cover.left, S.cover.back = SAFE, true end
        S.back = P.prevBack
        refocus(pc)
        toast("That spot didn't hold, so you're back where you were.", COL.bad, 5)
    end
    if P.phase == "hold" then
        -- the game holds you (movement mode None) while the area streams in, then lets go
        if mode ~= 0 then
            P.phase, P.t = "settle", 0
            refocus(pc)
        elseif P.t > 300 then
            bad("the area never finished loading")
        end
    else
        if falls then P.fall = P.fall + 1 else P.fall = 0 end
        if not falls and mode ~= 0 then P.stood = P.stood + 1 end
        if (z < P.dest.z - 1500 or P.fall > 30) and (P.again or 0) < 2 then
            -- far trips: the game let go before the ground there had loaded (12-14, a molar at the Croquet Court took three
            -- presses). It is loading now, so straight back up instead of home
            P.again = (P.again or 0) + 1
            log(string.format("fell to z %.0f, the ground wasn't there yet: once more (%d)", z, P.again))
            pcall(function() p.CharacterMovement:StopMovementImmediately() end)
            move(pc, p, P.dest.x, P.dest.y, P.dest.z, P.dest.yaw)
            P.phase, P.t, P.fall, P.stood = "hold", 0, 0, 0
        elseif z < P.dest.z - 1500 or P.fall > 30 then
            pcall(function() p.CharacterMovement:StopMovementImmediately() end)
            bad(string.format("falling: z %.0f, %d ticks", z, P.fall))
        elseif P.t >= 15 and (not falls or P.stood >= 5) then
            -- (still falling: not there yet. Half a second on your feet and then off the edge is you, not the spot)
            S.pending = nil
            local here = p:K2_GetActorLocation()
            S.lastDest = { x = here.X, y = here.Y, z = here.Z, n = P.dest.n }
            if P.isDeath then
                if S.death == P.isDeath then keepDeath(nil) end        -- gone back: done with it. A newer one stays
                toast("You're where you died.  " .. SET.BackKey .. " takes you back.", COL.good, 4)
            elseif P.isBack then
                toast((P.dest.n and ("Back at " .. P.dest.n) or "Back where you were") .. ".  " .. SET.BackKey .. " swaps again.", COL.good, 4)
            else
                if P.dest.tip then                 -- something you can't see from here
                    toast("You're at " .. (P.dest.n or "the spot you copied") .. ".  " .. P.dest.tip, COL.accent, 10)
                elseif P.dest.water then
                    toast("You're at " .. (P.dest.n or "the spot you copied") .. ", under water: suit on?  " .. SET.BackKey .. " takes you back.", COL.accent, 6)
                else
                    toast("You're at " .. (P.dest.n or "the spot you copied") .. ".  " .. SET.BackKey .. " takes you back.", COL.good, 4)
                end
            end
        end
    end
end

-- ── seeing a death ──────────────────────────────────────────────────────────────────────────────────────────────────
-- The game's own word for it: HealthComponent.HealthState (0 alive, 1 down, 2 dead) of the character you play. The spot to
-- come back to is worked out there and then, while the ground around it is still loaded: beside your pack, not on it.
local function ground(pc, x, y, z1, z2)
    local hit, c = {}, { R = 0, G = 0, B = 0, A = 0 }
    local ok, was = pcall(function()
        return UEHelpers.GetKismetSystemLibrary():LineTraceSingle(pc, v3(x, y, z1), v3(x, y, z2), 0, false, {}, 0, hit, true, c, c, 0.0)
    end)
    if ok and was then return hit.ImpactPoint.Z, hit.ImpactNormal.Z end
end
local function clear(pc, a, b)
    local hit, c = {}, { R = 0, G = 0, B = 0, A = 0 }
    local ok, was = pcall(function()
        return UEHelpers.GetKismetSystemLibrary():LineTraceSingle(pc, v3(a.x, a.y, a.z), v3(b.x, b.y, b.z), 0, false, {}, 0, hit, true, c, c, 0.0)
    end)
    return ok and not was
end
local function facing(from, to) return math.deg(math.atan(to.y - from.y, to.x - from.x)) end

-- where to stand for a thing at spot a (feet height): first a place you walked over yourself shortly before, 2.5 to 12 m
-- away at its level with a clear line to it; else a floor found on rings round it; else the last ground you stood on
local function beside(pc, a, trail, blind)
    local eye = { x = a.x, y = a.y, z = a.z + 60 }
    if not blind then
        for i = #trail, 1, -1 do
            local t = trail[i]
            local d = math.sqrt((t.x - a.x) ^ 2 + (t.y - a.y) ^ 2)
            if i <= #trail - 2 and d >= 250 and d <= 1200 and math.abs(t.z - 100 - a.z) < 300
                and clear(pc, { x = t.x, y = t.y, z = t.z + 60 }, eye) then
                return { x = t.x, y = t.y, z = t.z + 5, yaw = facing(t, a) }, "ground you walked"
            end
        end
        for _, rad in ipairs({ 250, 400, 600 }) do
            for deg = 0, 315, 45 do
                local x, y = a.x + rad * math.cos(math.rad(deg)), a.y + rad * math.sin(math.rad(deg))
                local z, n = ground(pc, x, y, a.z + 250, a.z - 300)
                if z and n >= 0.75 and not ground(pc, x, y, z + 30, z + 230) and clear(pc, { x = x, y = y, z = z + 160 }, eye) then
                    return { x = x, y = y, z = z + 105, yaw = facing({ x = x, y = y }, a) }, "floor beside it"
                end
            end
        end
    end
    local t = trail[math.max(1, #trail - 2)] or trail[#trail]      -- a second back from the edge
    if t then return { x = t.x, y = t.y, z = t.z + 5, yaw = facing(t, a) }, "last ground you stood on" end
    return nil
end

-- your pack, if the world drops one: the one nearest to where you died. The character only says what KIND of pack it leaves
-- (DeathLootBag is a class; asked where it is, the game crashes: 12-13), so the packs of that kind are looked through
local function packNear(me, a)
    local kind = "BP_Backpack_Player_C"
    pcall(function() kind = me.DeathLootBag:GetFName():ToString() end)
    local best, d2 = nil, 3000 ^ 2
    for _, o in ipairs(FindAllOf(kind) or {}) do
        pcall(function()
            if not (alive(o) and o:IsA("/Script/Maine.LootBag")) then return end
            local l = o:K2_GetActorLocation()
            local d = (l.X - a.x) ^ 2 + (l.Y - a.y) ^ 2 + (l.Z - a.z) ^ 2
            if d < d2 then best, d2 = { x = l.X, y = l.Y, z = l.Z }, d end
        end)
    end
    return best, d2 < 500 ^ 2
end

local function lifeTick()
    local pc, p = pawnOf()
    if not pc then return end
    if p and isPlayerChar(p) then
        local name = p:GetFullName()
        if S.meName ~= name then                    -- a world loaded, or a new life in the same one
            local D = S.dead
            if D and D.at and not D.done then       -- you were back before the pack showed: the last ground you stood on
                local spot = beside(pc, { x = D.at.x, y = D.at.y, z = D.at.z - 100 }, S.trail, true)
                if spot then keepDeath(spot); S.tellDeath = true end
            end
            S.me, S.meName, S.trail, S.dead = p, name, {}, nil
            S.askAt, S.bags, S.sawEmpty, S.sawNone, S.flags, S.spawner = S.tick + 50, {}, {}, {}, nil, nil
            useWorld()
            if S.ui and not alive(S.ui.list) then S.ui = nil end
        end
    end
    local me = S.me
    if not alive(me) then
        return                                      -- gone with its world; a death was noted the moment it happened
    end
    if S.worldKey == "all" and S.tick % 30 == 0 then useWorld() end      -- asked before the game knew which world
    local h = healthOf(me)
    if h == nil then
        if not S.noHealth then S.noHealth = true; log("this game build doesn't say when you die: no way back to a death") end
        return
    end
    if h ~= 2 then
        local l = me:K2_GetActorLocation()
        local mode = movementMode(me)
        -- further than a fall or a jump goes in 0.1 s: a teleport, ours or the game's. The ground before it is somewhere else
        if S.at and (S.at.x - l.X) ^ 2 + (S.at.y - l.Y) ^ 2 + (S.at.z - l.Z) ^ 2 > 2000 ^ 2 then S.trail, S.fellFrom = {}, nil end
        S.at = { x = l.X, y = l.Y, z = l.Z, fall = mode == 3 }
        if mode == 3 then S.fellFrom = S.fellFrom or l.Z else S.fellFrom = nil end
        if h == 0 and not S.pending and (mode == 1 or mode == 2) and S.tick % 5 == 0 then
            local t = S.trail[#S.trail]
            if not t or (t.x - l.X) ^ 2 + (t.y - l.Y) ^ 2 + (t.z - l.Z) ^ 2 > 100 * 100 then
                S.trail[#S.trail + 1] = { x = l.X, y = l.Y, z = l.Z }
                if #S.trail > 40 then table.remove(S.trail, 1) end
            end
        end
        if h == 0 and S.dead and movementMode(me) ~= 0 then S.dead = nil end       -- the same body got up again
    elseif not S.dead then
        S.dead = { t = 0, at = S.at, fell = S.fellFrom and S.at and (S.fellFrom - S.at.z > 1000) or false }
        S.fellFrom = nil
        log(string.format("you died at %.0f %.0f %.0f%s", S.at and S.at.x or 0, S.at and S.at.y or 0, S.at and S.at.z or 0, S.dead.fell and " (a fall)" or ""))
    end
    if h == 2 and S.dead and S.dead.at and not S.dead.done then
        -- the pack appears a moment after: give it up to 3 s, then take the body's own spot
        local D = S.dead
        D.t = D.t + 1
        local pack, close = packNear(me, D.at)
        if close or D.t >= 30 then         -- one further off may be from an earlier death: yours gets the 3 s to show
            D.done = true
            local a = pack or { x = D.at.x, y = D.at.y, z = D.at.z - 100 }
            local spot, how = beside(pc, a, S.trail, false)
            if spot then
                keepDeath(spot)
                S.tellDeath = true
                log(string.format("the way back: %.0f %.0f %.0f (%s, %s)", spot.x, spot.y, spot.z, how, pack and "beside your pack" or "no pack seen"))
            else log("no safe ground near where you died: no way back to it") end
        end
    end
end

-- alive again: say it once, when you can move
local function tellDeath()
    if not (S.tellDeath and S.death) then return end
    local _, p = pawnOf()
    if p and isPlayerChar(p) and healthOf(p) == 0 and movementMode(p) ~= 0 and movementMode(p) ~= -1 then
        S.tellT = (S.tellT or 0) + 1
        if S.tellT >= 10 then
            S.tellDeath, S.tellT = false, 0
            toast("Press " .. SET.BackKey .. " to go back to where you died.", COL.accent, 15)
        end
    else S.tellT = 0 end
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
        local near = nearestName(here.x, here.y, here.z, 3000, true)
        name = near and ("Near " .. near) or ("Spot at " .. neOf(here.x, here.y))
    end
    table.insert(S.saved, 1, { n = name, x = here.x, y = here.y, z = here.z + 5, yaw = here.yaw })
    local ok = saveMine()
    sections()[1].open = true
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
    refresh(boxText())
    status("Removed: " .. p.n, COL.muted)
end

local function toggleTick(r)
    local k = placeKey(r.p)
    if FOUND.foundBy(r.p) then
        if S.auto[k] then S.ticks[k] = false else S.ticks[k] = nil end       -- put back, and the game leaves it there
    elseif S.ticks[k] == false and S.auto[k] then S.ticks[k] = nil
    else S.ticks[k] = true end
    saveTicks()
    -- it moves: into Found under its heading, or back up to its group
    local keep = S.sel
    refresh(S.lastText)
    S.sel = math.min(keep, #S.vis)
    paint()
    status((FOUND.foundBy(r.p) and "Found: " or "Back in the list: ") .. nameOf(r.p), COL.muted)
end

local function toggleFav(it)
    local p, k = it.p, placeKey(it.p)
    local on = not S.isFav[k]
    if on then table.insert(S.favs, 1, p); S.isFav[k] = true
    else
        for i, q in ipairs(S.favs) do if q == p then table.remove(S.favs, i); break end end
        S.isFav[k] = nil
    end
    local kept = saveFavs()
    refresh(S.lastText)
    if not S.wasFilt then S.sel = 0; paint() end               -- it moved: nothing is picked
    status((on and "In your Favorites: " or "Out of your Favorites: ") .. nameOf(p) .. (kept and "" or ". For this session: the file couldn't be written."), on and COL.good or COL.muted)
end

local function toggleAuto()
    local on = not FOUND.autoOn()
    local kept = FOUND.keepSetting("AutoFound", on and "on" or "off")
    FOUND.checkFound()
    S.fresh = 0
    setText(S.ui.autoMark, on and "✓" or "")
    refresh(S.lastText)
    showMatch()                                        -- "switch it on first" is out of date now
    status((on and "What you've collected goes to Found by itself." or "Only what you tick yourself is in Found now.")
        .. (kept and "" or " For this session: settings.txt couldn't be written."), COL.muted)
end

-- "Match my save". The first press only says what it would take away. The second does it, if the answer is still the same
-- (asked again then), and not within 0.8 s: a double click isn't a yes
local function matchSave()
    if FOUND.checkFound() then refresh(S.lastText) end
    S.fresh = 0
    local ids, words = FOUND.wrongTicks()
    if not ids then S.arm = nil; showMatch(words, COL.bad); return end
    if #ids == 0 then S.arm = nil; showMatch("Nothing to change: nothing you ticked is still out there, as far as the game can tell.", COL.good); return end
    local key = table.concat(ids, ",")
    if not (S.arm and S.arm.key == key) then
        S.arm = { key = key, n = #ids, at = S.tick }
        showMatch(#ids .. (#ids == 1 and " thing you ticked is" or " things you ticked are") .. " still out there: " .. words
            .. ". Press again and " .. (#ids == 1 and "it goes" or "they go") .. " back in the list.", COL.accent)
        return
    end
    if S.tick - S.arm.at < 8 then return end
    S.arm = nil
    local before = S.matched
    local ok = keepMatched(ids)                        -- the way back first: without it nothing is touched
    if ok then
        for _, id in ipairs(ids) do S.ticks[id] = nil end
        ok = saveTicks()
        if not ok then
            for _, id in ipairs(ids) do S.ticks[id] = true end
            keepMatched(before)
        end
    end
    if not ok then showMatch("The mod's folder can't be written to, so nothing was changed.", COL.bad); return end
    log("matched with the save: " .. ticksWord(#ids) .. " taken away (" .. words .. "), kept in matched-" .. S.worldKey .. ".txt")
    refresh(S.lastText)
    showMatch(ticksWord(#ids) .. " removed. " .. (#ids == 1 and "It's" or "They're") .. " back in the list.", COL.good)
end

local function bringBack()
    local ids, put = S.matched, {}
    if not ids then return end
    for _, id in ipairs(ids) do
        if S.ticks[id] == nil then S.ticks[id] = true; put[#put + 1] = id end        -- what you've done since stays as it is
    end
    if not saveTicks() then
        for _, id in ipairs(put) do S.ticks[id] = nil end
        showMatch("The mod's folder can't be written to, so nothing was changed.", COL.bad)
        return
    end
    keepMatched(nil)
    log("brought back " .. ticksWord(#put))
    refresh(S.lastText)
    showMatch(ticksWord(#put) .. (#put == 1 and " is" or " are") .. " back, as before.", COL.good)
end

local function fold(open)
    local it = S.vis[S.sel]
    if S.open and it and it.head then
        it.sec.open = open
        refresh(S.lastText)
    end
end

local function go()
    if not (S.open and S.ui) then return end
    local s = boxText()
    -- Enter can beat the 100 ms tick (type fast, Enter at once: 11-20 it went to the list's first row)
    if s ~= S.lastText then S.lastText = s; refresh(s) end
    if s:match("^%s*/?[Tt][Pp][%s]") then
        local t, err = parseTp(s)
        if not t then status(err, COL.bad); return end
        t.n = nearestName(t.x, t.y, t.z) or "the spot you copied"
        for _, q in ipairs(PLACES.places or {}) do
            if math.abs(q.x - t.x) < 2 and math.abs(q.y - t.y) < 2 then t.water, t.tip = t.water or q.water, t.tip or q.tip end
        end
        closePanel()
        teleport(t)
        return
    end
    local it = S.vis[S.sel]
    if not it or it.hint then
        status(s ~= "" and "Nothing called that. Try fewer letters, or paste a /tp line." or "Pick a place, or paste a /tp line.", COL.bad)
        return
    end
    if it.head then
        it.sec.open = not it.sec.open
        refresh(s)
        return
    end
    closePanel()
    teleport({ x = it.p.x, y = it.p.y, z = it.p.z, yaw = it.p.yaw, n = nameOf(it.p), water = it.p.water, tip = it.p.tip })
end

local function step(d)
    if not S.open or #S.vis == 0 then return end
    local i = S.sel
    repeat i = i + d until i < 1 or i > #S.vis or not S.vis[i].hint
    if i < 1 or i > #S.vis then return end
    S.sel = i
    reveal(S.vis[i])
    paint()
end

local function hov(w)
    local ok, v = pcall(function() return w:IsHovered() end)
    return ok and v == true
end

local function click()
    if not (S.open and S.ui) then return end
    if hov(S.ui.matchBtn) then matchSave(); return end
    disarm()                                           -- a click anywhere else is a no
    if S.matched and hov(S.ui.undoBtn) then bringBack(); return end
    if hov(S.ui.saveBtn) then saveHere(); return end
    if S.death and hov(S.ui.deathBtn) then goToDeath(); return end
    if hov(S.ui.backBtn) then goBack(); return end
    if hov(S.ui.autoBtn) then toggleAuto(); return end
    for i, it in ipairs(S.vis) do
        local r = rowOf(it)
        if r and not it.hint and hov(r.w) then
            S.sel = i
            if it.head then
                it.sec.open = not it.sec.open
                refresh(S.lastText)
            elseif r.tick and hov(r.tick) then
                toggleTick(it)
            elseif r.star and hov(r.star) then
                toggleFav(it)
            elseif r.del and hov(r.del) then
                deleteSaved(it.p)
            else
                paint()
                go()
            end
            return
        end
    end
end

-- ── the loops: hover, typing, the landing guard, the toast clock (100 ms); the slide (16 ms, only while it moves) ──
local function tick()
    S.tick = S.tick + 1
    coverTick()
    watch()
    lifeTick()
    tellDeath()
    if S.askAt and S.tick >= S.askAt and not S.pending then S.askAt = nil; FOUND.checkFound() end
    if alive(S.me) then FOUND.nearLoot(S.me); FOUND.nearMolar(S.me) end
    if S.gone then
        toast("Nothing left here: " .. nameOf(S.gone) .. " is in Found now.", COL.good, 6)
        if S.open then refresh(S.lastText) end
        S.gone = nil
    end
    if S.toastLeft > 0 then
        S.toastLeft = S.toastLeft - 1
        if S.toastLeft == 0 and S.toast then pcall(function() S.toast.w:SetVisibility(1) end) end
    end
    if S.open and S.ui and not alive(S.ui.edit) then S.open, S.ui = false, nil end
    if S.open and S.ui then
        local s = boxText()
        if s ~= S.lastText then
            S.lastText = s
            disarm()
            refresh(s)
            if s:match("^%s*/?[Tt][Pp][%s]") then
                local t, err = parseTp(s)
                if t then
                    local n = nearestName(t.x, t.y, t.z)
                    status("Enter to go" .. (n and (" to " .. n) or " there") .. ".", COL.good)
                elseif err then status(err, COL.bad) end
            else
                status()
            end
        end
        -- the row lit last is asked first. (The list box itself never says it is hovered: asking it lost the mouse, 12-13)
        local h, was = nil, S.hovered and rowOf(S.hovered)
        if was and hov(was.w) then h = S.hovered
        else
            for _, it in ipairs(S.vis) do
                local r = rowOf(it)
                if r and not it.hint and hov(r.w) then h = it; break end
            end
        end
        if h ~= S.hovered then S.hovered = h; paint() end
        for _, b in ipairs({ S.ui.saveBtn, S.ui.backBtn, S.ui.deathBtn, S.ui.matchBtn, S.ui.undoBtn }) do
            local c = hov(b) and COL.btnHover or COL.btn
            if S.ui.btnC[b] ~= c then S.ui.btnC[b] = c; pcall(function() b:SetBrushColor(c) end) end
        end
        local b, c = S.ui.autoBtn, hov(S.ui.autoBtn) and COL.hover or COL.clear
        if (S.ui.btnC[b] or COL.clear) ~= c then S.ui.btnC[b] = c; pcall(function() b:SetBrushColor(c) end) end
        if S.arm and S.tick - S.arm.at > 300 then disarm() end         -- half a minute without a yes
        -- something picked up since (a friend's find in co-op, a chest emptied just before): the open list follows
        if S.tick % 20 == 0 and FOUND.checkFound() then
            S.fresh = 0
            refresh(S.lastText)
        end
    end
end

local function slideTick()
    if S.queue[1] then
        if S.open and S.ui and alive(S.ui.list) then makeSome(); paint() else S.queue = {} end
    end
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
local function keyOf(name, fallback)
    local k = Key[name]
    if not k then log("unknown key '" .. tostring(name) .. "' in settings.txt; using " .. fallback); k = Key[fallback] end
    return k
end
local function onGame(fn) return function() ExecuteInGameThread(function()
    local ok, err = pcall(fn)
    if not ok then log("ERROR " .. tostring(err)) end
end) end end

RegisterKeyBind(keyOf(SET.PanelKey, "F7"), onGame(function() if S.open then closePanel() else openPanel() end end))
RegisterKeyBind(keyOf(SET.BackKey, "F8"), onGame(function()
    if gameWindow(UEHelpers.GetPlayerController()) then toast("Close the game's menu first, then press " .. SET.BackKey .. ".", COL.muted); return end
    if not goToDeath() then goBack() end
end))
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
    local okl, err = pcall(buildList)
    log("uitest: list " .. tostring(okl) .. " " .. tostring(err) .. ", sections " .. #sections())
    ui.w:AddToViewport(900)
    refresh("")
    log("uitest: closed view " .. #S.vis .. " rows (heads only + My places)")
    refresh("pergola")
    log("uitest: 'pergola' -> " .. #S.vis .. " rows, selected " .. tostring(S.vis[S.sel] and S.vis[S.sel].p and S.vis[S.sel].p.n))
    refresh("")
    ui.w:SetVisibility(1)
    toast("GamesOMG Teleport " .. VERSION .. " ui test", COL.text, 2)
end

-- the test harness, only in a test install (never in the release zip)
GOMG_TP = { uiTest = uiTest, S = S, teleport = teleport, back = goBack, open = openPanel, close = closePanel, go = go, step = step,
            toast = toast, parseTp = parseTp, pawnOf = pawnOf, move = move, movementMode = movementMode, saveHere = saveHere,
            buildList = buildList, toggleTick = toggleTick, sections = sections, makeSome = makeSome, placeKey = placeKey, goToDeath = goToDeath,
            filter = refresh, log = log, found = FOUND, toggleFav = toggleFav, toggleAuto = toggleAuto, matchSave = matchSave, bringBack = bringBack, version = VERSION, places = PLACES, findFont = findFont }
pcall(require, "dev")

log(string.format("%s loaded: %d places, %d of mine; %s opens the panel, %s goes back", VERSION,
    #(PLACES.places or {}), #S.saved, SET.PanelKey, SET.BackKey))
