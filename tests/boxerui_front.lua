-- Popups and windows never share a layer with the BoxerUI window in a tangle. Run: lua tests\boxerui_front.lua
local made = {}
local function Frame(strata)
    local f = { strata = strata, shown = true, raised = 0, hooks = {} }
    f.GetFrameStrata = function(s) return s.strata end
    f.SetFrameStrata = function(s, v) s.strata = v end
    f.SetToplevel = function(s, v) s.top = v end
    f.IsShown = function(s) return s.shown end
    f.Raise = function(s) s.raised = s.raised + 1 end
    f.HookScript = function(s, e, fn) s.hooks[e] = fn end
    return setmetatable(f, { __index = function(_, k) if k:find("^boxer") then return nil end return function() return nil end end })
end
function CreateFrame() local f = Frame(); made[#made + 1] = f; return f end
local ns = { B = {} }
assert(loadfile("BoxerUI/Popups.lua"))("BoxerUI", ns)
local B = ns.B
local failed, passed = 0, 0
local function check(name, ok) if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end end
BoxerUIWindow, BragBook_Window = Frame("DIALOG"), Frame("HIGH")
B.FrontAll()
check("the window comes up as one piece", BoxerUIWindow.top == true and BoxerUIWindow.raised == 1)
check("a lower window is brought level, so it is not hidden behind", BragBook_Window.strata == "DIALOG")
BragBook_Window.hooks.OnShow(BragBook_Window)
check("opening it again brings it to the front", BragBook_Window.raised == 2)
print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end