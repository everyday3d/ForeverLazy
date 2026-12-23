-- BoxerUI per-character settings and quick keybind (no game needed): lua tests/boxerui_profiles.lua
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = xpcall(fn, debug.traceback)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end
local function Frame(name)
    return setmetatable({ name = name, shown = true, events = {} }, { __index = function(t, k) return function(self, ...)
        if k == "SetScript" then local ev, fn = ...; self["on" .. ev] = fn end
        if k == "RegisterEvent" then self.events[(...)] = true end
        if k == "Show" then self.shown = true elseif k == "Hide" then self.shown = false end
        if k == "IsShown" then return self.shown end
        if k == "CreateFontString" or k == "CreateTexture" then return Frame() end
        return self end end })
end
CreateFrame = function(kind, name) local f = Frame(name); if name then _G[name] = f end; return f end
UIParent, SlashCmdList, UISpecialFrames = Frame("UIParent"), {}, {}
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
local me = "Alpha"
UnitName = function() return me end
GetRealmName = function() return "Realm" end
C_AddOns = { IsAddOnLoaded = function() return false end, DoesAddOnExist = function() return false end, GetAddOnEnableState = function() return 0 end }

local function Fresh()
    BoxerUIDB = {}
    PillboxUFDB, GabbyDB = { size = "big", locked = true }, { chat = 1 }
    local ns = {}
    for _, f in ipairs({ "Core", "Backup", "Profiles" }) do assert(loadfile("BoxerUI/" .. f .. ".lua"))("BoxerUI", ns) end
    return ns
end

test("by default a character shares the account's settings", function()
    local ns = Fresh()
    assert(not ns.B.IsPerChar("pillbox"))
    ns.B.ProfilesStart()
    assert(PillboxUFDB.size == "big")
end)

test("ticking a module makes this character's copy; changes stay with the character", function()
    local ns = Fresh()
    local pill = PillboxUFDB                    -- the table the addon holds
    ns.B.SetPerChar("pillbox", true)
    assert(PillboxUFDB == pill and pill.size == "big", "same table, same values to start")
    pill.size = "small"                         -- the player changes it on this character
    ns.B.ProfilesStop()                         -- logout
    assert(pill.size == "big", "the account's settings are back")
    assert(BoxerUIDB.chars["Alpha-Realm"].data.pillbox.PillboxUFDB.size == "small", "the character's are kept")
    assert(GabbyDB.chat == 1, "other modules untouched")
end)

test("next login the character's own settings come back, other characters see the account's", function()
    local ns = Fresh()
    ns.B.SetPerChar("pillbox", true)
    PillboxUFDB.size = "small"
    ns.B.ProfilesStop()
    local saved = BoxerUIDB
    -- same character, next session
    local ns2 = {}
    for _, f in ipairs({ "Core", "Backup", "Profiles" }) do assert(loadfile("BoxerUI/" .. f .. ".lua"))("BoxerUI", ns2) end
    BoxerUIDB = saved
    ns2.B.ProfilesStart()
    assert(PillboxUFDB.size == "small")
    ns2.B.ProfilesStop()
    -- another character
    me = "Beta"
    ns2.B.ProfilesStart()
    assert(PillboxUFDB.size == "big", "Beta shares the account's")
    me = "Alpha"
end)

test("unticking puts the account's settings back at once", function()
    local ns = Fresh()
    ns.B.SetPerChar("gabby", true)
    GabbyDB.chat = 7
    ns.B.SetPerChar("gabby", false)
    assert(GabbyDB.chat == 1)
    ns.B.ProfilesStop()
    assert(GabbyDB.chat == 1)
end)

test("BoxerUI's own settings can be per character, but the list of characters and the backup stay with the account", function()
    local ns = Fresh()
    BoxerUIDB.panels = { left = { show = true } }
    BoxerUIDB.backup = { original = { time = "x" } }
    ns.B.SetPerChar("boxer", true)
    BoxerUIDB.panels = { left = { show = false } }
    ns.B.ProfilesStop()
    assert(BoxerUIDB.panels.left.show == true)
    assert(BoxerUIDB.backup and BoxerUIDB.backup.original and BoxerUIDB.chars)
end)

