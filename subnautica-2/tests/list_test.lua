-- The mod's list, run for real in Lua 5.4 against fake_ue.lua: keys, typing and the mouse go in, and what a player would read
-- comes out of the widgets. Started by listtest.py, which sets MODE, MODDIR and FAKE. Expected answers are worked out here from
-- places.lua alone, never with the mod's own functions.
local T = dofile(FAKE)
package.path = MODDIR .. "/Scripts/?.lua"
local PL = dofile(MODDIR .. "/Scripts/places.lua")
assert(loadfile(MODDIR .. "/Scripts/main.lua"))()
local G = GOMG_TP
local S = G.S
local pass, fails = 0, {}
local function ok(c, msg) if c then pass = pass + 1 else fails[#fails + 1] = msg end end

local function key(k) T.keys[k]() end
local function ticks(n) for _ = 1, n or 1 do T.loops[100]() end end
local function typed(s) S.ui.edit.str = s; ticks(1) end
local function slide() for _ = 1, 12 do T.loops[16]() end end
local function reopen() if S.open then key("F7"); slide() end; key("F7"); slide() end
local function rowsShown() local n = 0; for _, sl in ipairs(S.ui.pool) do if sl.w.v ~= 1 then n = n + 1 end end; return n end
local function texts(i) return T.read(S.ui.pool[i].w) end
local function headRow(label)
    for i, r in ipairs(S.vis) do if r.head and not r.sec.parent and texts(i)[2] == label:upper() then return i, r end end
end
-- a click on a widget: it and everything it sits in are under the mouse
local function click(w)
    local o = w
    while o do o.hovered = true; o = o.parent end
    key("LEFT_MOUSE_BUTTON")
    T.focus = "the list"                           -- what the engine does with a click, after the mod's own key code ran (seen 12-13)
    o = w
    while o do o.hovered = false; o = o.parent end
end
local function clickRow(i) click(S.ui.pool[i].w) end
local function dist(p, h) return math.sqrt((p.x - h.X) ^ 2 + (p.y - h.Y) ^ 2 + (p.z - h.Z) ^ 2) end
local function title(p) return (p.kind and not SPOILED) and p.kind or p.n end
local function landed() ticks(35) end             -- let the landing guard finish
-- everything a search looks at in a row: for one that lands at a mouth (p.m), the mouth's words too
local function mouth(p) return p.m and PL.mouths and PL.mouths[p.m] end
local function keyText(p)
    local M = mouth(p)
    return (title(p) .. " " .. (p.a or "") .. " " .. (p.k or "") .. " " .. (p.c or "") .. (M and (" " .. M.n .. " heat tolerance") or "")):lower()
end
ticks(1)                                           -- in the game the mod has long looked round before anybody presses a key
local groupOf, byId = {}, {}
for _, g in ipairs(PL.groups) do groupOf[g.id] = { label = g.label, list = {} } end
for _, p in ipairs(PL.places) do byId[p.id] = p; table.insert(groupOf[p.g].list, p) end
local SMALL = { base = true, decor = true, supplies = true, materials = true }

if MODE == "list" then
    -- ── opening ──
    key("F7"); slide()
    ok(S.open, "F7 opens the panel")
    ok(#S.vis == #PL.groups + 2, "closed: every heading, My places and its hint, nothing else (" .. #S.vis .. ")")
    ok(T.made < 400, "opening makes few widgets, whatever the list's length (" .. T.made .. ")")
    for _, g in ipairs(PL.groups) do
        local i = headRow(g.label)
        ok(i and texts(i)[3] == "0 / " .. #groupOf[g.id].list .. " found", g.label .. ": found / all count")
    end

    -- ── each heading: nearest first, a page at a time, and Show more reaches every place once ──
    for _, g in ipairs(PL.groups) do
        local list = groupOf[g.id].list
        clickRow(headRow(g.label))
        local n, last, seen, sorted
        local function walk()
            n, last, seen, sorted = 0, -1, {}, true
            for j = headRow(g.label) + 1, #S.vis do
                local r = S.vis[j]
                if r.head then break end
                if r.p then
                    n = n + 1
                    local d = dist(r.p, T.at)
                    if d < last - 0.01 or seen[r.p.id] or r.p.g ~= g.id or texts(j)[1] ~= title(r.p) then sorted = false end
                    last = d
                    seen[r.p.id] = true
                end
            end
        end
        walk()
        ok(n == math.min(40, #list), g.label .. ": first page is " .. math.min(40, #list) .. " rows (" .. n .. ")")
        ok(sorted, g.label .. ": nearest first, right names")
        local nearer = 0
        for _, p in ipairs(list) do if not seen[p.id] and dist(p, T.at) < last - 0.01 then nearer = nearer + 1 end end
        ok(nearer == 0, g.label .. ": nothing nearer is left behind Show more (" .. nearer .. ")")
        local clicks = 0
        while clicks < 40 do
            local m
            for j = headRow(g.label) + 1, #S.vis do
                if S.vis[j].more then m = j; break end
                if S.vis[j].head then break end
            end
            if not m then break end
            ok(texts(m)[1]:find("^Show %d+ more") ~= nil, g.label .. ": the Show more row says so")
            local was = n
            clickRow(m); clicks = clicks + 1
            walk()
            ok(n == math.min(was + 40, #list), g.label .. ": Show more adds a page (" .. was .. " -> " .. n .. ")")
            ok(S.sel == m and S.vis[m] and S.vis[m].p ~= nil, g.label .. ": the pointer is on the first new row")
        end
        ok(n == #list and sorted, g.label .. ": every place once, nearest first (" .. n .. " of " .. #list .. ")")
        clickRow(headRow(g.label))
        ok(#S.vis == #PL.groups + 2, g.label .. ": folds again")
    end

    -- ── a second opening starts on first pages, and draws no new widgets ──
    clickRow(headRow("Blueprints: decor"))
    local before = T.made
    reopen()
    local n = 0
    for _, r in ipairs(S.vis) do if r.p then n = n + 1 end end
    ok(n == 40, "reopened: a heading left open shows its first page again (" .. n .. ")")
    ok(T.made == before, "reopened: rows are used again, not made again")
    ok(S.sel == 0, "reopened: nothing is picked, so Enter can't send you somewhere by accident")
    local where = T.at.X
    key("RETURN"); ok(T.at.X == where and S.open, "Enter with nothing picked stays put")

    -- ── the mouse check stays small however many rows are open ──
    for _, g in ipairs(PL.groups) do local i, r = headRow(g.label); if not r.open then clickRow(i) end end
    ok(#S.vis > 300, "every heading open at once (" .. #S.vis .. " rows)")
    T.asked = 0; ticks(10)
    ok(T.asked / 10 <= 70, "a tick asks at most 70 widgets about the mouse (" .. T.asked / 10 .. ")")
    local target = #S.vis - 2
    S.ui.pool[target].w.hovered = true
    ticks(math.ceil(#S.vis / 60) + 1)
    ok(S.hover == target, "the hover still finds a row far down the list")
    S.ui.pool[target].w.hovered = false
    ticks(1); ok(S.hover == nil, "and lets go of it")
    for _, g in ipairs(PL.groups) do clickRow(headRow(g.label)) end

    -- ── a click leaves the keyboard in the box: what you type next is a search (12-13, in the game: it went nowhere) ──
    reopen()
    clickRow(headRow("Story")); ticks(2)
    ok(T.focus == S.ui.edit, "after a click on a heading the box has the keyboard")
    typed("salvage")
    for i, r in ipairs(S.vis) do if r.more then clickRow(i); break end end
    ticks(2); ok(T.focus == S.ui.edit, "after a click on Show more too")
    T.focus = "elsewhere"; ticks(3); ok(T.focus == "elsewhere", "and it is left alone when nobody clicked")
    typed(""); clickRow(headRow("Story"))
    -- what the panel keeps in sight above the row it picked: the whole heading (33 units high in the game)
    typed("crate"); ok((T.pad or 0) >= 36, "the heading over the picked row is not cut (" .. tostring(T.pad) .. ")")
    ok(G.farText(994) == "990 m from you" and G.farText(996) == "1.0 km from you", "no \"1000 m\" beside \"1.0 km\": " .. G.farText(996))
    typed("")

    -- ── search: every name in the list, from three spots: Enter goes to the nearest place called that ──
    local names = {}
    for _, p in ipairs(PL.places) do names[title(p)] = true end
    local spots = { { X = T.at.X, Y = T.at.Y, Z = T.at.Z }, { X = -200000.0, Y = 320000.0, Z = -50000.0 }, { X = -240000.0, Y = 440000.0, Z = -12000.0 } }
    local tried, wrong, wide = 0, {}, 0
    for k, h in ipairs(spots) do
        for name in pairs(names) do
            T.at = { X = h.X, Y = h.Y, Z = h.Z }
            reopen()
            typed(name)
            wide = math.max(wide, rowsShown())
            local bd, best
            for _, p in ipairs(PL.places) do
                if title(p):lower() == name:lower() then
                    local d = dist(p, h)
                    if not bd or d < bd then bd, best = d, p end
                end
            end
            key("RETURN")
            local P = S.pending
            tried = tried + 1
            if not (P and math.abs(dist(P.dest, h) - bd) < 0.01 and P.dest.n == title(best)) then wrong[#wrong + 1] = k .. ":" .. name end
            S.pending = nil
        end
    end
    ok(#wrong == 0, tried .. " searches, Enter goes to the nearest of that name; wrong: " .. #wrong .. " " .. table.concat(wrong, ", ", 1, math.min(4, #wrong)))
    ok(wide <= 130, "a search never draws more than 130 rows (" .. wide .. ")")
    -- part of a name, across headings ("locker" is in three of them): the nearest one whose name has it, wherever it is listed
    for k, h in ipairs(spots) do
        for _, q in ipairs({ "locker", "rug", "power", "axum", "bio", "poster", "tadpole", "resonator", "crate", "terminal" }) do
            T.at = { X = h.X, Y = h.Y, Z = h.Z }
            reopen()
            typed(q)
            local bd
            for _, p in ipairs(PL.places) do
                local t = title(p):lower()
                if t:find(q, 1, true) then assert(t ~= q); local d = dist(p, h); if not bd or d < bd then bd = d end end
            end
            local r = S.vis[S.sel]
            ok(r and r.p and math.abs(dist(r.p, h) - bd) < 0.01, "'" .. q .. "' from spot " .. k .. ": the nearest with it in its name")
        end
    end

    T.at = { X = spots[1].X, Y = spots[1].Y, Z = spots[1].Z }
    reopen()
    for _, q in ipairs({ "a", "e", "s", "fragment", "shallows", "tar delta" }) do
        typed(q)
        ok(rowsShown() <= 130 and rowsShown() == #S.vis, "'" .. q .. "' draws " .. rowsShown() .. " rows for " .. #S.vis)
        for i, r in ipairs(S.vis) do
            if r.head and r.sec.id ~= "mine" then
                local m = 0
                for _, p in ipairs(groupOf[r.sec.id].list) do
                    if keyText(p):find(q, 1, true) then m = m + 1 end
                end
                ok(texts(i)[3] == m .. " matching", "'" .. q .. "' " .. r.sec.label .. ": the count covers the whole list, not the rows drawn")
            end
        end
    end
    -- Show more in a search
    typed("fragment")
    local m
    for i, r in ipairs(S.vis) do if r.more then m = i break end end
    local was = #S.vis
    if m then clickRow(m) end
    ok(m and #S.vis > was and S.vis[S.sel].p and S.sel == m, "Show more works in a search")
    -- typing costs few engine calls once the rows are made
    local function word() for _, q in ipairs({ "", "w", "we", "wel", "a", "" }) do typed(q) end end
    word()
    local made = T.made
    word()
    ok(T.made == made, "typing it again makes no widgets (" .. T.made - made .. ")")

    local function goesTo(q, test, msg)
        typed(q)
        local r = S.vis[S.sel]
        ok(r and r.p and test(r.p), msg .. " (" .. tostring(r and r.p and r.p.n) .. ")")
    end
    goesTo("welc", function(p) return p.n:find("^Welcome") end, "'welc' picks a Welcome place")
    goesTo("camp one", function(p) return p.n:lower():find("camp one") end, "'camp one'")
    goesTo("coral jar", function(p) return p.n == "Coral Jar" end, "'coral jar' is the Coral Jar, not the Small Coral Jar")
    goesTo("distraction flare", function(p) return (p.c or ""):find("Distraction Flare") end, "'distraction flare' finds what holds one")
    local shown = table.concat(texts(math.max(1, S.sel)), " | ")
    ok(shown:find("Distraction Flare", 1, true), "and the row says what is in it: " .. shown)
    typed("zzzz"); key("RETURN"); ok(S.open and #S.vis == 0 and rowsShown() == 0, "no match: nothing shown, Enter stays")
    -- a fold in a search lasts as long as that search
    typed("jar")
    local w2 = #S.vis
    clickRow(headRow("Blueprints: decor")); ok(#S.vis < w2, "a heading folds inside a search")
    typed("coral"); typed("jar"); ok(#S.vis == w2, "and is open again in the next one")
    -- a click on a row goes to that row even with a /tp line in the box
    typed("/tp -300000 400000 -9000")
    clickRow(headRow("Air fissures"))
    local a = headRow("Air fissures") + 1
    local ap = S.vis[a].p
    clickRow(a)
    ok(ap and S.pending and S.pending.dest.x == ap.x, "a click beats the line in the box")
    S.pending = nil
    T.at = { X = spots[1].X, Y = spots[1].Y, Z = spots[1].Z }
    reopen(); clickRow(headRow("Air fissures")); reopen()

    -- ── keyboard ──
    key("DOWN_ARROW"); ok(S.sel == 1, "Down picks the first heading")
    key("DOWN_ARROW"); ok(S.vis[S.sel].head, "Down skips the hint")
    for _ = 1, 30 do if S.vis[S.sel].sec.label == "Story" then break end; key("DOWN_ARROW") end
    key("RIGHT_ARROW"); ok(S.vis[S.sel + 1].p ~= nil, "Right unfolds")
    local h1 = S.sel
    for _ = 1, 40 do key("DOWN_ARROW") end
    ok(S.vis[S.sel].p and S.sel == h1 + 40, "Down walks the first page")
    key("DOWN_ARROW"); ok(S.vis[S.sel].more ~= nil, "then Show more")
    key("RETURN"); ok(S.vis[S.sel].p ~= nil and S.open, "Enter on it shows more")
    key("UP_ARROW"); ok(S.sel == h1 + 40, "Up")
    S.sel = h1; key("LEFT_ARROW"); ok(S.vis[h1 + 1].head, "Left folds")
    key("LEFT_ARROW"); ok(S.vis[h1 + 1].head, "Left on a folded one leaves it")

    -- ── spoilers off: no hidden title on screen, none that can be searched ──
    local leak, secrets = 0, 0
    for _, p in ipairs(PL.places) do
        if p.kind and p.n ~= p.kind and #p.n > 12 and not names[p.n] then
            secrets = secrets + 1
            typed(p.n)
            for k, r in ipairs(S.vis) do
                if r.p and (r.p == p or r.p.id == p.id or table.concat(texts(k), " "):find(p.n, 1, true)) then leak = leak + 1 end
            end
        end
    end
    ok(secrets > 150 and leak == 0, "spoilers off: " .. secrets .. " hidden titles, none shows or can be searched (" .. leak .. ")")
    typed("")

    -- ── a pasted line, F9, names ──
    local w = byId["a1847838"]
    typed(string.format("/tp %d %d %d", w.x, w.y, w.z))
    local from = T.at.X
    key("RETURN"); landed()
    ok(T.at.X == w.x and S.back, "a pasted line goes there")
    key("F9"); landed(); ok(T.at.X == from, "F9 goes back")
    local stool
    for _, p in ipairs(groupOf.decor.list) do
        local alone = true
        for _, q in ipairs(PL.places) do if q ~= p and q.x == p.x and q.y == p.y and q.z == p.z then alone = false end end
        if alone then stool = p; break end
    end
    ok(G.nameAt(stool.x, stool.y, stool.z) == stool.n, "a pasted line is named after what lands there (" .. stool.n .. ")")
    local spot = {}
    for _, g in ipairs(PL.groups) do if not SMALL[g.id] then for _, p in ipairs(groupOf[g.id].list) do spot[title(p)] = true end end end
    for _, M in pairs(PL.mouths or {}) do spot[M.n] = true end
    local bad = 0
    for _, p in ipairs(PL.places) do
        if SMALL[p.g] then local near = G.nearestName(p.x, p.y, p.z, 5000); if near and not spot[near] then bad = bad + 1 end end
    end
    ok(bad == 0, "a saved spot is never named after a stool or a crate (" .. bad .. ")")
    ok(next(T.unknown) == nil, "no engine call the stand-in doesn't know: " .. tostring(next(T.unknown)))

elseif MODE == "ticks" then                        -- a fresh save: tick, untick, My places, and the files they write
    key("F7"); slide()
    local function drawer() for i, r in ipairs(S.vis) do if r.sec.drawer then return i, r end end end
    local function rowOf(id) for k, q in ipairs(S.vis) do if q.p and q.p.id == id then return k, q end end end
    local function file() local f = io.open(MODDIR .. "/ticks-savegame_0.txt"); local s = f:read("a"); f:close(); return s end
    ok(drawer() == nil, "nothing found: no Found drawer")
    typed("beacon")
    local r = S.vis[S.sel]
    local id, total = r.p.id, #groupOf.blueprints.list
    click(r.tick)
    ok(S.ticks[id], "a click on the box ticks the place")
    ok(S.open and S.pending == nil, "and doesn't go there")
    ok(file() == id .. "\n", "its id is in the save's file")
    local _, q = rowOf(id)
    ok(q == nil or q.sec.parent ~= nil, "it left its heading")
    typed("")
    local i = headRow("Blueprints: tools & vehicles")
    ok(texts(i)[3] == "1 / " .. total .. " found", "the count goes up: " .. texts(i)[3])
    local d = drawer()
    ok(d and d == #S.vis and texts(d)[2] == "FOUND" and texts(d)[3] == "1", "the Found drawer is there, closed, at the bottom")
    clickRow(d or #S.vis)
    local f, fr = rowOf(id)
    ok(f and fr.sec.parent and table.concat(texts(f), "|"):find("✓", 1, true), "opened: the place, with its tick")
    ok(f and texts(f - 1)[2] == "BLUEPRINTS: TOOLS & VEHICLES", "under the same heading")
    typed("beacon")
    _, q = rowOf(id)
    ok(q and q.sec.parent, "a search finds it in the drawer too")
    T.at = { X = byId[id].x + 0.0, Y = byId[id].y + 100.0, Z = byId[id].z + 0.0 }
    reopen(); typed("beacon"); key("RETURN")
    ok(S.pending and S.pending.dest.x == byId[id].x, "Enter goes to a found place when it is the nearest")
    landed(); reopen()
    f, fr = rowOf(id)
    if f then click(fr.tick) end
    ok(f and not S.ticks[id] and drawer() == nil, "unticked: back in the list, the drawer is gone")
    ok(file() == "", "and out of the file")
    -- My places
    T.at = { X = -300000.0, Y = 400000.0, Z = -9000.0 }
    reopen(); typed("my wreck"); click(S.ui.saveBtn)
    ok(#S.saved == 1 and S.vis[2].p and texts(2)[2] == "my wreck", "Save here: first under My places: " .. table.concat(texts(2), "|"))
    typed("my wr"); ok(S.vis[S.sel].p == S.saved[1], "found by name")
    T.at = { X = -250000.0, Y = 400000.0, Z = -9000.0 }
    key("RETURN"); landed(); ok(T.at.X == -300000.0, "Enter goes there")
    T.at = { X = -290000.0, Y = 400000.0, Z = -9000.0 }
    reopen(); click(S.ui.saveBtn)
    ok(#S.saved == 2 and S.saved[1].n ~= "my wreck", "a second one, named by the mod: " .. S.saved[1].n)
    typed("my wreck"); ok(S.vis[S.sel].p.n == "my wreck", "still the right one")
    typed("")
    ok(S.vis[2].del, "a saved spot has its ×")
    click(S.vis[2].del); ok(#S.saved == 1 and S.saved[1].n == "my wreck" and S.open and not S.pending, "× removes the one it is on")
    -- everything found
    for _, p in ipairs(PL.places) do S.ticks[p.id] = true end
    reopen()
    if S.vis[3].open then clickRow(3) end
    ok(#S.vis == 3 and S.vis[3].sec.drawer, "all found: My places, its row, the closed drawer (" .. #S.vis .. ")")
    clickRow(3)
    ok(rowsShown() < 110, "the full drawer opens on a short page (" .. rowsShown() .. " rows)")
    local n = 0
    for k, x in ipairs(S.vis) do if x.head and x.sec.parent then n = n + tonumber(texts(k)[3]) end end
    ok(n == #PL.places, "and counts them all (" .. n .. ")")

elseif MODE == "shared" then                       -- ticks.txt as 0.2.0 left it: the ticks of every world that had just been started, in one list
    local function read(n) local f = io.open(MODDIR .. "/" .. n); if not f then return nil end; local s = f:read("a"); f:close(); return s end
    local function write(n, s) local f = io.open(MODDIR .. "/" .. n, "w"); f:write(s); f:close() end
    local function set(s) local L, n = {}, 0; for l in (s or ""):gmatch("[^\n]+") do if L[l] then L.twice = true end; L[l] = true; n = n + 1 end; return L, n end
    local lives, lost = 1, 0
    local function start(slot, newSlot, guest)     -- the game started, and this world in it
        T.keys, T.loops, T.log, T.slot, T.newSlot, T.auth = {}, {}, {}, slot, newSlot, not guest
        lives = lives + 1; T.pc.bShowMouseCursor = false; T.unsure = false; T.pawn.path = "SN2PlayerCharacter_" .. lives; T.world = "GameMode_" .. lives; T.body()
        assert(loadfile(MODDIR .. "/Scripts/main.lua"))(); G = GOMG_TP; S = G.S
        ticks(5)
    end
    local function next_world(slot, newSlot, name)   -- by way of the main menu, the game still running
        local body = T.pc.Pawn
        T.pc.Pawn = T.object("BP_MainMenuPawn_C"); T.pc.Pawn.IsA = function() return false end; ticks(10)
        T.slot, T.newSlot, T.world = slot, newSlot, name; T.body(); T.pc.Pawn = body; ticks(5)
    end
    local function drawer() for i, r in ipairs(S.vis) do if r.head and r.sec.drawer then return i, r end end end
    local function row() for i, r in ipairs(S.vis) do if r.shared then return i end end end
    local function panel() if not S.open then key("F7"); slide() end; local i, r = drawer(); if i and not r.open then clickRow(i) end end
    local function shut() if S.open then key("F7"); slide() end end
    local function found() local n = 0; for _ in pairs(S.ticks) do n = n + 1 end; return n end
    local was = read("ticks.txt")
    local ids, many = set(was)
    local TEXT = many .. " ticks from a world that had no name yet. Put them here"

    -- ── a save of your own: they don't come in by themselves ──
    start("savegame_0")
    local own = read("ticks-savegame_0.txt")
    ok(found() == 3, "a loaded save has its own ticks only (" .. found() .. ")")
    key("F7"); slide()
    ok(row() == nil and drawer() == #S.vis and texts(drawer())[3] == "3", "the Found drawer counts the save's own, closed: no row yet")
    clickRow(drawer())
    ok(row() == drawer() + 1 and texts(row())[1] == TEXT, "opened: the row is its first: " .. tostring(row() and texts(row())[1]))
    typed("beacon"); ok(row() == nil, "a search shows no such row"); typed("")
    shut(); panel(); ok(row() ~= nil and read("ticks.txt") == was and read("ticks-savegame_0.txt") == own, "not clicked: nothing happens, the row stays")

    -- ── a world you just started: empty, its own file, and nothing more goes into ticks.txt ──
    start(nil, "savegame_5")
    ok(S.worldKey == "savegame_5" and found() == 0, "a new world starts with no ticks (" .. found() .. ")")
    panel(); ok(texts(drawer())[3] == "0" and row() ~= nil, "its drawer holds the row and nothing else")
    typed("flashlight"); click(S.vis[S.sel].tick)
    ok(select(2, set(read("ticks-savegame_5.txt"))) == 1 and read("ticks.txt") == was, "a tick there goes to its own file, ticks.txt is left alone")
    shut(); T.pc.Pawn = T.object("BP_Other_C"); T.pc.Pawn.IsA = function() return false end; ticks(3); T.pc.Pawn = T.pawn; ticks(3)
    ok(found() == 1, "out of your body for a moment: still there")
    start("savegame_5"); ok(found() == 1, "and there when that save is loaded")
    next_world(nil, "savegame_6", "GameMode_x1"); ok(S.worldKey == "savegame_6" and found() == 0, "the next new world starts with none again")
    -- deleted, and its name given to another new world
    local gone = read("ticks-savegame_5.txt")
    next_world(nil, "savegame_5", "GameMode_x2")
    ok(found() == 0 and read("ticks-savegame_5.txt") == nil and read("ticks-savegame_5-old.txt") == gone, "a new world under a deleted one's name: none of its ticks, and they are kept aside")
    panel(); typed("flashlight"); click(S.vis[S.sel].tick); shut()
    next_world(nil, "savegame_5", "GameMode_x3"); ok(found() == 0 and read("ticks-savegame_5-old2.txt") ~= nil and read("ticks-savegame_5-old.txt") == gone, "and once more, in the same sitting")

    -- ── the game doesn't say which of your saves it is: empty too, what you tick there is kept, what was there stays ──
    start(nil, nil)
    ok(S.worldKey == "all" and found() == 0, "a world with no name starts with no ticks (" .. found() .. ")")
    panel(); typed("flashlight"); local id = S.vis[S.sel].p.id; click(S.vis[S.sel].tick); typed("")
    local now, n = set(read("ticks.txt")); ok(not ids[id] and now[id] and n == many + 1, "a tick there goes into ticks.txt, beside the old ones (" .. n .. ")")
    ok(row() and texts(row())[1] == TEXT, "the row still speaks of the old ones: " .. tostring(row() and texts(row())[1]))
    shut(); T.newSlot = "savegame_7"; ticks(60)
    ok(S.worldKey == "savegame_7" and S.ticks[id] and found() == 1 and read("ticks-savegame_7.txt") == id .. "\n", "the game says its name after all: your tick goes with you")
    ok(read("ticks.txt") == was, "and out of ticks.txt, where only the old ones stay")
    start(nil, nil); panel(); clickRow(row())
    ok(found() == many and row() == nil and read("ticks.txt") == was and read("ticks-old.txt") == nil, "put into a world with no name: there for the visit, the file stays")

    -- ── a guest in somebody else's game: a list of his own, the same in every game he joins ──
    local others = { "ticks.txt", "ticks-savegame_0.txt", "ticks-savegame_5.txt", "ticks-savegame_6.txt", "ticks-savegame_7.txt" }
    local function same(L) for _, f in ipairs(others) do if read(f) ~= L[f] then return false, f end end return true end
    local kept = {}; for _, f in ipairs(others) do kept[f] = read(f) end
    write("death-guest.txt", "died\t-300000\t400000\t-9000\ngo\t-300300\t400000\t-9000\t0\t0\t0\tway\n")
    start(nil, "savegame_0", true)
    ok(S.worldKey == "guest" and found() == 0, "a guest is never taken for one of his own saves (" .. tostring(S.worldKey) .. ", " .. found() .. ")")
    ok(S.death == nil, "and is promised no way back to a death"); os.remove(MODDIR .. "/death-guest.txt")
    panel(); typed("flashlight"); click(S.vis[S.sel].tick); typed("")
    ok(read("ticks-guest.txt") == id .. "\n" and same(kept), "his tick goes into his own list and no other file (" .. tostring((select(2, same(kept)))) .. ")")
    ok(row() and texts(row())[1] == TEXT, "the row for the old ticks is there for him too")
    start(nil, nil, true); ok(found() == 1 and S.ticks[id], "the next visit: there by itself"); key("F7"); slide()
    ok(drawer() and texts(drawer())[3] == "1", "and counted"); shut()
    next_world(nil, nil, "GameMode_g2"); ok(found() == 1, "and in the next game he joins")
    T.auth = true; next_world("savegame_0", nil, "GameMode_g3"); ok(S.worldKey == "savegame_0" and found() == 3 and not S.ticks[id], "back in a world of his own: that world's ticks, none of those (" .. found() .. ")")
    next_world(nil, "savegame_8", "GameMode_g4"); ok(found() == 0, "nor in a new one"); next_world(nil, nil, "GameMode_g5"); ok(S.worldKey == "all" and found() == 0, "nor in one with no name")
    T.auth = false; next_world(nil, nil, "GameMode_g6"); ok(S.worldKey == "guest" and found() == 1, "and a guest again: his list again")
    panel(); clickRow(row())
    local mine, m = set(read("ticks-guest.txt")); lost = 0
    for k in pairs(ids) do if not mine[k] then lost = lost + 1 end end
    ok(lost == 0 and mine[id] and m == many + 1 and row() == nil, "his click puts the old ones into his list (" .. m .. ", " .. lost .. " lost)")
    ok(read("ticks.txt") == nil and read("ticks-old.txt") == was, "and the old file is kept as ticks-old.txt")
    ok(S.ui.status.str == many .. " ticks are in your list as a guest now. The old file is kept as ticks-old.txt.", "and it says where: " .. S.ui.status.str)
    for _, f in ipairs(others) do if f ~= "ticks.txt" then ok(read(f) == kept[f], f .. " is as it was") end end
    start(nil, nil, true); ok(found() == many + 1, "they are there at the next visit (" .. found() .. ")")

    -- ── the first moments: nobody has said yet whose world it is. It waits, with the panel open too ──
    write("ticks.txt", was); os.remove(MODDIR .. "/ticks-old.txt"); kept = {}; others[#others + 1] = "ticks-guest.txt"
    for _, f in ipairs(others) do kept[f] = read(f) end
    for _, guest in ipairs({ true, false }) do
        start("savegame_0", nil, guest); T.unsure = true; next_world("savegame_0", nil, "GameMode_u" .. tostring(guest)); ticks(50)
        ok(S.worldKey == nil and found() == 0, "not known yet: no list is read (" .. tostring(S.worldKey) .. ", " .. found() .. ")")
        panel(); ok(S.open and drawer() == nil, "the panel opens, and shows nobody's ticks")
        typed("flashlight"); click(S.vis[S.sel].tick)
        ok(found() == 0 and same(kept), "a tick now goes nowhere"); ok(S.ui.status.str:find("whose world this is", 1, true), "and it says so: " .. S.ui.status.str)
        typed(""); T.unsure = false; ticks(2)
        local want = guest and many + 1 or 3
        ok(S.worldKey == (guest and "guest" or "savegame_0") and found() == want and drawer() and texts(drawer())[3] == tostring(want), "then it knows, and the open panel shows " .. (guest and "the guest's list" or "the save's own") .. " (" .. found() .. ")")
        ok(same(kept), "and nothing was written on the way"); shut()
    end
    -- F7 in the moment between two worlds, before the mod has looked at the new one
    start("savegame_0"); local body = T.pc.Pawn
    T.pc.Pawn = T.object("BP_MainMenuPawn_C"); T.pc.Pawn.IsA = function() return false end; ticks(10)
    T.auth = false; T.slot = nil; T.pc.Pawn = body; key("F7"); ok(S.worldKey == nil and found() == 0, "a key pressed before that shows no ticks of the world you left"); ticks(2)
    ok(S.worldKey == "guest" and found() == many + 1, "and the right ones a moment later"); slide(); shut()
    os.remove(MODDIR .. "/ticks-guest.txt")

    -- ── the click ──
    start("savegame_0"); panel()
    local good = S.tickFile
    S.tickFile = MODDIR .. "/no such folder/ticks.txt"; clickRow(row())
    ok(found() == 3 and row() ~= nil and read("ticks.txt") == was, "a list that can't be written: nothing moves, the row stays")
    ok(S.ui.status.str:find("nothing moved", 1, true), "and it says so: " .. S.ui.status.str)
    S.tickFile = good
    clickRow(row())
    local all, sum = set(read("ticks-savegame_0.txt"))
    lost = 0
    for k in pairs(ids) do if not (all[k] and S.ticks[k]) then lost = lost + 1 end end
    for k in pairs((set(own))) do if not all[k] then lost = lost + 1 end end
    ok(lost == 0 and sum == many + 1 and not all.twice and found() == sum, "one click: in this save's list, merged, none lost, none twice (" .. sum .. ", " .. lost .. " lost)")
    ok(read("ticks.txt") == nil and read("ticks-old.txt") == was, "the shared file is kept as ticks-old.txt")
    ok(row() == nil and texts(drawer())[3] == tostring(sum), "the row is gone, the drawer counts them: " .. texts(drawer())[3])
    ok(S.ui.status.str == many .. " ticks are in this world's list now, 2 of them already were. The old file is kept as ticks-old.txt.", "and it says so: " .. S.ui.status.str)
    start("savegame_0"); panel(); ok(found() == sum and row() == nil, "started again: still there, no row")
    start("savegame_1"); key("F7"); slide(); ok(found() == 0 and drawer() == nil, "another save has none of them, and no drawer")
    -- nothing in it, one in it, and a backup that is there already
    write("ticks.txt", ""); start("savegame_1"); key("F7"); slide(); ok(drawer() == nil and row() == nil, "an empty file: no row, no drawer")
    write("ticks.txt", id .. "\n"); start("savegame_1"); panel(); ok(texts(row())[1] == "1 tick from a world that had no name yet. Put it here", "one: " .. texts(row())[1])
    S.sel = row(); key("RETURN"); ok(found() == 1 and read("ticks-old2.txt") == id .. "\n" and read("ticks-old.txt") == was, "Enter does it too, and an older backup stays")
    ok(S.ui.status.str == "1 tick is in this world's list now. The old file is kept as ticks-old2.txt.", S.ui.status.str)
    for _, l in ipairs(T.log) do ok(not l:find("ERROR", 1, true), l) end

elseif MODE == "settings" then                     -- settings.txt is the player's: written when there is none, never touched when there is one
    local path = MODDIR .. "/settings.txt"
    local function bytes() local f = io.open(path, "rb"); if not f then return nil end; local s = f:read("a"); f:close(); return s end
    local function put(s) local f = io.open(path, "wb"); f:write(s); f:close() end
    local function said() local n, what = 0, nil; for _, l in ipairs(T.log) do if l:find("settings.txt", 1, true) then n, what = n + 1, l end end; return n, what end
    local real = io.open
    local function start(stub)
        T.keys, T.loops, T.log = {}, {}, {}
        if stub then io.open = stub end
        local ok2, err = pcall(function() assert(loadfile(MODDIR .. "/Scripts/main.lua"))() end)
        io.open = real
        ok(ok2, "it starts: " .. tostring(err)); G = GOMG_TP; S = G.S
    end
    -- the first start, nothing there
    local first = bytes()
    ok(first and first:find("PanelKey = F7", 1, true) and first:find("BackKey = F9", 1, true) and first:find("ShowSpoilers = no", 1, true) and first:find("; GamesOMG Teleport keys", 1, true), "no file: written, with the usual keys and what they mean")
    ok(T.keys.F7 and T.keys.F9 and said() == 1, "the keys work, and the log says it once (" .. said() .. ")")
    start(); ok(bytes() == first and said() == 0, "the second start leaves it alone and says nothing")
    -- what 0.2.0 and 0.1.1 brought, with a player's key in it, as their zips had it (CRLF)
    for _, title in ipairs({ "; Blackbox, audio log, data card and signal titles, and what the Axum glyphs say, give the story away. no = the list names them\r\n; by kind; yes = the list shows the words.\r\n",
                             "; Blackbox, audio log, data card and signal titles give the story away. no = the list names them by kind; yes = by title.\r\n" }) do
        local his = "; GamesOMG Teleport keys. Any UE4SS key name works: F1-F12, INSERT, HOME, NUM_ZERO...\r\n; Change one if another mod already uses it, then restart the game.\r\nPanelKey = HOME\r\nBackKey = F9\r\n" .. title .. "ShowSpoilers = yes\r\n"
        put(his); start()
        ok(bytes() == his, "an older version's file: the same to the byte")
        ok(T.keys.HOME and not T.keys.F7 and T.keys.F9 and G.SET.PanelKey == "HOME" and G.SET.ShowSpoilers == "yes", "and the key he set counts (" .. tostring(G.SET.PanelKey) .. ")")
    end
    for _, odd in ipairs({ "", "BackKey = INSERT", "\0\1garbage\n= =\n" }) do put(odd); start(); ok(bytes() == odd and T.keys.F7, "an odd one is his too: untouched, " .. #odd .. " bytes") end
    ok(T.keys.F9 and said() == 0, "and the usual keys where it names none")
    -- in use by something else just now: it can't be read, so it isn't written either
    put("PanelKey = HOME\r\n")
    start(function(p, m) if p == path then if (m or "r"):find("r") then return nil, p .. ": Permission denied", 13 end; return real(p, m) end return real(p, m) end)
    ok(bytes() == "PanelKey = HOME\r\n" and T.keys.F7 and said() == 1, "one that can't be read just now: untouched, the usual keys, one line in the log (" .. said() .. ")")
    -- a folder nothing can be written to
    os.remove(path)
    start(function(p, m) if p == path and (m or "r"):find("[wa]") then return nil, p .. ": Permission denied", 13 end return real(p, m) end)
    ok(bytes() == nil and T.keys.F7 and T.keys.F9 and G.SET.ShowSpoilers == "no", "it can't be written: the usual keys")
    ok(said() == 1 and select(2, said()):find("can't be written", 1, true), "and the log says so once: " .. tostring(select(2, said())))
    ticks(50); ok(said() == 1, "not again")

elseif MODE == "old" then                          -- a ticks file and a my-places file written by 0.1.1
    key("F7"); slide()
    local n, was, per, miss = 0, {}, {}, 0
    for l in io.lines(MODDIR .. "/ticks-savegame_0.txt") do was[l] = true; n = n + 1 end
    for id in pairs(was) do if byId[id] then per[byId[id].g] = (per[byId[id].g] or 0) + 1 else miss = miss + 1 end end
    ok(n > 0 and miss == 0, n .. " ticks from 0.1.1, " .. miss .. " of them no longer in the list")
    for _, g in ipairs(PL.groups) do
        local all, i = #groupOf[g.id].list, headRow(g.label)
        local want = (per[g.id] or 0) .. " / " .. all .. " found"
        ok(i and texts(i)[3] == want, g.label .. ": " .. want .. (i and (", shows " .. texts(i)[3]) or ", no heading"))
    end
    ok(#S.saved == 1 and S.saved[1].n == "Home base", "a saved spot from 0.1.1 is there")
    typed("flashlight")
    local first
    for _, r in ipairs(S.vis) do if r.p and not r.sec.parent then first = r break end end
    click(first.tick)
    local back = {}
    for l in io.lines(MODDIR .. "/ticks-savegame_0.txt") do back[l] = true end
    local lost = 0
    for id in pairs(was) do if not back[id] then lost = lost + 1 end end
    ok(back[first.p.id] and lost == 0, "a new tick keeps every old one in the file (" .. lost .. " lost)")
    -- 0.2.0 wrote the same files, and knew of no deaths: none made up, the keys as they were
    key("F7"); slide(); ticks(60)
    ok(S.death == nil and not S.toast, "no death in an older version's files, and nothing said about one")
    key("F9"); ok(S.toast.t.str:find("Nowhere to go back to yet", 1, true), "F9 is still Return: " .. S.toast.t.str)

elseif MODE == "mouth" then                        -- hot water: three made-up things at one mouth, and one you land beside (listtest.py adds them)
    local A, B, C, D = byId.feed0001, byId.feed0002, byId.feed0003, byId.feed0004
    local function row(p) for i, r in ipairs(S.vis) do if r.p and r.p.id == p.id then return i, table.concat(texts(i), " | ") end end return nil, "no row" end
    T.at = { X = A.x + 4000.0, Y = A.y + 0.0, Z = A.z + 0.0 }
    local from = T.at.X
    key("F7"); slide()
    typed("hot cave's mouth")
    local i, t = row(A)
    ok(i and t:find("Lands at the hot cave's mouth: 85 m to swim, southeast and 62 m down. 85 °C where you land, 100 °C at the thing. Bring Heat Tolerance.", 1, true), "the row says how far, which way, how deep, how hot here and there, what to bring: " .. t)
    ok(t:find("220 m down", 1, true) and not t:find("158 m down", 1, true), "its depth is the thing's, not the landing's: " .. t)
    ok(not t:find("Secret", 1, true) and t:find("Blackbox", 1, true), "and its title stays hidden: " .. t)
    i, t = row(B)
    ok(i and t:find("115 m to swim, 98 m straight down. 85 °C where you land, 118 °C at the thing, too hot even with Heat Tolerance.", 1, true) and not t:find("Bring", 1, true), "one right below, past what it takes: " .. t)
    i, t = row(C)
    ok(i and t:find("40 m to swim, west. 85 °C", 1, true), "one on the level says no depth: " .. t)
    typed("heat tolerance"); ok(row(A) and row(B) and row(C), "a search for Heat Tolerance finds them")
    -- one you land beside, in hot water: its row says so beside what is in it
    typed("made-up crate"); i, t = row(D)
    ok(i and t:find("Nutrient Block | ", 1, true) and t:find("85 °C water: bring Heat Tolerance", 1, true), "a row in hot water, beside what is in it: " .. t)
    -- a cool place says none of it, in a row that was a hot one's before
    local cool
    for _, p in ipairs(PL.places) do if not p.h and not p.m and p.n == "Coral Jar" then cool = p; break end end
    T.at = { X = cool.x + 100.0, Y = cool.y + 0.0, Z = cool.z + 0.0 }
    reopen(); typed("coral jar"); t = table.concat(texts(S.sel), " | "); ok(S.vis[S.sel].p and not S.vis[S.sel].p.h and not t:find("Lands at", 1, true) and not t:find("°C", 1, true), "a cool row says none of it: " .. t)
    T.at = { X = from, Y = A.y + 0.0, Z = A.z + 0.0 }
    -- Enter: where you are going, and what it says when you are there
    reopen(); typed("hot cave's mouth"); i = row(A); S.sel = i; key("RETURN")
    local function toast() return S.toast.t.str end
    ok(toast() == "Going to the hot cave's mouth…", "going: " .. toast())
    landed()
    ok(T.at.X == A.x, "Enter goes to the mouth")
    ok(toast() == "You're at the hot cave's mouth. Blackbox: 85 m to swim, southeast and 62 m down, 100 °C at the thing.\nThe water here is 85 °C. Without Heat Tolerance you last about 20 seconds.  F9 takes you back.", "there: " .. toast())
    ok(S.toastLeft > 60, "and it stays up long enough to read (" .. S.toastLeft / 10 .. " s left)")
    key("F9"); landed(); ok(T.at.X == from, "F9 goes back")
    key("F9"); landed(); ok(toast():find("Back at the hot cave's mouth", 1, true) == 1, "and back again, by name: " .. toast())
    -- the map's line for any of them: the same spot, so no one thing is named, and the heat still is
    T.at = { X = from, Y = A.y + 0.0, Z = A.z + 0.0 }
    key("F7"); slide(); typed(string.format("/tp %d %d %d %d", A.x, A.y, A.z, A.yaw))
    ok(S.ui.status.str == "Enter to go to the hot cave's mouth, 158 m down. 85 °C water: bring Heat Tolerance.", "a pasted line: " .. S.ui.status.str)
    key("RETURN"); landed()
    ok(toast() == "You're at the hot cave's mouth.\nThe water here is 85 °C. Without Heat Tolerance you last about 20 seconds.  F9 takes you back.", "and there: " .. toast())
    ok(G.nearestName(A.x, A.y, A.z, 5000) == "the hot cave's mouth", "a spot saved there is near the mouth, not near a thing 85 m off")
    -- an ordinary landing in hot water: said before you go and when you are there, by Enter and by a pasted line
    reopen(); typed("made-up crate"); key("RETURN"); landed()
    ok(toast() == "You're at Made-up Crate.  F9 takes you back.\nThe water here is 85 °C. Without Heat Tolerance you last about 20 seconds.", "a hot landing: " .. toast())
    ok(S.toastLeft > 40, "and it stays up (" .. S.toastLeft / 10 .. " s left)")
    T.at = { X = from, Y = A.y + 0.0, Z = A.z + 0.0 }
    key("F7"); slide(); typed(string.format("/tp %d %d %d", D.x, D.y, D.z))
    ok(S.ui.status.str:find("85 °C water: bring Heat Tolerance.", 1, true), "its pasted line: " .. S.ui.status.str)
    key("RETURN"); landed(); ok(toast():find("The water here is 85 °C", 1, true), "and there: " .. toast())
    ok(G.hotHere(69) == "The water here is 69 °C. Bring Heat Tolerance.", "under the game's second line nobody timed it: " .. G.hotHere(69))
    -- an ordinary trip still says what it said
    local w = byId["a1847838"]
    key("F7"); slide(); typed(string.format("/tp %d %d %d", w.x, w.y, w.z))
    ok(not S.ui.status.str:find("°C", 1, true), "a cool place's pasted line: " .. S.ui.status.str)
    key("RETURN"); landed()
    ok(not toast():find("°C", 1, true) and toast():find("^You're at "), "an ordinary place: " .. toast())

elseif MODE == "death" or MODE == "deathkey" then  -- a death, played by the game's own steps: down, the box and its record, the respawn screen, the bed
    local K = MODE == "deathkey" and KEYNAME or "F9"
    local BED = { X = -330000.0, Y = 430000.0, Z = -300.0 }
    local function at() return { X = T.at.X, Y = T.at.Y, Z = T.at.Z } end
    local function be(x, y, z) T.at = { X = x + 0.0, Y = y + 0.0, Z = z + 0.0 } end
    local been = {}                                -- every place swum through, the test's own list
    local function swim(dx, dy, dz, n) for _ = 1, n do be(T.at.X + dx, T.at.Y + dy, T.at.Z + dz); been[#been + 1] = at(); ticks(1) end end
    local function box(l, whose) local b = T.object("SN2PlayerDeathbox_" .. #T.boxes); b.at = l; b.OwningPlayerState = T.object(whose); b.K2_GetActorLocation = function(o) return o.at end; return b end
    local function down() T.alive = false; ticks(3) end
    local function record(why, l) T.pawn.RespawnComponent.RespawnData = { DeathLocation = l or at(), RespawnLocation = BED, RespawnReason = T.tag(why or "RespawnReason.Died"), DeathReason = T.tag("ReceivedDamage.OutOfOxygen") } end
    local function printed(off) local l = at(); l.X = l.X + (off or 0); T.boxes[#T.boxes + 1] = box(l, "PlayerState_me"); record(); T.paused = true; ticks(20) end
    local function up() T.at = { X = BED.X, Y = BED.Y, Z = BED.Z }; T.paused, T.alive, T.pc.bShowMouseCursor = false, true, false; ticks(1) end      -- (the cursor goes with the screen: seen 12-13)
    local function die(off) local l = at(); down(); printed(off); up(); return l end
    local function shown() return S.toast and S.toastLeft > 0 and S.toast.t.str or "" end
    local function path(slot) return MODDIR .. "/death-" .. (slot or "savegame_0") .. ".txt" end
    local function file(slot) local f = io.open(path(slot)); if not f then return nil end; local s = f:read("a"); f:close(); return s end
    local function gap(a, b) return math.sqrt((a.X - b.X) ^ 2 + (a.Y - b.Y) ^ 2 + (a.Z - b.Z) ^ 2) end
    local lives = 1
    local function restart(slot)                   -- the game closed and started again: nothing of the mod's memory is left
        T.keys, T.loops, T.log, T.slot, T.boxes, T.paused, T.wall, T.blocked, T.water, T.mode = {}, {}, {}, slot or "savegame_0", {}, false, nil, nil, 20.0, 4
        lives = lives + 1
        T.pawn.path = "SN2PlayerCharacter_" .. lives
        T.body()
        assert(loadfile(MODDIR .. "/Scripts/main.lua"))()
        G = GOMG_TP; S = G.S
    end
    local function clean(slot) os.remove(path(slot)); restart(slot) end
    local function button() return S.ui and T.read(S.ui.deathBtn) or {} end
    local function trouble() for _, l in ipairs(T.log) do if l:find("ERROR", 1, true) then return l end end return nil end

    if MODE == "deathkey" then                     -- the key's name, the player's own: in the line, on the button, and it is the one that works
        be(-300000, 400000, -9000); ticks(2); swim(45, 0, 0, 40)
        local dead = die(); ticks(40)
        ok(shown() == "Press " .. K .. " to go back to where you died.", "the line names the key that is set: " .. shown())
        key("F7"); slide(); ok(button()[1] == K .. "  Back to where you died", "and so does the button: " .. tostring(button()[1]))
        key("F7"); slide(); key(K); landed()
        ok(gap(at(), dead) < 1300 and file() == nil, "and " .. K .. " takes you there")
        ok(shown():find(K .. " takes you back.", 1, true), "where it is named again: " .. shown())
        return pass, fails
    end

    -- ── one death, all the way ──
    be(-300000, 400000, -9000); ticks(3)
    ok(S.death == nil and shown() == "", "a world with no death says nothing")
    key("F7"); slide(); ok(#button() == 0, "and has no button"); ok(S.ui.backText.str == "F9  Back", "Back has its key")
    local w = byId["a1847838"]
    typed(string.format("/tp %d %d %d", w.x, w.y, w.z)); key("RETURN"); landed()
    local old = { x = S.back.x, y = S.back.y, z = S.back.z }       -- where Return goes: before that trip
    be(-300000, 400000, -9000); ticks(1); swim(45, 0, 0, 60); swim(0, 45, -10, 20)
    local dead = at()
    down()
    ok(shown() == "" and file() == nil, "down is not dead yet: nothing said, nothing kept")
    local where = at(); key("F9"); ok(gap(at(), where) == 0 and shown() == "Not while you're down.", "down, the key moves nobody: " .. shown())
    printed(120)
    ok(file() ~= nil, "dead: kept at once, so quitting on the respawn screen loses nothing")
    ok(not shown():find("Press", 1, true), "and the line doesn't show while you are dead: " .. shown())
    where = at(); key("F9"); ok(gap(at(), where) == 0, "dead, the key moves nobody"); key("F7"); ok(not S.open, "and the panel stays shut")
    ticks(60); ok(not shown():find("Press", 1, true), "however long the respawn screen is up")
    up(); ok(not shown():find("Press", 1, true), "not in the moment you wake up")
    ticks(40)
    ok(shown() == "Press F9 to go back to where you died.", "up again: the line, and it names the key: " .. shown())
    ok(S.toastLeft > 100, "long enough to read (" .. S.toastLeft / 10 .. " s left)")
    ok(S.back and S.back.x == old.x and S.back.y == old.y and S.back.z == old.z, "the Return spot is the one from before the death")
    key("F7"); slide()
    local b = button()
    ok(b[1] == "F9  Back to where you died", "the button is in the panel: " .. tostring(b[1]))
    local place = {}
    for i, k in ipairs(S.ui.deathBtn.parent.kids) do place[k] = i end
    ok(place[S.ui.deathBtn] and place[S.ui.list] == place[S.ui.deathBtn] + 1, "right on top of the list")
    ok(b[2] == string.format("%s  ·  %s", G.depthOf(dead.Z), G.farText(gap(dead, T.at) / 100)), "with how deep and how far: " .. tostring(b[2]))
    ok(S.ui.backText.str == "Back", "Back gives its key to it: " .. S.ui.backText.str)
    click(S.ui.deathBtn)
    ok(not S.open and shown() == "Going to where you died…", "a click on it goes: " .. shown())
    landed()
    local things = T.boxes[#T.boxes].at
    local d, mine = gap(at(), things), false
    for _, q in ipairs(been) do if gap(q, T.at) < 1 then mine = true end end
    ok(d >= 250 and d <= 1200, "beside the box, not on it (" .. math.floor(d) .. " cm)")
    ok(mine, "on a spot you swam through yourself")
    local want = math.deg(math.atan(things.Y - T.at.Y, things.X - T.at.X))
    ok(math.abs((T.yaw - want + 180) % 360 - 180) < 1, string.format("facing it (%.0f, it is at %.0f)", T.yaw, want))
    ok(shown():find("^You're where you died%.  Your things: %d+ m %a+") and shown():find("F9 takes you back.", 1, true), "and it says so: " .. shown())
    ok(file() == nil and S.death == nil, "gone back: done with it, the file too")
    ok(S.back.x == old.x and S.back.y == old.y, "the Return spot is still the old one")
    key("F7"); slide(); ok(#button() == 0 and S.ui.backText.str == "F9  Back", "the button is gone, Back has its key again"); key("F7"); slide()
    key("F9"); landed(); ok(math.abs(T.at.X - old.x) < 1 and math.abs(T.at.Y - old.y) < 1, "and the key goes to that old spot")
    key("F9"); landed(); ok(gap(at(), things) <= 1200, "and swaps back")
    ticks(80); ok(not shown():find("Press", 1, true), "the line doesn't come again")
    ok(not trouble(), "no error in the log: " .. tostring(trouble()))

    -- ── across a restart, and only in its own save ──
    clean(); be(-300000, 400000, -9000); ticks(2); swim(45, 0, 0, 40); dead = die(); ticks(40)
    local kept = file()
    restart(); BED = at(); ticks(20)
    ok(shown() == "", "started again: nothing said while the world still loads")
    swim(0, 45, 0, 3); ok(shown() == "Press F9 to go back to where you died.", "you move: the line is back: " .. shown())
    ok(file() == kept, "the file is as it was")
    restart("savegame_1"); be(-320000, 420000, -900); ticks(30); swim(45, 0, 0, 4)
    ok(S.death == nil and shown() == "", "another save knows nothing of it")
    key("F7"); slide(); ok(#button() == 0, "no button there"); key("F7"); slide()
    where = at(); key("F9"); ok(gap(at(), where) == 0 and shown():find("Nowhere to go back to yet", 1, true), "and the key doesn't go there: " .. shown())
    swim(45, 0, 0, 40); local there = die(); ticks(40)
    ok(file("savegame_1") and file("savegame_1") ~= kept and file() == kept, "each save has its own")
    restart(); be(BED.X, BED.Y, BED.Z); ticks(2); key("F9"); landed()
    ok(gap(at(), dead) <= 1300, "the first save's still goes to its own"); ok(file() == nil and file("savegame_1") ~= nil, "and leaves the other alone")
    ok(S.back and gap({ X = S.back.x, Y = S.back.y, Z = S.back.z }, BED) < 1, "with no Return spot yet, Return is where you were")
    os.remove(path("savegame_1"))
    -- a save loaded without closing the game: the body may even have the same name
    clean(); be(-300000, 400000, -9000); ticks(2); swim(45, 0, 0, 40); die(); ticks(40)
    local body = T.pc.Pawn
    T.pc.Pawn = T.object("BP_MainMenuPawn_C"); T.pc.Pawn.IsA = function() return false end; ticks(10)
    T.slot = "savegame_1"; T.body(); T.pc.Pawn = body; be(-320000, 420000, -900); ticks(3)
    ok(S.death == nil, "by way of the main menu into another save: not there either")
    T.slot = "savegame_0"
    -- the game doesn't say which save it is: kept for as long as you are in it, in no file, and not taken into the next world
    clean(); T.slot = nil; be(-300000, 400000, -9000); ticks(3); swim(45, 0, 0, 40); die(); ticks(40)
    ok(S.worldKey == "all" and S.death and shown():find("^Press F9") and not io.open(path("all")), "a save with no name: remembered, not written")
    T.pc.Pawn = T.object("BP_MainMenuPawn_C"); T.pc.Pawn.IsA = function() return false end; ticks(150); T.body(); T.pc.Pawn = body; ticks(5); swim(45, 0, 0, 3)
    ok(S.death == nil and not shown():find("Press", 1, true), "and gone with it")
    -- a world you just started has no slot in its URL, but the save system has: its death is there when you load it later
    clean("savegame_3"); T.slot, T.newSlot = nil, "savegame_3"; be(-300000, 400000, -9000); ticks(3); swim(45, 0, 0, 40); dead = die(); ticks(40)
    ok(S.worldKey == "savegame_3" and file("savegame_3") ~= nil, "a new world: kept under the save it will be (" .. tostring(S.worldKey) .. ")")
    ok(S.tickFile:find("ticks%-savegame_3%.txt$"), "and so are its ticks")
    T.newSlot = nil; restart("savegame_3"); be(BED.X, BED.Y, BED.Z); ticks(3); swim(45, 0, 0, 3); ok(S.death and shown():find("^Press F9"), "and there when that save is loaded")
    restart("savegame_3"); T.slot, T.newSlot = nil, "savegame_3"; be(-320000, 420000, -900); ticks(3); swim(45, 0, 0, 3)
    ok(S.death == nil and shown() == "" and file("savegame_3") == nil, "another new world in the same slot doesn't get the old one's death")
    T.newSlot = nil
    T.slot = "savegame_0"

    -- ── a trip somewhere else while a death waits: the line doesn't promise the key for the way back (12-13, in the game: it did) ──
    clean(); be(-300000, 400000, -9000); ticks(2); swim(45, 0, 0, 40); dead = die(); ticks(40)
    key("F7"); slide(); typed(string.format("/tp %d %d %d", w.x, w.y, w.z)); key("RETURN"); landed()
    ok(shown():find(K .. " goes to where you died first.", 1, true) and not shown():find("takes you back", 1, true), "a trip with a death waiting: " .. shown())
    key("F7"); slide(); click(S.ui.backBtn); landed(); ok(shown() == "Back where you were.  " .. K .. " goes to where you died first.", "and back from it by the button: " .. shown())
    key(K); landed(); ok(gap(at(), dead) <= 1300 and shown():find(K .. " takes you back.", 1, true), "the key does go there, and then it is Return again: " .. shown())

    -- ── on the bed a new world wakes you up on, or held by anything else: no trip, by list or by key (12-13, in the game: it broke the body) ──
    clean(); be(-300000, 400000, -9000); ticks(2); swim(45, 0, 0, 40); dead = die(); ticks(40)
    T.held = T.object("BP_BioBed_C"); T.held.IsA = function() return false end; T.held.GetClass = function() return { GetFName = function() return { ToString = function() return "BP_BioBed_C" end } end } end; where = at()
    key("F7"); slide(); typed(string.format("/tp %d %d %d", w.x, w.y, w.z)); key("RETURN"); ticks(5)
    ok(gap(at(), where) == 0 and not S.pending and not S.back and shown() == "Something has hold of you. Stand up, or get free, first.", "held by a bed: you stay, and it says why: " .. shown())
    key(K); ticks(5); ok(gap(at(), where) == 0 and S.death and file() ~= nil, "the key too, and the death still waits")
    T.held = nil; key(K); landed(); ok(gap(at(), dead) <= 1300, "free again: it goes")

    -- ── a window of the game's is open: the PDA, a box, a fabricator (the cursor is there), the pause menu (the world stands still) ──
    clean(); be(-300000, 400000, -9000); ticks(2); swim(45, 0, 0, 40)
    key("F7"); slide(); typed(string.format("/tp %d %d %d", w.x, w.y, w.z)); key("RETURN"); landed(); where = at()
    local spot, WORDS = S.back, "Close the game's window first."
    for _, deadToo in ipairs({ false, true }) do
        if deadToo then be(-300000, 400000, -9000); swim(45, 0, 0, 40); dead = die(); ticks(40); where = at() end
        for _, win in ipairs({ { "its cursor", true, false }, { "the pause menu", true, true }, { "the pause menu, no cursor (a controller)", false, true } }) do
            T.pc.bShowMouseCursor, T.paused = win[2], win[3]; T.games = 0
            local what = win[1] .. (deadToo and ", a death waiting" or ", a Return spot")
            key(K); ok(shown() == WORDS and gap(at(), where) == 0 and not S.pending, what .. ": you stay, and it says why: " .. shown()); ticks(40)
            ok(S.back == spot and (not deadToo or (S.death and file() ~= nil)), what .. ": the spot it would have gone to is still there")
            ok(T.games == 0 and T.pc.bShowMouseCursor == win[2], what .. ": the input is left to the window (" .. T.games .. ")")
            key("F7"); ok(not S.open and T.games == 0, what .. ": the panel doesn't open over it")
            T.pc.bShowMouseCursor, T.paused = false, false
        end
    end
    key(K); landed(); ok(gap(at(), dead) <= 1300, "closed: the key goes")
    key("F7"); slide(); typed(string.format("/tp %d %d %d", w.x, w.y, w.z)); key("RETURN"); landed(); ok(gap(at(), { X = w.x, Y = w.y, Z = w.z }) < 1 and not T.pc.bShowMouseCursor, "our own panel's cursor doesn't count: Enter goes")
    key("F7"); slide(); click(S.ui.backBtn); landed(); ok(gap(at(), { X = w.x, Y = w.y, Z = w.z }) > 1000, "its Back button too"); key("F7"); slide(); key(K); landed(); ok(gap(at(), { X = w.x, Y = w.y, Z = w.z }) < 1 and not S.open, "and the key with the panel open")
    -- a window opened on the way
    key(K); T.pc.bShowMouseCursor = true; T.games = 0; landed(); ok(T.games == 0 and not S.pending, "the PDA opened right after the key: the trip ends as always, the input is left alone (" .. T.games .. ")"); T.pc.bShowMouseCursor = false
    key(K); ticks(5); T.paused = true; ticks(80); ok(S.pending and not shown():find("swaps again", 1, true), "the pause menu in the middle of it: not judged while the world stands still: " .. shown())
    be(T.at.X + 3000, T.at.Y, T.at.Z); T.paused = false; ticks(3); ok(not S.pending and shown():find("didn't hold", 1, true), "and judged when it runs again: " .. shown())
    -- Esc closes the panel and opens the pause menu
    key("F7"); slide(); T.paused = true; T.games = 0; key("ESCAPE"); ok(not S.open and T.pc.bShowMouseCursor and T.games == 0, "Esc in our panel: it goes, and the pause menu keeps its cursor"); ticks(30); ok(T.games == 0, "for as long as it is up")
    T.paused, T.pc.bShowMouseCursor = false, false; slide(); ticks(2); ok(T.games == 1 and not T.pc.bShowMouseCursor, "and when it is closed the keyboard is the game's again (" .. T.games .. ")"); ticks(20); ok(T.games == 1, "once")
    key("F7"); slide(); T.paused = true; key("ESCAPE"); T.paused, T.pc.bShowMouseCursor = false, false; key("F7"); slide(); ok(S.open and T.pc.bShowMouseCursor, "the panel opened again at once"); ticks(5); ok(T.pc.bShowMouseCursor, "keeps its own cursor"); key("F7"); slide()
    -- a death with the panel open (alone there is no "down" first: the record, the respawn and the pause come in one), and the PDA opened
    -- before the mod gives the keyboard back
    be(-300000, 400000, -9000); swim(45, 0, 0, 10); key("F7"); slide(); printed(); up(); T.games = 0; T.pc.bShowMouseCursor = true; ticks(40)
    ok(T.games == 0 and T.pc.bShowMouseCursor, "the PDA opened right after the respawn keeps its input (" .. T.games .. ")"); T.pc.bShowMouseCursor = false; ticks(2); ok(T.games == 1, "and closed, the keyboard is the game's (" .. T.games .. ")")
    be(-300000, 400000, -9000); swim(45, 0, 0, 12); key("F7"); slide(); printed(); up(); T.games = 0; ticks(40); ok(T.games == 1, "without one it has it as soon as you are up (" .. T.games .. ")")

    -- ── the next death takes its place ──
    clean(); be(-300000, 400000, -9000); ticks(2); swim(45, 0, 0, 40); local first = die(); ticks(40)
    be(-280000, 420000, -12000); swim(45, 0, 0, 40); local second = die(); ticks(40)
    local one, kinds = file(), 0
    for _ in one:gmatch("died") do kinds = kinds + 1 end
    ok(kinds == 1 and gap({ X = S.death.x, Y = S.death.y, Z = S.death.z }, second) < 1, "the last death is the one that is kept")
    key("F9"); landed(); ok(gap(at(), second) <= 1300 and gap(at(), first) > 10000, "and the one it goes to")

    clean(); be(-300000, 400000, -9000); ticks(2); swim(45, 0, 0, 40); die(); ticks(10); be(-280000, 420000, -12000); second = die(); ticks(40)
    ok(S.death and gap({ X = S.death.x, Y = S.death.y, Z = S.death.z }, second) < 1 and shown():find("^Press F9"), "also when it comes before you were quite up")

    -- ── what is no death ──
    clean(); be(-300000, 400000, -9000); ticks(2); swim(45, 0, 0, 40)
    down(); ticks(50); T.alive = true; ticks(60)
    ok(file() == nil and S.death == nil and shown() == "", "down, and helped up again: no death")
    swim(45, 0, 0, 2); key("F7"); ok(S.open, "and the mod works as before"); key("F7"); slide()
    record("RespawnReason.Unstuck"); T.paused = true; ticks(10); T.at = { X = BED.X, Y = BED.Y, Z = BED.Z }; T.paused = false; ticks(60)
    ok(file() == nil and shown() == "", "the game's own unstuck: no death")
    die(); ticks(40); ok(file() ~= nil, "and a real one after it counts")

    -- ── another player's box beside it ──
    clean(); be(-300000, 400000, -9000); ticks(2); swim(45, 0, 0, 40)
    local l = at(); down(); T.boxes[1] = box({ X = l.X + 10, Y = l.Y, Z = l.Z }, "PlayerState_friend"); printed(700); up(); ticks(40)
    ok(S.death.box and S.death.box.x == l.X + 700, "your own box is the one, not the nearer one of somebody else")
    key("F9"); landed(); d = gap(at(), T.boxes[2].at); ok(d >= 250 and d <= 1200, "and you land beside yours (" .. math.floor(d) .. " cm)")

    -- ── hot and deep: the line, the button and the arrival say so, and the key still goes ──
    clean(); be(-285000, 455000, -9000); T.water = 85.0; ticks(2); swim(45, 0, 0, 40); dead = die(); T.water = 20.0; ticks(40)
    ok(shown() == "Press F9 to go back to where you died.\nThe water there is 85 °C. Without Heat Tolerance you last about 20 seconds.", "hot water: the line says so: " .. shown())
    key("F7"); slide(); ok(button()[2]:find("85 °C water: bring Heat Tolerance", 1, true), "and the button: " .. tostring(button()[2])); key("F7"); slide()
    restart(); be(BED.X, BED.Y, BED.Z); ticks(3); swim(45, 0, 0, 3); ok(shown():find("The water there is 85 °C", 1, true), "also after a restart: " .. shown())
    key("F9"); landed()
    ok(gap(at(), dead) <= 1300, "it still takes you there")
    ok(shown():find("\nThe water here is 85 °C. Without Heat Tolerance you last about 20 seconds.  F9 takes you back.", 1, true), "and says it there: " .. shown())
    -- the gauge keeps the water you left until your first stroke (seen 12-13: the respawn room "85 °C", after a death in hot water)
    clean(); be(-285000, 455000, -9000); T.water = 85.0; ticks(2); swim(45, 0, 0, 40); die(); ticks(60)
    ok(#S.trail > 0 and not S.trail[1].water, "the bed you wake up in isn't called hot because you died in hot water: " .. tostring(S.trail[1] and S.trail[1].water))
    be(-310000, 400000, -9000); ticks(3); die(); ok(not S.dead.heat, "nor a place you die in before your first stroke: " .. tostring(S.dead.heat)); ticks(60)
    for _, g in ipairs(S.death.go) do ok(not g.heat or g.how == "list", "and no way back to it says so (" .. g.how .. ")") end
    clean(); be(-310000, 400000, -9000); T.water = 20.0; ticks(2); swim(45, 0, 0, 5); be(-285000, 455000, -9000); ticks(6); T.water = 85.0; swim(45, 0, 0, 14); die(); ticks(40)
    local cold = 0; for _, g in ipairs(S.death.go) do if g.how == "way" and not g.heat then cold = cold + 1 end end
    ok(S.death.heat == 85 and S.death.go[1].how == "way" and cold == 0, "where a trip set you down in hot water is hot too, however cool the place you left (" .. cold .. ")")
    clean(); be(-309000, 459000, -31000); T.water = 112.0; ticks(2); swim(45, 0, 0, 40); die(); ticks(40)
    ok(shown():find("It's 310 m down: watch your air. The water there is 112 °C, too hot even with Heat Tolerance.", 1, true), "deep, and past what the adaptation takes: " .. shown())
    key("F7"); slide(); ok(button()[2]:find("310 m down", 1, true) and button()[2]:find("watch your air\n112 °C water, too hot even with Heat Tolerance", 1, true), "on the button too: " .. tostring(button()[2])); key("F7"); slide()
    key("F9"); landed(); ok(gap(at(), BED) > 10000 and shown():find("310 m down: watch your air", 1, true), "and there: " .. shown())
    clean(); be(-300000, 400000, -9000); ticks(2); swim(45, 0, 0, 40); die(); ticks(40)
    ok(not shown():find("°C", 1, true) and not shown():find("air", 1, true), "cool and shallow says neither")

    -- ── when the spot beside it is no good ──
    local best = S.death.go[1]
    T.blocked = function(q) return gap(q, { X = best.x, Y = best.y, Z = best.z }) < 1 end
    key("F9"); landed(); ok(gap(at(), { X = best.x, Y = best.y, Z = best.z }) > 100 and gap(at(), BED) > 1000 and file() == nil, "blocked: the next one")
    clean(); be(-300000, 400000, -9000); ticks(2); swim(45, 0, 0, 40); die(); ticks(40)
    T.blocked = function() return true end
    key("F9"); ok(gap(at(), BED) < 1 and file() ~= nil and shown():find("stayed put", 1, true), "all of them blocked: you stay, and it is kept: " .. shown())
    T.blocked = nil
    local function shove(times) local n = 0; return function() n = n + 1; ticks(5); if n <= times then be(T.at.X + 800, T.at.Y, T.at.Z) end end end
    local go = S.death.go; key("F9"); local s = shove(1); s()
    ticks(1); ok(gap(at(), { X = go[2].x, Y = go[2].y, Z = go[2].z }) < 1, "shoved out of the first: the second"); landed(); ok(file() == nil, "which holds, so it is done with")
    clean(); be(-300000, 400000, -9000); ticks(2); swim(45, 0, 0, 40); die(); ticks(40)
    key("F9"); s = shove(9); for _ = 1, 9 do if S.pending then s(); ticks(1) end end
    ok(not S.pending and gap(at(), BED) < 1 and file() ~= nil and shown():find("No spot near where you died held", 1, true), "none holds: back where you were, and it is kept: " .. shown())
    -- you never moved there yourself: open water round it, on the side with no wall, and never through one
    clean(); be(-300000, 400000, -9000); ticks(1)
    T.wall = function(a, b) return math.max(a.X, b.X) > -299900 or a.Z ~= b.Z and math.max(a.Y, b.Y) > 400100 end
    die(); ticks(40); T.wall = nil
    local g = S.death.go[1]
    ok(g and g.how == "round" and g.x <= -299900 and g.y <= 400100 and math.abs(gap({ X = g.x, Y = g.y, Z = g.z }, { X = -300000, Y = 400000, Z = -9000 }) - 300) < 2, "open water round it, not behind the wall")
    -- and where everything is solid: the nearest place that is safe, a landing of the list
    clean(); be(-300000, 400000, -9000); ticks(1); T.wall = function() return true end; die(); ticks(40); T.wall = nil
    local near, nd
    for _, p in ipairs(PL.places) do local q = dist(p, { X = -300000, Y = 400000, Z = -9000 }); if not nd or q < nd then near, nd = p, q end end
    g = S.death.go[1]; ok(g.how == "list" and g.x == near.x and g.y == near.y, "nothing beside it: the nearest landing of the list")
    key("F9"); landed(); ok(T.at.X == near.x and shown():find("^This is the nearest safe spot to your things: they're %d+ m %a+"), "and it says which way they are: " .. shown())
    clean(); be(-300000, 400000, -9000); T.water = 85.0; ticks(5); T.wall = function() return true end; die(); T.water = 20.0; ticks(40); T.wall = nil
    ok(shown():find("The water there is 85 °C", 1, true), "died in hot water"); key("F9"); landed()
    ok(not near.h and T.at.X == near.x and not shown():find("°C", 1, true), "but that landing is cool, and it doesn't say it is hot: " .. shown())
    -- in a base or on land: a floor, held until it is there
    clean(); be(-300000, 400000, -9000); T.mode = 1; ticks(2); swim(45, 0, 0, 40); dead = die(); ticks(40)
    ok(S.death.go[1].floor, "a death on a floor is kept as one")
    local floor = false
    T.wall = function(a, b) return floor and a.Z > b.Z end
    key("F9")
    for _ = 1, 20 do T.at.Z = T.at.Z - 40; ticks(1) end
    ok(S.pending and math.abs(T.at.Z + 9000) < 1, "held over a floor that hasn't loaded (" .. T.at.Z .. ")")
    floor = true; landed(); ok(not S.pending and math.abs(T.at.Z + 9000) < 50 and file() == nil, "and set down once it has")

    -- ── dying on the way somewhere: the respawn is not a landing that failed ──
    clean(); be(-300000, 400000, -9000); ticks(2)
    key("F7"); slide(); typed(string.format("/tp %d %d %d", w.x, w.y, w.z)); key("RETURN"); ticks(5)
    ok(S.pending, "on the way"); dead = die()
    ok(not S.pending and gap(at(), BED) < 1, "you wake up where the game puts you, the mod doesn't pull you out again")
    ticks(40); ok(gap(at(), BED) < 1 and shown() == "Press F9 to go back to where you died.", "and the line comes: " .. shown())
    ok(S.back and S.back.x == -300000, "Return is where you were before that trip")
    -- with the panel open
    clean(); be(-300000, 400000, -9000); ticks(2); swim(45, 0, 0, 40); key("F7"); slide(); die(); ticks(40); slide()
    ok(not S.open and shown():find("^Press F9"), "a death with the panel open shuts it")

    -- ── by yourself ──
    clean(); be(-300000, 400000, -9000); ticks(2); swim(45, 0, 0, 40); dead = die(); ticks(40)
    be(dead.X, dead.Y + 900, dead.Z); ticks(5); ok(file() ~= nil, "swimming by at 9 m: not back there yet")
    swim(0, -45, 0, 12); ok(file() == nil and S.death == nil, "swam back to it: done with it")

    -- ── co-op: a guest can't be teleported, so nothing is promised ──
    clean(); T.auth = false; be(-300000, 400000, -9000); ticks(2); swim(45, 0, 0, 40); die(); ticks(60)
    ok(file() == nil and shown() == "", "a guest: no line, no file"); key("F7"); slide(); ok(#button() == 0, "no button"); key("F7"); slide(); T.auth = true

    -- ── co-op, the host: nothing pauses, and health may be back while the respawn screen is still up ──
    clean(); be(-300000, 400000, -9000); ticks(2); swim(45, 0, 0, 40); down(); printed(); T.paused, T.alive = false, true; ticks(200)
    ok(shown() == "", "the host, still on the respawn screen: no line (" .. shown() .. ")"); where = at(); key("F9"); ok(gap(at(), where) == 0, "and the key moves nobody")
    up(); ticks(40); ok(shown():find("^Press F9"), "moved to the respawn: there it is")
    -- a respawn a few metres from the spot
    clean(); local bed = BED; be(-300000, 400000, -9000); ticks(2); swim(45, 0, 0, 40); BED = at(); BED.X = BED.X + 300; die(); ticks(150); BED = bed
    ok(shown():find("^Press F9") and file() ~= nil, "woken up right beside it: the line all the same, and it is kept")
    key("F9"); landed(); ok(file() == nil, "till you press the key")

    -- ── a build that says less ──
    clean(); be(-300000, 400000, -9000); ticks(2); T.pawn.RespawnComponent = nil; swim(45, 0, 0, 40); dead = at(); down(); T.boxes[1] = box(at(), "PlayerState_me"); T.paused = true; ticks(10); up(); ticks(40)
    ok(S.death and gap({ X = S.death.x, Y = S.death.y, Z = S.death.z }, dead) < 1 and shown():find("^Press F9"), "no respawn record: seen by the move, at the place you went down")
    clean(); be(-300000, 400000, -9000); ticks(2); T.pawn.HealthSetComponent = nil; swim(45, 0, 0, 40); dead = die(); ticks(40)
    ok(S.death and gap({ X = S.death.x, Y = S.death.y, Z = S.death.z }, dead) < 1 and shown():find("^Press F9"), "no health to read: the record alone will do")
    clean(); be(-300000, 400000, -9000); ticks(2); swim(45, 0, 0, 40); dead = at(); down()
    T.pc.Pawn = nil; ticks(3); T.pawn.path = "SN2PlayerCharacter_new"; T.body(); T.pc.Pawn = T.pawn; T.at = { X = BED.X, Y = BED.Y, Z = BED.Z }; ticks(45)
    ok(S.death and gap({ X = S.death.x, Y = S.death.y, Z = S.death.z }, dead) < 1 and shown():find("^Press F9"), "a new body in place of the old: a death too")
    clean(); be(-300000, 400000, -9000); ticks(2); T.alive = false; swim(45, 0, 0, 60); key("F7"); ok(S.open and S.low == nil, "a health that says down while you swim doesn't shut the mod"); key("F7"); slide()
    clean()
    local function no() error("no such member") end
    for _, k in ipairs({ "HealthSetComponent", "RespawnComponent", "TemperatureTrackerComponent", "PlayerState" }) do T.pawn[k] = setmetatable({}, { __index = no }) end
    T.boxes = { setmetatable({}, { __index = no }) }
    be(-300000, 400000, -9000); ticks(5); swim(45, 0, 0, 40); be(BED.X, BED.Y, BED.Z); ticks(60)
    ok(not trouble() and S.death == nil and shown() == "", "every name gone: nothing said, no error: " .. tostring(trouble()))
    key("F7"); slide(); typed(string.format("/tp %d %d %d", w.x, w.y, w.z)); key("RETURN"); landed(); ok(T.at.X == w.x, "and the rest of the mod works")

    for _, k in ipairs({ "HealthSetComponent", "RespawnComponent", "TemperatureTrackerComponent", "PlayerState" }) do T.unknown[k] = nil end        -- taken away on purpose
    T.unknown.Pawn = nil

    -- ── a file somebody spoilt ──
    for _, bad in ipairs({ "", "died\t\n", "died\t1\t2\t3\ngo\t1\t2\t3\t0\t0\tway\n", "died\t-300000\t400000\t-9000\n", "go\t-300000\t400000\t-9000\t0\t0\tway\n", "\0\1\2garbage\nheat\thot\n" }) do
        clean(); local f = io.open(path(), "w"); f:write(bad); f:close(); ticks(3)
        ok(S.death == nil and not trouble(), "a broken file is no death: " .. bad:gsub("%c", " "))
    end
    clean(); local f = io.open(path(), "w"); f:write("died\t-300000\t400000\t-9000\r\nnew thing\t1\r\ngo\t-300300\t400000\t-9000\t0\t0\tway\r\n"); f:close(); ticks(3)
    ok(S.death and S.death.go[1].x == -300300, "a line it doesn't know is skipped")
    -- how often it walks through every object the game has: round a death, never in play
    clean(); be(-300000, 400000, -9000); ticks(2); T.walks = 0; swim(45, 0, 0, 200); ok(T.walks == 0, "in play it never looks for boxes (" .. T.walks .. ")")
    die(); ticks(40); ok(T.walks <= 30, "and a few times round a death (" .. T.walks .. ")")
    os.remove(path())
    ok(next(T.unknown) == nil, "no engine call the stand-in doesn't know: " .. tostring(next(T.unknown)))

elseif MODE == "spoilers" then                     -- ShowSpoilers = yes
    key("F7"); slide()
    local g
    for _, p in ipairs(groupOf.glyphs.list) do if #p.n > 20 then g = p; break end end
    typed(g.n); ok(S.vis[S.sel] and S.vis[S.sel].p.n == g.n and texts(S.sel)[1] == g.n, "spoilers on: a glyph by its words")
    typed("axum glyph"); ok(S.vis[S.sel] and S.vis[S.sel].p.kind == "Axum glyph", "and by its kind")

elseif MODE == "dev" then                          -- the sitting's harness (gamesomg-site tools/sn2-map/tp/dev.lua), its list commands
    T.known.GetTimeSeconds, T.known.IsGamePaused = true, true
    local function cmd(line)
        local f = io.open("gomg_cmd.txt", "w"); f:write(line .. "\n"); f:close()
        ticks(1)
    end
    cmd("selftest")
    cmd("bench")
    for _ = 1, 900 do ticks(1); T.loops[1](); T.loops[16]() end
    cmd("open"); slide()
    cmd("head axum glyphs"); cmd("more"); cmd("rows 6")
    cmd("type stool"); ticks(1); cmd("tick")
    local id = next(S.ticks)
    cmd("tick " .. id); cmd("temp"); cmd("close")
    local f = io.open("gomg_out.txt"); local all = f:read("a"); f:close()
    T.print(all)
    ok(all:find("selftest: %d+ passed, 0 failed") ~= nil, "selftest passes")
    ok(all:find("bench done", 1, true) ~= nil and not all:find("ERROR", 1, true), "bench runs to its end, no errors")
    ok(all:find("more: Axum glyphs, rows ", 1, true) ~= nil, "head and more")
    ok(all:find(id .. " Stool -> true", 1, true) and all:find(id .. " Stool -> false", 1, true) and next(S.ticks) == nil, "tick and untick")
    local most = 0
    for _, g in ipairs(PL.groups) do most = math.max(most, #groupOf[g.id].list) end
    ok(all:find("Show more " .. math.ceil(most / 40) - 1 .. " in ") ~= nil and not all:find("Show more " .. math.ceil(most / 40) .. " in "), "bench presses Show more to the end")
elseif MODE == "time" then
    local function ms(f) local t = os.clock(); f(); return (os.clock() - t) * 1000 end
    local t = ms(function() key("F7") end)
    T.print(string.format("  first open %.1f ms, %d widgets made", t, T.made))
    for _, q in ipairs({ "a", "ax", "jar", "fragment", "zzz", "" }) do
        local m, s = T.made, T.sent
        local took = ms(function() typed(q) end)
        T.print(string.format("  type %-10s %5.1f ms, %3d rows, %4d widgets made, %4d engine calls", "'" .. q .. "'", took, rowsShown(), T.made - m, T.sent - s))
    end
end
return pass, fails
