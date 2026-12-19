-- Pillbox's melee swing timer (no game needed): lua tests/pillswing.lua
local now, made = 100, {}
GetTime = function() return now end
local function Frame()
    local f = { shown = true, scripts = {} }
    setmetatable(f, { __index = function(_, k) if type(k) == "string" and k:match("^%u") then return function() end end end })
    f.Show = function(s) s.shown = true end
    f.Hide = function(s) s.shown = false end
    f.SetScript = function(s, n, fn) s.scripts[n] = fn end
    f.SetValue = function(s, v) s.value = v end
    f.SetText = function(s, t) s.text = t end
    f.CreateFontString = function() return Frame() end
    f.CreateTexture = function() return Frame() end
    made[#made + 1] = f
    return f
end
CreateFrame = function() return Frame() end
UIParent = Frame()
Enum = { PlayerSwingType = { MainHand = 1, OffHand = 2, Ranged = 3 } }
local db, heard = { swing = false, swingX = 0, swingY = 0 }, {}
local F = { DB = function() return db end, Print = function() end, Draggable = function() end, Hidden = function() return false end,
    On = function(e, fn) heard[e] = fn end }
assert(loadfile("PillboxUF/Swing.lua"))("PillboxUF", { F = F })
local start = #made
heard.PLAYER_SWING("PLAYER_SWING", 2.6, 1)
assert(#made == start, "off until ticked: nothing is built")
db.swing = true
heard.PLAYER_SWING("PLAYER_SWING", 2.6, 3)
assert(#made == start, "a bow shot makes no bar")
heard.PLAYER_SWING("PLAYER_SWING", 2.6, 1)
local holder, main
for _, f in ipairs(made) do if f.scripts.OnUpdate then holder = f end end
for _, f in ipairs(made) do if f.value and not main then main = f end end
assert(holder.shown and main.shown)
now = 101.6; holder.scripts.OnUpdate(holder)
assert(math.abs(main.value - 1.6) < 0.001, "filled by the time gone: " .. main.value)
now = 110; holder.scripts.OnUpdate(holder)
assert(not main.shown and not holder.shown, "goes away when the swinging stops")
print("ok    the swing timer: off until ticked, fills, hides")