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
