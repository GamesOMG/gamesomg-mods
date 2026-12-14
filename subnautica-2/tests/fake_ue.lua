-- A stand-in for the few engine calls main.lua makes, so its list can run in a plain Lua 5.4 (tests/listtest.py). It draws
-- nothing: every widget is a table that remembers its text, its visibility and its children. It proves the mod's own logic
-- (what is listed, in what order, what Enter goes to), never how the real engine lays it out or how fast it is.
local T = { made = 0, sent = 0, asked = 0, keys = {}, loops = {}, unknown = {}, log = {} }

local M = {}
T.known = { WidgetTree = true, Font = true, Background = true, WidgetStyle = true, TemperatureRegionTracker = true, OwningPlayerState = true }
local MT = { __index = function(_, k)
    if M[k] then return M[k] end
    if type(k) == "string" and not T.known[k] then T.unknown[k] = true end
    return nil
end }
-- every field set up front, so a miss in __index is always a call the stand-in does not know
local function object(path)
    return setmetatable({ path = path, kids = {}, v = 0, str = "", hovered = false, inView = false, parent = false }, MT)
end
T.object = object

function M.IsValid() return true end
function M.GetFullName(o) return o.path end
function M.IsHovered(o) T.asked = T.asked + 1; return o.hovered == true end
function M.SetText(o, t) T.sent = T.sent + 1; o.str = t.s end
function M.GetText(o) return { ToString = function() return o.str end } end
function M.SetVisibility(o, v) T.sent = T.sent + 1; o.v = v end
function M.IsInViewport(o) return o.inView == true end
function M.AddToViewport(o) o.inView = true end
local function child(o, w) T.sent = T.sent + 1; o.kids[#o.kids + 1] = w; w.parent = o; return object("slot") end
for _, k in ipairs({ "SetContent", "AddChild", "AddChildToVerticalBox", "AddChildToHorizontalBox", "AddChildToCanvas" }) do M[k] = child end
for _, k in ipairs({ "SetFont", "SetColorAndOpacity", "SetAutoWrapText", "SetClipping", "SetBrush", "SetBrushColor", "SetPadding",
                     "SetSize", "SetVerticalAlignment", "SetHorizontalAlignment", "SetAnchors", "SetAlignment", "SetAutoSize",
                     "SetPosition", "SetOffsets", "SetWidthOverride", "SetHeightOverride", "SetHintText",
                     "SetInputMode_UIOnlyEx", "ScrollToStart", "SetControlRotation" }) do
    M[k] = function() T.sent = T.sent + 1 end
end
function M.SetInputMode_GameOnly() T.sent = T.sent + 1; T.games = (T.games or 0) + 1 end      -- how often the mod gave the input back to the game
function M.ScrollWidgetIntoView(_, w, _, _, pad) T.scrolledTo, T.pad = w, pad end
function M.SetKeyboardFocus(o) T.sent = T.sent + 1; T.focus = o end
function M.Create() return object("host") end

-- what a player would read in a widget: the text of everything in it that isn't collapsed or hidden
function T.read(o, out)
    out = out or {}
    if o.v == 1 or o.v == 2 then return out end
    if o.str ~= "" then out[#out + 1] = o.str end
    for _, k in ipairs(o.kids) do T.read(k, out) end
    return out
end

-- the world. What a test turns: where you are, the body's health and the game's respawn record (by the names in the game's type dump),
-- the water, what is solid, the boxes lying about, which save it is, whether the game is paused
T.at, T.slot, T.mode, T.water, T.auth = { X = -337000.0, Y = 433000.0, Z = -500.0 }, "savegame_0", 4, 20.0, true
T.boxes, T.paused, T.alive = {}, false, true
T.wall = nil                                           -- function(a, b, hit): is there something between them
T.blocked = nil                                        -- function(l): does the engine refuse that spot
local pawn = object("SN2PlayerCharacter_1")
T.pawn = pawn
function T.record()                                    -- a respawn record nobody has written to yet
    local none = function() return { TagName = { ToString = function() return "None" end } } end
    return { DeathLocation = { X = 0.0, Y = 0.0, Z = 0.0 }, RespawnLocation = { X = 0.0, Y = 0.0, Z = 0.0 }, RespawnReason = none(), DeathReason = none() }
end
function T.tag(s) return { TagName = { ToString = function() return s end } } end
function T.body()                                      -- every part the mod looks at, healthy and new
    T.alive = true
    pawn.HealthSetComponent = object("HealthSetComponent")
    pawn.HealthSetComponent.IsAlive = function() return T.alive end
    pawn.RespawnComponent = object("RespawnComponent")
    pawn.RespawnComponent.RespawnData = T.record()
    pawn.TemperatureTrackerComponent = object("TemperatureTrackerComponent")
    pawn.TemperatureTrackerComponent.GetTemperature = function() return T.water end
    pawn.PlayerState = object("PlayerState_me")
    pawn.CharacterMovement = setmetatable({}, { __index = function(_, k) if k == "MovementMode" then return T.mode end end })
end
T.body()
pawn.K2_SetActorLocation = function(_, l) T.at = { X = l.X, Y = l.Y, Z = l.Z }; return true end
pawn.GetAttachParentActor = function() return T.held end       -- what has hold of the body: a bed, a vehicle
pawn.IsA = function(_, c) return c.path == "/Script/Subnautica2.SN2PlayerCharacter" end
pawn.HasAuthority = function() if T.unsure then return nil end return T.auth end      -- T.unsure: the game can't say yet whose world it is
pawn.K2_GetActorLocation = function() return { X = T.at.X, Y = T.at.Y, Z = T.at.Z } end
pawn.K2_TeleportTo = function(_, l)
    T.asks = (T.asks or 0) + 1
    if T.blocked and T.blocked(l) then return false end
    T.at = { X = l.X, Y = l.Y, Z = l.Z }
    return true
end
local pc = object("SN2PlayerController_1")
pc.Pawn, pc.bShowMouseCursor = pawn, false
pc.SetControlRotation = function(_, r) T.yaw = r.Yaw end
T.pc = pc
pc.GetControlRotation = function() return { Pitch = 0, Yaw = 0, Roll = 0 } end
local gm = object("GameMode")
T.world = "GameMode_1"                                 -- every world has a game mode of its own, with a name of its own
gm.GetFullName = function() return T.world end
gm.OptionsString = { ToString = function() return T.slot and "?LaunchType=LoadGame?SaveSlotName=" .. T.slot or "?listen" end }
local library = { LineTraceSingle = function(_, _, a, b, _, _, _, _, hit) return T.wall ~= nil and T.wall(a, b, hit) == true end }
package.preload["UEHelpers"] = function()
    return { GetPlayerController = function() return pc end, GetGameModeBase = function() return T.auth and not T.unsure and gm or nil end, GetWorld = function() return nil end,
             GetKismetSystemLibrary = function() return library end }
end

local classes = {}
function StaticFindObject(p)
    classes[p] = classes[p] or object(p)
    if p == "/Script/Engine.Default__GameplayStatics" then classes[p].IsGamePaused = function() return T.paused end end
    return classes[p]
end
function StaticConstructObject(c) T.made = T.made + 1; return object(c.path) end
function FindAllOf(kind) T.walks = (T.walks or 0) + 1; return kind == "SN2PlayerDeathbox" and T.boxes[1] and T.boxes or nil end
-- the save system knows its slot also when the world's URL doesn't (a new world): T.newSlot
function FindFirstOf(kind)
    if kind ~= "UWESaveGameSubsystem" or not T.newSlot then return nil end
    local c = object("UWESaveGameCollection")
    c.ContainerInfo = { SlotName = { ToString = function() return T.newSlot end } }
    return { SaveContext = { SaveGameCollection = c } }
end
function FText(s) assert(type(s) == "string", "FText wants a string, got " .. type(s)); return { s = s } end
function FName(s) return s end
function ExecuteInGameThread(f) f() end
function LoopInGameThreadWithDelay(ms, f)
    local before = T.loops[ms]
    T.loops[ms] = before and function() before(); f() end or f
end
Key = {}                                               -- the names UE4SS knows; any other is nil there too
for w in ("RETURN ESCAPE UP_ARROW DOWN_ARROW LEFT_ARROW RIGHT_ARROW LEFT_MOUSE_BUTTON INSERT HOME END DELETE NUM_ZERO"):gmatch("%S+") do Key[w] = w end
for i = 1, 24 do Key["F" .. i] = "F" .. i end
function RegisterKeyBind(k, f) T.keys[k] = f end
T.print = print
function print(s) T.log[#T.log + 1] = tostring(s) end
return T
