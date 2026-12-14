-- GamesOMG Teleport for Subnautica 2 · UE4SS 4.0.0 Lua mod · MIT · https://gamesomg.com/subnautica-2-map/
-- Pick a place. Go there. Get back.
--   F7  opens the panel: paste a /tp line copied from a map pin (Ctrl+V, Enter), or type to find a place and press Enter.
--   F9  takes you back to where you were before your last teleport (press again to swap back).
-- (Subnautica 2 keeps F8 for its feedback form and F10 for its debug settings, so the keys are F7 and F9.)
-- Moves you with the engine's own teleport (Actor:K2_TeleportTo, which refuses a spot inside rock), K2_SetActorLocation as
-- a fallback. Watches the landing for 3 s: if the game shoves you out of the spot, it puts you back where you were. If you die in
-- those 3 s it only stops watching: the game decides where you wake up.
-- Swimming only: in a vehicle it says so and does nothing (the survey measured a swimmer's spots, not a sub's).
-- Keys and the spoiler switch live in settings.txt next to this mod's folder name.

local VERSION = "0.2.0"
local TAG = "[GamesOMG Teleport] "
local UEHelpers = require("UEHelpers")

local function log(s) print(TAG .. tostring(s) .. "\n") end

-- ── where this mod lives (settings.txt sits in the mod folder, one up from Scripts) ──────────────────────────────────
local SCRIPTS = (debug.getinfo(1, "S").source or ""):match("^@(.*[\\/])") or ""
local MODDIR = SCRIPTS:gsub("[Ss]cripts[\\/]$", "")

local SET = { PanelKey = "F7", BackKey = "F9", ShowSpoilers = "no" }
do
    local f = io.open(MODDIR .. "settings.txt", "r")
    if f then
        for line in f:lines() do
            local k, v = line:match("^%s*([%w_]+)%s*=%s*([^;#]-)%s*$")
            if k and v and v ~= "" then SET[k] = v end
        end
        f:close()
    end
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

local function v3(x, y, z) return { X = x + 0.0, Y = y + 0.0, Z = z + 0.0 } end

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

