-- The quest tracker: what it lists, who to hand in to, and the other trackers stepping aside. Run: lua tests\boxerui_tracker.lua
local failed, passed = 0, 0
local function check(name, ok) if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end end
local function Frame()
    local f = { shown = true, parent = nil, scripts = {}, over = false, attr = {} }
    f.SetAttribute = function(s, k, v) s.attr[k] = v end
    f.GetAttribute = function(s, k) return s.attr[k] end
    f.GetParent = function(s) return s.parent end
    f.SetParent = function(s, p) s.parent = p end
    f.Show = function(s) s.shown = true end
    f.Hide = function(s) s.shown = false end
    f.SetShown = function(s, v) s.shown = v and true or false end
    f.SetText = function(s, v) s.text = v end
    f.SetScript = function(s, k, fn) s.scripts[k] = fn end
    f.IsMouseOver = function(s) return s.over end
    f.CreateTexture = function() return Frame() end
    f.CreateFontString = function() return Frame() end
    f.GetStringHeight = function() return 13 end
    return setmetatable(f, { __index = function() return function() end end })
end
local made = {}
function CreateFrame(_, name) local f = Frame(); if name then made[name] = f end made[#made + 1] = f; return f end
UIParent = Frame()
C_QuestLog = {
    GetNumQuestLogEntries = function() return 3 end,
    GetInfo = function(i)
        return ({ { isHeader = true, title = "Darkshore" }, { questID = 10, title = "Crabs", level = 12 }, { questID = 11, title = "Done One", level = 0 } })[i]
    end,
    IsComplete = function(id) return id == 11 end,
    GetQuestObjectives = function() return { { text = "Crab Chunk: 2/6", finished = false } } end,
}
local db = {}
local ns = { B = { DB = function() return db end } }
assert(loadfile("BoxerUI/QuestTracker.lua"))("BoxerUI", ns)
local B = ns.B
check("off until asked for", B.TrackerOn() == false)
local list = B.TrackerList()
check("headers are not quests", #list == 2)
check("finished ones come first", list[1].id == 11 and list[2].id == 10)
check("without Questie it still says it is ready", list[1].lines[1].text == "Ready to hand in")
check("game objectives are shown", list[2].lines[1].text == "Crab Chunk: 2/6" and list[2].zone == "Darkshore")
QuestieLoader = { ImportModule = function() return {
    QueryQuestSingle = function(id, field) if field == "finishedBy" then return { { 5 } } end if field == "questLevel" then return 14 end end,
    QueryNPCSingle = function() return "Gwennyth" end } end }
list = B.TrackerList()
check("Questie says who takes it", list[1].lines[1].text == "Hand in to Gwennyth")
check("and fills in a missing level", list[1].level == 14)
Questie_BaseFrame = Frame(); Questie_BaseFrame.parent = UIParent
B.SetTracker(true)
check("Questie's tracker steps aside", Questie_BaseFrame.parent ~= UIParent)
IsShiftKeyDown = function() return true end
B.TrackerClick({ id = 10 })
check("Shift-click drops a quest", #B.TrackerList() == 1)
B.SetTracker(false)
check("and comes back when ours is off", Questie_BaseFrame.parent == UIParent)
B.SetTracker(true)
check("ticking again brings dropped quests back", #B.TrackerList() == 2)
local window, tab = made.BoxerUITracker, made.BoxerUITrackerTab
local function Wait(seconds)
    for _, f in ipairs(made) do if f.scripts.OnUpdate then for _ = 1, seconds * 10 do f.scripts.OnUpdate(f, 0.1) end end end
end
check("just ticked, it is out to be seen", window.shown and tab.shown)
Wait(5)
check("then it tucks into the edge", not window.shown and tab.shown)
B.SetTracker(true)
window.over = true; Wait(5)
check("it stays out while the mouse is there", window.shown)
window.over = false; Wait(2)
check("and tucks again when the mouse leaves", not window.shown and tab.shown)
db.tracker.pinned = true
B.SetTracker(true); Wait(5)
check("pinned out, it stays", window.shown)
db.tracker.pinned = nil
B.SetTracker(false)
check("off: neither is shown", not window.shown and not tab.shown)
-- quest items: a usable one carried for a quest gets a button
C_Item = { GetItemCount = function() return 1 end, GetItemSpell = function() return "Use" end, GetItemIconByID = function() return 134400 end }
QuestieLoader = nil
GetQuestLogSpecialItemInfo = function(index) if index == 2 then return "|Hitem:777:0|h[Net]|h", 134400, 0, false end end
db.tracker.hidden = {}
B.SetTracker(true)
local use = made.BoxerUITrackerItem1
check("a quest's item gets a button", use and use.shown and use.attr.type == "item" and use.attr.item == "item:777")
GetQuestLogSpecialItemInfo = nil
C_Container = { GetContainerNumSlots = function(bag) return bag == 0 and 1 or 0 end, GetContainerItemQuestInfo = function() return { questID = 10 } end,
    GetContainerItemID = function() return 888 end }
check("without that call, a usable quest item in the bags is found", B.TrackerItem({ id = 10, index = 2 }) == 888)
check("but not for another quest", B.TrackerItem({ id = 12, index = 3 }) == nil)
InCombatLockdown = function() return true end
use.attr.item = "keep"
B.TrackerDraw()
check("in a fight the protected buttons are left alone", use.attr.item == "keep" and use.shown)
InCombatLockdown = nil
B.SetTracker(true); Wait(3.9)
check("it slides away rather than vanishing", window.shown and B.TrackerSlide() > 0 and B.TrackerSlide() < 1)
Wait(1)
check("and ends up hidden past the edge", not window.shown and B.TrackerSlide() == 0)
C_QuestLog.GetNumQuestLogEntries = function() return 31 end
C_QuestLog.GetInfo = function(i) if i == 1 then return { isHeader = true, title = "Darkshore" } end return { questID = 100 + i, title = "Q" .. i, level = 10 } end
B.TrackerDraw()
local _, all, seen = B.TrackerScrolled()
check("a long list is all there, in a panel that only shows part of it", all > seen and seen <= 420)
window.scripts.OnMouseWheel(window, -1)
check("the wheel scrolls it", B.TrackerScrolled() == 40)
window.scripts.OnMouseWheel(window, 5)
check("and stops at the top", B.TrackerScrolled() == 0)
-- zones: the one you are in first, whatever the log says; finished quests are ticked
C_QuestLog.GetNumQuestLogEntries = function() return 5 end
C_QuestLog.GetInfo = function(i)
    return ({ { isHeader = true, title = "Ashenvale" }, { questID = 201, title = "Far", level = 20 }, { isHeader = true, title = "Darkshore" },
        { questID = 202, title = "Near", level = 12 }, { questID = 11, title = "Near Done", level = 12 } })[i]
end
db.tracker.hidden = {}
GetRealZoneText = function() return "Darkshore" end
list = B.TrackerList()
check("the zone you are in comes first, finished before the rest", list[1].id == 11 and list[2].id == 202 and list[3].id == 201)
GetRealZoneText = function() return "Ashenvale" end
check("and the order follows you", B.TrackerList()[1].id == 201)
B.TrackerDraw()
local ticked, plain
for _, f in ipairs(made) do
    local q = rawget(f, "quest")
    if type(q) == "table" and f.shown and rawget(f, "check") then if q.id == 11 then ticked = f.check.shown elseif q.id == 201 then plain = f.check.shown end end
end
check("a green tick on the finished one only", ticked == true and plain == false)
-- a zone folds away on a click of its name, and opens again
local function Cards() local n = 0 for _, f in ipairs(made) do if rawget(f, "check") and f.shown then n = n + 1 end end return n end
local name
for _, f in ipairs(made) do if rawget(f, "zone") == "Darkshore" and f.shown then name = f end end
check("zones have a name to click", name ~= nil and Cards() == 3)
name.scripts.OnClick(name)
check("its quests fold away, and it says how many", Cards() == 1 and db.tracker.closed.Darkshore == true and name.label.text == "+ Darkshore  (2)")
name.scripts.OnClick(name)
check("and come back", Cards() == 3 and db.tracker.closed.Darkshore == nil and name.label.text == "- Darkshore")
local counted
for _, f in ipairs(made) do if rawget(f, "count") and rawget(f, "fold") then counted = f.count.text end end
check("the header counts the log against the 40 it holds", counted == "3 / 40")
print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end