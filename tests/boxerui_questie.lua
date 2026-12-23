-- BoxerUI with Questie (no game needed): lua tests/boxerui_questie.lua
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = xpcall(fn, debug.traceback)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end
local function Frame(name)
    return setmetatable({ name = name }, { __index = function(t, k) return function(self, ...)
        if k == "SetScript" then local ev, fn = ...; self["on" .. ev] = fn end
        if k == "CreateFontString" or k == "CreateTexture" then return Frame() end
        return self end end })
end
CreateFrame = function(kind, name) return Frame(name) end
UIParent, SlashCmdList, UISpecialFrames = Frame("UIParent"), {}, {}
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
local loaded = { Questie = true }
C_AddOns = { IsAddOnLoaded = function(n) return loaded[n] and true or false end }
date = os.date
Questie = { db = { profile = { trackerLocked = true } } }
QuestieConfig = { profiles = { Default = { trackerLocked = true, TrackerLocation = { "TOPRIGHT", "UIParent", "TOPRIGHT", -10, -300 } } } }
C_QuestLog = { GetNumQuestLogEntries = function() return 30, 12 end }

local qcalls = {}
Questie_BaseFrame = setmetatable({}, { __index = function(t, k) return function(self, ...) qcalls[#qcalls + 1] = { k, ... } end end })
InCombatLockdown = function() return false end
local ns = {}
for _, f in ipairs({ "Core", "Panels", "Backup", "InfoBar" }) do assert(loadfile("BoxerUI/" .. f .. ".lua"))("BoxerUI", ns) end
local B = ns.B
local function Mod(key) for _, m in ipairs(B.MODULES) do if m.key == key then return m end end end

test("Questie is a module that is picked up when it is installed", function()
    local m = Mod("questie")
    assert(m and m.third and B.Loaded(m) and m.slash == "/questie")
    loaded.Questie = false
    assert(not B.Loaded(m))
    loaded.Questie = true
end)

test("layout mode unlocks Questie's tracker and locks it again, by its own setting", function()
    assert(Questie.db.profile.trackerLocked == true)
    B.SetLayout(true)
    assert(Questie.db.profile.trackerLocked == false)
    B.SetLayout(false)
    assert(Questie.db.profile.trackerLocked == true)
end)

test("without Questie, layout mode does not touch it", function()
    loaded.Questie = false
    Questie.db.profile.trackerLocked = true
    B.SetLayout(true)
    assert(Questie.db.profile.trackerLocked == true)
    B.SetLayout(false)
    loaded.Questie = true
end)

test("Questie's settings are part of the backup and come back", function()
    B.TakeBackup("original")
    assert(BoxerUIDB.backup.original.vars.QuestieConfig.profiles.Default.TrackerLocation[4] == -10)
    QuestieConfig.profiles.Default.TrackerLocation[4] = 999
    B.RestoreBackup("original")
    assert(QuestieConfig.profiles.Default.TrackerLocation[4] == -10)
end)

test("the info bar can show the quests in the log", function()
    local t = B.INFO.quests.text():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""); assert(t == "Quests 12/25", t)
end)

test("Questie's tracker is docked into the slim panel under the minimap", function()
    local m = Mod("questie")
    assert(not B.PanelDB("tracker").docked and not B.PanelDB("tracker").show, "no panel before something is docked")
    assert(B.Dock(m))
    assert(B.PanelDB("tracker").docked and B.PanelDB("tracker").show, "the panel appears")
    assert(B.PanelDB("right").h == 150, "the bottom right panel stays normal")
    local loc = Questie.db.profile.TrackerLocation
    local x, y, w, h = B.PanelRect("tracker")
    assert(w == 230 and h == 250, "slim: " .. w .. "x" .. h)
    assert(loc[1] == "TOPLEFT" and loc[2] == "UIParent" and loc[3] == "BOTTOMLEFT")
    assert(loc[4] == x + 10 and loc[5] == y + h - 10, tostring(loc[5]))
    assert(Questie.db.profile.TrackerWidth == w - 20)
    local moved
    for _, c in ipairs(qcalls) do if c[1] == "SetPoint" then moved = c end end
    assert(moved and moved[2] == "TOPLEFT", "the frame is moved out of combat")
end)

test("the tracker panel hangs under the minimap and follows the panels switch", function()
    Minimap = { GetBottom = function() return 800 end, GetRight = function() return 1900 end }
    local x, y, w, h = B.PanelRect("tracker")
    assert(x == 1670 and w == 230, "lined up with the minimap's right edge: " .. x)
    assert(y + h == 790, "ten under it: " .. (y + h))
    B.SetPanels(false); assert(not B.PanelDB("tracker").show)
    B.SetPanels(true); assert(B.PanelDB("tracker").show, "back on, because Questie is docked")
    Minimap = nil
end)

test("in combat the frame is left alone, only the settings are written", function()
    InCombatLockdown = function() return true end
    for i = #qcalls, 1, -1 do qcalls[i] = nil end
    assert(B.Dock(Mod("questie")))
    assert(#qcalls == 0)
    InCombatLockdown = function() return false end
end)

test("without Questie nothing is docked or changed", function()
    loaded.Questie = false
    local before = B.PanelDB("left").h
    assert(B.Dock(Mod("questie")) == false)
    loaded.Questie = true
end)
print(passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0 and 0 or 1)