-- ── my places + ticks: plain text files next to the mod (My places hold across your saves: one sea; ticks don't) ──────
local MINE_FILE, TICK_FILE = MODDIR .. "my-places.txt", MODDIR .. "ticks.txt"
S.saved, S.ticks, S.sections = {}, {}, nil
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

local function saveTicks()
    local L = {}
    for id in pairs(S.ticks) do L[#L + 1] = id end
    table.sort(L)
    return writeLines(S.tickFile or TICK_FILE, L)
end

-- ticks are kept per save (two games share the sea, not their finds), keyed by the save slot the game loaded or started
-- the world with: the travel URL carries "?SaveSlotName=<slot>" (savegame_0 is the first save's file, savegame_0.sav)
local function slotFrom(s)
    if type(s) ~= "string" then return nil end
    local v = s:match("[?&]SaveSlotName=([^?&]+)")
    if v and v ~= "" then return v end
    return nil
end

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
    if id then id = id:gsub("[^%w_%-%.]", "_") end
    return id, via
end

local function countTicks() local n = 0; for _ in pairs(S.ticks) do n = n + 1 end; return n end

-- the loaded save's ticks. True when it changed
local function useWorld()
    local key, via = worldKey()
    key = key or "all"
    if key == S.worldKey then return false end
    S.worldKey = key
    S.tickFile = (key == "all") and TICK_FILE or (MODDIR .. "ticks-" .. key .. ".txt")
    S.ticks = readTicks(S.tickFile)
    log("save " .. key .. (via and (" (read via " .. via .. ")") or " (the game didn't say which save: one list for all)")
        .. ": " .. countTicks() .. " found")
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
local function hotHere(h)
    return string.format(h >= BURN and "The water here is %d °C. Without %s you last about 20 seconds." or "The water here is %d °C. Bring %s.", h, NEED)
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

-- what the panel shows for q (cleaned): its rows from the top, and the row Enter goes to. A row is a heading, a hint, a place
-- or "Show more"; a heading's hits hold every place that matches, its rows only the first pages of them.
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
    if drawer.total > 0 and (not filt or drawer.match > 0) then
        head(drawer, tostring(drawer.total))
        if isOpen(drawer) then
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
-- A slot holds up to four faces (a heading, a place, a hint, Show more), shows one, and is never taken out of the list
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
    backBtn:SetContent(text(tree, SET.BackKey .. "  Back", 14, COL.text, true))
    pcall(function() backBtn:SetVisibility(0) end)
    hadd(btns, backBtn)

    local status = wrapped(text(tree, UI_HINT, 12, COL.dim))
    vadd(vb, status, M(2, 2, 0, 6))

    local list = new("/Script/UMG.ScrollBox", tree)
    vadd(vb, list, M(0, 0, 0, 8), true)
    vadd(vb, wrapped(text(tree, "Copy Teleport on any pin at\ngamesomg.com/subnautica-2-map", 12, COL.dim)), M(2, 0, 0, 0))
    return { w = w, tree = tree, slot = slot, edit = edit, status = status, list = list, saveBtn = saveBtn, backBtn = backBtn, btnC = {},
             pool = {} }
end

local function buildToast(pc)
    local w = makeHost(pc)
    local tree = w.WidgetTree
    local canvas = new("/Script/UMG.CanvasPanel", tree)
    tree.RootWidget = canvas
    local b = box(tree, COL.panel, M(18, 10), 10)
    centre(canvas, b, nil, nil, 0.0, 160)          -- under the game's compass and depth, over its key prompts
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
-- the sea we know: the edge-of-world ring (build 26494769) is X -374,410..-102,625, Y 291,027..481,904, plus a margin
local SEA = { x0 = -390000, x1 = -90000, y0 = 280000, y1 = 500000, zlo = -120000, zhi = 20000 }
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
    if n[1] < SEA.x0 or n[1] > SEA.x1 or n[2] < SEA.y0 or n[2] > SEA.y1 or n[3] < SEA.zlo or n[3] > SEA.zhi then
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

local function gameInput(pc)
    pcall(function() wbl():SetInputMode_GameOnly(pc, false) end)
    pcall(function() pc.bShowMouseCursor = S.prevCursor end)
end

local function closePanel()
    if not S.open then return end
    S.open = false
    local pc = UEHelpers.GetPlayerController()
    if pc and pc:IsValid() then gameInput(pc) end
    slideTo(SHUT, function() pcall(function() S.ui.w:SetVisibility(1) end) end)
end

local function openPanel()
    local pc, p = pawnOf()
    if not p then toast("Load into a game first.", COL.bad); return end
    local cursorOn = false
    pcall(function() cursorOn = pc.bShowMouseCursor end)
    if cursorOn and not S.anim then toast("Close the game's menu first, then press " .. SET.PanelKey .. ".", COL.muted); return end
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

local function teleport(dest, isBack)
    local pc, p = pawnOf()
    if not p then toast("Load into a game first.", COL.bad); return false end
    local v = vehicleOf(p)
    if v then
        toast("Get out of " .. vehicleName(v) .. " first. " .. SET.BackKey .. " brings you back to it afterwards.", COL.bad, 5)
        return false
    end
    if not isA(p, PLAYER) and clsAny(PLAYER) then toast("Swimming only: get out of whatever you're in first.", COL.bad); return false end
    local auth = true
    pcall(function() auth = p:HasAuthority() end)
    if not auth then toast("In co-op only the host can teleport (the host's game decides where everyone is).", COL.bad, 5); return false end
    if S.pending then toast("Still arriving. One second.", COL.muted); return false end
    local from = hereOf(pc, p)
    local ok, why = move(pc, p, dest.x, dest.y, dest.z, dest.yaw)
    if not ok then
        log("teleport refused: " .. tostring(why))
        toast(why == "blocked" and "Something solid is in that spot, so you stayed put." or "The game refused that teleport.", COL.bad)
        return false
    end
    local at = p:K2_GetActorLocation()
    S.pending = { dest = dest, from = from, prevBack = S.back, t = 0, pawn = p:GetFullName(), isBack = isBack,
                  last = { x = at.X, y = at.Y, z = at.Z } }
    S.back = from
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

local function refocus(pc)
    pcall(function() wbl():SetInputMode_GameOnly(pc, false) end)
end

-- the landing guard, every tick (100 ms) for 3 s after a teleport. Swimming, you can move 1 m a tick at most, so a jump
-- of 5 m in one tick is the game moving you: its stuck rescue ("CMC stuck detected. Teleporting back to the last valid
-- location") or its push out of something solid. Either means the spot didn't hold: back where you were.
local GUARD_TICKS, JUMP = 30, 500
local function watch()
    local P = S.pending
    if not P then return end
    local pc, p = pawnOf()
    P.t = P.t + 1
    if not p or p:GetFullName() ~= P.pawn then
        -- died or reloaded mid-trip: nothing to judge
        S.pending = nil
        return
    end
    local l = p:K2_GetActorLocation()
    local step = math.sqrt((l.X - P.last.x) ^ 2 + (l.Y - P.last.y) ^ 2 + (l.Z - P.last.z) ^ 2)
    P.last = { x = l.X, y = l.Y, z = l.Z }
    if step > JUMP then
        log(string.format("landing failed: the game moved you %.0f cm in one tick (to %.0f %.0f %.0f): back to the start", step, l.X, l.Y, l.Z))
        S.pending = nil
        local f = P.from
        move(pc, p, f.x, f.y, f.z, f.yaw)
        S.back = P.prevBack
        refocus(pc)
        toast("That spot didn't hold, so you're back where you were.", COL.bad, 5)
        return
    end
    if P.t == 2 then refocus(pc) end
    if P.t >= GUARD_TICKS then
        S.pending = nil
        local M, H = P.dest.mouth, P.dest.hot
        S.lastDest = { x = l.X, y = l.Y, z = l.Z, n = M and M.n or P.dest.n }
        if P.isBack then
            toast((P.dest.n and ("Back at " .. P.dest.n) or "Back where you were") .. ".  " .. SET.BackKey .. " swaps again.", COL.good, 4)
        elseif M then
            -- not beside the thing: where it is from here, and what the water does, before the first stroke
            local far = P.dest.far
            toast("You're at " .. M.n .. "." .. (far and (" " .. P.dest.n .. ": " .. wayText(far) .. ", " .. thereText(far) .. ".") or "") .. "\n"
                .. (H and (hotHere(H) .. "  ") or "") .. SET.BackKey .. " takes you back.", COL.accent, 12)
        elseif H then
            toast("You're at " .. (P.dest.n or "the spot you copied") .. ".  " .. SET.BackKey .. " takes you back.\n" .. hotHere(H), COL.accent, 8)
        else
            local d = -l.Z / 100
            local where = "You're at " .. (P.dest.n or "the spot you copied")
            if d >= 200 then
                toast(where .. ", " .. depthOf(l.Z) .. ": watch your air.  " .. SET.BackKey .. " takes you back.", COL.deep, 6)
            else
                toast(where .. ".  " .. SET.BackKey .. " takes you back.", COL.good, 4)
            end
        end
    end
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

local function toggleTick(r)
    local k = r.e.id
    S.ticks[k] = (not S.ticks[k]) or nil
    saveTicks()
    -- it moves: into Found under its heading, or back up to its group
    refresh(S.lastText, true)
    status((S.ticks[k] and "Found: " or "Back in the list: ") .. r.e.shown, COL.muted)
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
    watch()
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
        for _, b in ipairs({ S.ui.saveBtn, S.ui.backBtn }) do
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
RegisterKeyBind(keyOf(SET.BackKey, "F9"), onGame(goBack))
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
            toggleTick = toggleTick, setOpen = setOpen, showMore = showMore, sections = sections, measure = measure, plan = plan,
            cleanQuery = cleanQuery, hoverScan = hoverScan, nameAt = nameAt, heatAt = heatAt, hotHere = hotHere, PAGE = PAGE, vehicleOf = vehicleOf, worldKey = worldKey, slotFrom = slotFrom,
            depthOf = depthOf, farText = farText, noteOf = noteOf, mouthOf = mouthOf, nameOf = nameOf, nearestName = nearestName, isA = isA, PLAYER = PLAYER,
            VEHICLE = VEHICLE, clsAny = clsAny, className = className,
            filter = refresh, log = log, version = VERSION, places = PLACES, findFont = findFont, SET = SET }
pcall(require, "dev")

log(string.format("%s loaded: %d places, %d of mine; %s opens the panel, %s goes back; spoilers %s", VERSION,
    #(PLACES.places or {}), #S.saved, SET.PanelKey, SET.BackKey, SPOILERS and "shown" or "hidden"))
