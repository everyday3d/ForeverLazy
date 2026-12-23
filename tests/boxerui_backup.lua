-- BoxerUI backup (no game needed): lua tests/boxerui_backup.lua
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = xpcall(fn, debug.traceback)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end
local function Frame(name)
    return setmetatable({ name = name, events = {} }, { __index = function(t, k) return function(self, ...)
        if k == "SetScript" then local ev, fn = ...; self["on" .. ev] = fn end
        if k == "CreateFontString" or k == "CreateTexture" then return Frame() end
        return self end end })
end
CreateFrame = function(kind, name) return Frame(name) end
UIParent, SlashCmdList, UISpecialFrames = Frame("UIParent"), {}, {}
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
C_AddOns = { IsAddOnLoaded = function() return false end }
date = os.date
PillboxUFDB = { locked = true, skin = "glass", nested = { a = 1, list = { 1, 2, 3 } }, fn = function() end }
GabbyDB = { chatPos = { x = 5, y = 6 } }
local ns = {}
assert(loadfile("BoxerUI/Core.lua"))("BoxerUI", ns)
assert(loadfile("BoxerUI/Backup.lua"))("BoxerUI", ns)
local B = ns.B

test("the first run keeps a copy of every addon's settings that is there", function()
    B.BackupFirstRun()
    assert(B.HasBackup("original"))
    local _, n = B.BackupInfo("original")
    assert(n == 2, tostring(n))
    local v = BoxerUIDB.backup.original.vars
    assert(v.PillboxUFDB.nested.list[3] == 3 and v.PillboxUFDB.fn == nil, "functions are left out")
    assert(v.PillboxUFDB ~= PillboxUFDB and v.PillboxUFDB.nested ~= PillboxUFDB.nested, "it is a copy, not the same table")
end)

test("the first copy is never overwritten by a later run", function()
    PillboxUFDB.skin = "other"
    assert(B.TakeBackup("original") == false)
    assert(BoxerUIDB.backup.original.vars.PillboxUFDB.skin == "glass")
end)

test("restore puts the old settings back in place, so the addon's own table has them", function()
    local held = PillboxUFDB
    PillboxUFDB.skin = "changed"; PillboxUFDB.nested.a = 99; PillboxUFDB.extra = true
    assert(B.RestoreBackup("original"))
    assert(PillboxUFDB == held, "same table")
    assert(PillboxUFDB.skin == "glass" and PillboxUFDB.nested.a == 1 and PillboxUFDB.extra == nil)
end)

test("an addon whose settings are gone gets them back too", function()
    GabbyDB = nil
    assert(B.RestoreBackup("original"))
    assert(GabbyDB and GabbyDB.chatPos.x == 5)
end)

test("a newer copy is kept apart, and /boxer restore latest uses it", function()
    PillboxUFDB.skin = "newer"
    assert(B.TakeBackup("latest"))
    PillboxUFDB.skin = "x"
    B.Command("restore latest")
    assert(PillboxUFDB.skin == "newer")
    B.Command("restore")
    assert(PillboxUFDB.skin == "glass")
end)

test("restoring with no copy says so and changes nothing", function()
    BoxerUIDB.backup = nil
    assert(B.RestoreBackup("original") == false)
end)

print(passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0 and 0 or 1)
