-- BoxerUI's panel under the minimap: it allows for a scaled minimap, and follows it when it moves.
local mm = { scale = 1.1, right = 1226, bottom = 532 }
function mm:GetEffectiveScale() return self.scale end
function mm:GetRight() return self.right end
function mm:GetBottom() return self.bottom end

local made = {}
local function Frame()
    local f = {}
    function f:CreateTexture() return { SetTexture = function() end, SetPoint = function() end } end
    function f:SetPoint(_, _, _, x, y) self.x, self.y = x, y end
    setmetatable(f, { __index = function() return function() end end })
    return f
end
_G.UIParent = { GetWidth = function() return 1366 end, GetHeight = function() return 768 end, GetEffectiveScale = function() return 1 end }
_G.Minimap = mm
_G.CreateFrame = function(_, name) local f = Frame(); if name then made[name] = f end; return f end
_G.BoxerUIDB = { panels = { tracker = { show = true, docked = true, w = 230, h = 250 } } }

local B = { DB = function() return BoxerUIDB end, MODULES = {} }
assert(loadfile("BoxerUI/Panels.lua"))("BoxerUI", { B = B })

local bad = 0
local function Check(what, ok) if not ok then bad = bad + 1; print("FAIL " .. what) end end

local x, y = B.PanelRect("tracker")
Check("a scaled minimap is read in screen units", math.abs(x - (1226 * 1.1 - 230)) < 0.01 and math.abs(y - (532 * 1.1 - 260)) < 0.01)

B.PinTracker()
local panel = made.BoxerUITrackerPanel
Check("the panel is hung under it", panel and math.abs(panel.x - x) < 0.01)

mm.scale = 1
B.PinTracker()
Check("and follows when the minimap changes", math.abs(panel.x - (1226 - 230)) < 0.01 and math.abs(panel.y - (532 - 260)) < 0.01)

print((bad == 0 and "tracker panel: all passed" or ("tracker panel: " .. bad .. " failed")))
os.exit(bad == 0 and 0 or 1)