test("copy from another character", function()
    local ns = Fresh()
    ns.B.SetPerChar("pillbox", true)
    PillboxUFDB.size = "alpha-size"
    ns.B.ProfilesStop()
    me = "Beta"
    ns.B.SetPerChar("pillbox", true)
    local list = ns.B.CopySources()
    assert(#list == 1 and list[1] == "Alpha-Realm")
    assert(ns.B.CopyFromChar("Alpha-Realm"))
    assert(PillboxUFDB.size == "alpha-size")
    ns.B.ProfilesStop()
    me = "Alpha"
end)

-- quick keybind
local bindings = {}
GetBindingKey = function(cmd) local out = {}; for k, c in pairs(bindings) do if c == cmd then out[#out + 1] = k end end; table.sort(out); return out[1], out[2] end
SetBinding = function(key, cmd) bindings[key] = cmd end
local saved = 0
SaveBindings = function() saved = saved + 1 end
GetCurrentBindingSet = function() return 1 end
InCombatLockdown = function() return false end
IsAltKeyDown = function() return false end
IsControlKeyDown = function() return false end
local shift = false
IsShiftKeyDown = function() return shift end

test("a key pressed over a button is bound to that button's game command", function()
    local ns = Fresh()
    assert(loadfile("BoxerUI/KeyBind.lua"))("BoxerUI", ns)
    assert(ns.B.BindQuick("ACTIONBUTTON3", "A"))
    assert(bindings.A == "ACTIONBUTTON3" and saved > 0)
    assert(ns.B.BindQuick("ACTIONBUTTON3", "B") and ns.B.BindQuick("ACTIONBUTTON3", "C"))
    assert(bindings.A == nil and bindings.B and bindings.C, "a third key replaces the oldest")
    assert(ns.B.ClearQuick("ACTIONBUTTON3"))
    assert(next(bindings) == nil)
end)

test("modifier keys alone do nothing, and a combination is written as the game writes it", function()
    local ns = Fresh()
    assert(loadfile("BoxerUI/KeyBind.lua"))("BoxerUI", ns)
    assert(ns.B.KeyCombo("LSHIFT") == nil)
    shift = true
    assert(ns.B.KeyCombo("F") == "SHIFT-F")
    shift = false
end)

test("not in combat only", function()
    local ns = Fresh()
    assert(loadfile("BoxerUI/KeyBind.lua"))("BoxerUI", ns)
    InCombatLockdown = function() return true end
    assert(ns.B.BindQuick("ACTIONBUTTON1", "Z") == false)
    assert(ns.B.SetKeyBind(true) == false)
    InCombatLockdown = function() return false end
end)

test("a module that now runs inside BoxerUI starts from the settings its separate addon had, once", function()
    local ns = Fresh()
    BoxerUIDB.backup = { original = { vars = { PillboxUFDB = { size = "mine" }, GabbyDB = { chat = 9 } } } }
    PillboxUFDB, GabbyDB = {}, nil
    ns.B.embedded.pillbox = true                  -- Pillbox runs inside BoxerUI; Gabby does not
    ns.B.Migrate()
    assert(PillboxUFDB.size == "mine", "Pillbox starts from its old settings")
    assert(GabbyDB == nil, "a module that is not built in is left alone")
    PillboxUFDB.size = "changed"
    ns.B.Migrate()
    assert(PillboxUFDB.size == "changed", "only once")
    -- what the separate addon held when it was handed over beats the first-run backup
    local ns2 = Fresh()
    BoxerUIDB.backup = { original = { vars = { PillboxUFDB = { size = "old" } } } }
    BoxerUIDB.carry = { PillboxUFDB = { size = "newer" } }
    PillboxUFDB = {}
    ns2.B.embedded.pillbox = true
    ns2.B.Migrate()
    assert(PillboxUFDB.size == "newer")
end)
print(passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0 and 0 or 1)
