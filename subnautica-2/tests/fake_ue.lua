-- A stand-in for the few engine calls main.lua makes, so its list can run in a plain Lua 5.4 (tests/listtest.py). It draws
-- nothing: every widget is a table that remembers its text, its visibility and its children. It proves the mod's own logic
-- (what is listed, in what order, what Enter goes to), never how the real engine lays it out or how fast it is.
local T = { made = 0, sent = 0, asked = 0, keys = {}, loops = {}, unknown = {}, log = {} }

local M = {}
T.known = { WidgetTree = true, Font = true, Background = true, WidgetStyle = true }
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
                     "SetInputMode_GameOnly", "SetInputMode_UIOnlyEx", "ScrollToStart", "SetControlRotation" }) do
    M[k] = function() T.sent = T.sent + 1 end
end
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

-- the world
T.at = { X = -337000.0, Y = 433000.0, Z = -500.0 }
local pawn = object("SN2PlayerCharacter_1")
pawn.GetAttachParentActor = function() return nil end
pawn.IsA = function(_, c) return c.path == "/Script/Subnautica2.SN2PlayerCharacter" end
pawn.HasAuthority = function() return true end
pawn.K2_GetActorLocation = function() return { X = T.at.X, Y = T.at.Y, Z = T.at.Z } end
pawn.K2_TeleportTo = function(_, l) T.at = { X = l.X, Y = l.Y, Z = l.Z }; return true end
local pc = object("SN2PlayerController_1")
pc.Pawn, pc.bShowMouseCursor = pawn, false
pc.GetControlRotation = function() return { Pitch = 0, Yaw = 0, Roll = 0 } end
local gm = object("GameMode")
gm.OptionsString = { ToString = function() return "?LaunchType=LoadGame?SaveSlotName=savegame_0" end }
package.preload["UEHelpers"] = function()
    return { GetPlayerController = function() return pc end, GetGameModeBase = function() return gm end, GetWorld = function() return nil end }
end

local classes = {}
function StaticFindObject(p) classes[p] = classes[p] or object(p); return classes[p] end
function StaticConstructObject(c) T.made = T.made + 1; return object(c.path) end
function FindAllOf() return nil end
function FindFirstOf() return nil end
function FText(s) assert(type(s) == "string", "FText wants a string, got " .. type(s)); return { s = s } end
function FName(s) return s end
function ExecuteInGameThread(f) f() end
function LoopInGameThreadWithDelay(ms, f)
    local before = T.loops[ms]
    T.loops[ms] = before and function() before(); f() end or f
end
Key = setmetatable({}, { __index = function(_, k) return k end })
function RegisterKeyBind(k, f) T.keys[k] = f end
T.print = print
function print(s) T.log[#T.log + 1] = tostring(s) end
return T
