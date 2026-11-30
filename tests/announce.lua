-- Telling the group about quests (no game needed): lua tests/announce.lua
unpack = unpack or table.unpack
local frames, sent, later = {}, {}, {}
local function Frame()
    local f = { scripts = {} }
    f.SetScript = function(self, w, fn) self.scripts[w] = fn end
    setmetatable(f, { __index = function(_, k) if type(k) == "string" and k:match("^%u") then return function() end end end })
    frames[#frames + 1] = f
    return f
end
CreateFrame = function() return Frame() end
C_Timer = { After = function(_, fn) later[#later + 1] = fn end }
local now = 100
GetTime = function() now = now + 5; return now end
PlaySound = function() end
IsInGroup = function(kind) if kind then return false end return true end
IsInRaid = function() return false end
LE_PARTY_CATEGORY_INSTANCE = 2
SendChatMessage = function(msg, channel) sent[#sent + 1] = channel .. " " .. msg end
LOOT_ITEM_SELF = "You receive loot: %s."
GetItemInfo = function() return "Old Letter" end

local log, objectives, complete, flagged = {}, {}, {}, {}
C_QuestLog = {
    GetNumQuestLogEntries = function() return #log end,
    GetInfo = function(i) return log[i] end,
    GetQuestObjectives = function(id) return objectives[id] or {} end,
    IsComplete = function(id) return complete[id] == true end,
    IsQuestFlaggedCompleted = function(id) return flagged[id] == true end,
    GetLogIndexForQuestID = function(id) for i, q in ipairs(log) do if q.questID == id then return i end end return 0 end,
    GetTitleForQuestID = function(id) for _, q in ipairs(log) do if q.questID == id then return q.title end end end,
}
local fields = { [50] = { startedBy = { nil, nil, { 900 } }, name = "The Letter" } }
local db = {}
local addon = { GetDB = function() return db end, Print = function() end }
local ns = { L = function(s) return s end, addon = addon, dataset = { quests = { [50] = true, [7] = true } },
    data = { Field = function(_, id, f) return fields[id] and fields[id][f] end } }
assert(loadfile("ForeverLazy/QuestSounds.lua"))("ForeverLazy", ns)

local function Event(...)
    for _, f in ipairs(frames) do if f.scripts.OnEvent then pcall(f.scripts.OnEvent, f, ...) end end
end
local function Run() while #later > 0 do local fn = table.remove(later, 1); fn() end end
local function Changed() Event("QUEST_LOG_UPDATE"); Run() end
local function Fresh()
    Run()                      -- finish what the last test left waiting
    sent = {}
    db.announceProgress, db.announceAccepted, db.announceAbandoned, db.announceItems, db.questAnnounce = nil, nil, nil, nil, nil
    log = { { questID = 7, title = "Kobolds" } }
    objectives = { [7] = { { text = "Kobolds slain: 9/10", finished = false }, { text = "Candles: 1/2", finished = false } } }
    complete, flagged = {}, {}
    Changed(); sent = {}
end

local passed, failed = 0, 0
local function test(name, fn)
    Fresh()
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end
local function eq(a, b) if a ~= b then error("got " .. tostring(a) .. ", wanted " .. tostring(b), 2) end end

test("the new messages are all off until ticked", function()
    objectives[7][1] = { text = "Kobolds slain: 10/10", finished = true }; Changed()
    Event("QUEST_ACCEPTED", 7); Run()
    log = {}; Event("QUEST_REMOVED", 7); Run()
    Event("CHAT_MSG_LOOT", "You receive loot: |cffffffff|Hitem:900|h[Old Letter]|h|r.")
    eq(#sent, 0)
end)
test("a finished objective is told once", function()
    db.announceProgress = true
    objectives[7][1] = { text = "Kobolds slain: 10/10", finished = true }; Changed(); Changed()
    eq(#sent, 1); eq(sent[1], "PARTY [Forever Lazy] Kobolds: Kobolds slain: 10/10")
end)
test("the objective that completes a quest is not told twice", function()
    db.announceProgress = true
    objectives[7] = { { text = "Kobolds slain: 10/10", finished = true }, { text = "Candles: 2/2", finished = true } }
    complete[7] = true; Changed()
    eq(#sent, 1); assert(sent[1]:find("Completed quest Kobolds", 1, true), sent[1])
end)
test("a quest accepted is told, and one from a drop is told once", function()
    db.announceAccepted = true
    Event("QUEST_ACCEPTED", 7)
    eq(sent[1], "PARTY [Forever Lazy] Accepted quest Kobolds")
    sent = {}; log[2] = { questID = 50, title = "The Letter" }
    Event("QUEST_ACCEPTED", 2, 50)
    eq(#sent, 1); assert(sent[1]:find("New quest from a drop: The Letter", 1, true), sent[1])
end)
test("abandoning is told; handing in is not, whichever event comes first", function()
    db.announceAbandoned = true
    log = {}; Event("QUEST_REMOVED", 7); Run()
    eq(sent[1], "PARTY [Forever Lazy] Abandoned quest Kobolds")
    sent = {}; log = { { questID = 8, title = "Handed" } }; Changed(); log = {}
    Event("QUEST_REMOVED", 8); Event("QUEST_TURNED_IN", 8); Run()
    eq(#sent, 0)
    sent = {}; flagged[9] = true; Event("QUEST_REMOVED", 9); Run()
    eq(#sent, 0)
end)
test("looting an item that starts a quest is told once; other people's loot and other items are not", function()
    db.announceItems = true
    Event("CHAT_MSG_LOOT", "Bob receives loot: |cffffffff|Hitem:900|h[Old Letter]|h|r.")
    Event("CHAT_MSG_LOOT", "You receive loot: |cffffffff|Hitem:1|h[Cloth]|h|r.")
    eq(#sent, 0)
    Event("CHAT_MSG_LOOT", "You receive loot: |cffffffff|Hitem:900|h[Old Letter]|h|r.")
    Event("CHAT_MSG_LOOT", "You receive loot: |cffffffff|Hitem:900|h[Old Letter]|h|r.")
    eq(#sent, 1); assert(sent[1]:find("which starts a quest: The Letter", 1, true), sent[1])
end)
test("in a dungeon-finder group the message goes to instance chat", function()
    db.announceAccepted = true
    local was = IsInGroup
    IsInGroup = function() return true end
    Event("QUEST_ACCEPTED", 7)
    IsInGroup = was
    assert(sent[1]:find("^INSTANCE_CHAT "), sent[1])
end)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
