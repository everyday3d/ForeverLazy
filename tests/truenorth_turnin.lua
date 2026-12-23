-- TrueNorth's "Hand in finished quests for me": off to start with, finished quests only, never picks a reward,
-- Shift does it by hand, and it stays quiet when Forever Lazy is installed.   lua tests/truenorth_turnin.lua
local fails, passes = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passes = passes + 1; print("ok    " .. name) else fails = fails + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end

local handler, db, did, shift, fl
local function Setup()
    did = { reward = {}, complete = 0, gossip = {}, greeting = {} }
    shift, fl = false, false
    db = { autoTurnIn = true }
    CreateFrame = function()
        return { RegisterEvent = function() end, SetScript = function(_, _, fn) handler = fn end }
    end
    C_Timer = { After = function(_, fn) fn() end }
    IsShiftKeyDown = function() return shift end
    IsAddOnLoaded = function(n) return n == "ForeverLazy" and fl end
    C_AddOns = nil
    GetNumQuestChoices = function() return 0 end
    GetQuestReward = function(c) did.reward[#did.reward + 1] = c or 0 end
    IsQuestCompletable = function() return true end
    CompleteQuest = function() did.complete = did.complete + 1 end
    C_GossipInfo = {
        GetActiveQuests = function() return { { questID = 7, isComplete = false }, { questID = 9, isComplete = true } } end,
        SelectActiveQuest = function(id) did.gossip[#did.gossip + 1] = id end,
    }
    GetNumActiveQuests = function() return 2 end
    GetActiveTitle = function(i) return "q" .. i, i == 2 end
    SelectActiveQuest = function(i) did.greeting[#did.greeting + 1] = i end
    local ns = { addon = { GetDB = function() return db end } }
    assert(loadfile("TrueNorth/TurnIn.lua"))("TrueNorth", ns)
end

test("hands in a finished quest with no choice of reward", function()
    Setup(); handler(nil, "QUEST_COMPLETE")
    assert(#did.reward == 1)
end)
test("takes the only reward when there is exactly one", function()
    Setup(); GetNumQuestChoices = function() return 1 end; handler(nil, "QUEST_COMPLETE")
    assert(did.reward[1] == 1)
end)
test("never picks a reward when there is a choice", function()
    Setup(); GetNumQuestChoices = function() return 3 end; handler(nil, "QUEST_COMPLETE")
    assert(#did.reward == 0)
end)
test("completes a quest whose items are in the bags", function()
    Setup(); handler(nil, "QUEST_PROGRESS"); assert(did.complete == 1)
    Setup(); IsQuestCompletable = function() return false end; handler(nil, "QUEST_PROGRESS"); assert(did.complete == 0)
end)
test("picks only the finished quest in a gossip window and in a greeting window", function()
    Setup(); handler(nil, "GOSSIP_SHOW"); assert(#did.gossip == 1 and did.gossip[1] == 9)
    Setup(); handler(nil, "QUEST_GREETING"); assert(#did.greeting == 1 and did.greeting[1] == 2)
end)
test("does nothing when the option is off", function()
    Setup(); db.autoTurnIn = false
    for _, e in ipairs({ "QUEST_COMPLETE", "QUEST_PROGRESS", "GOSSIP_SHOW", "QUEST_GREETING" }) do handler(nil, e) end
    assert(#did.reward == 0 and did.complete == 0 and #did.gossip == 0 and #did.greeting == 0)
end)
test("holding Shift does it by hand", function()
    Setup(); shift = true
    for _, e in ipairs({ "QUEST_COMPLETE", "QUEST_PROGRESS", "GOSSIP_SHOW", "QUEST_GREETING" }) do handler(nil, e) end
    assert(#did.reward == 0 and did.complete == 0 and #did.gossip == 0 and #did.greeting == 0)
end)
test("stays quiet when Forever Lazy is handing quests in itself", function()
    Setup(); _G.ForeverLazy_HandsInQuests = function() return true end
    for _, e in ipairs({ "QUEST_COMPLETE", "QUEST_PROGRESS", "GOSSIP_SHOW", "QUEST_GREETING" }) do handler(nil, e) end
    _G.ForeverLazy_HandsInQuests = nil
    assert(#did.reward == 0 and did.complete == 0 and #did.gossip == 0 and #did.greeting == 0)
end)
test("works beside Forever Lazy when its own option is off", function()
    Setup(); _G.ForeverLazy_HandsInQuests = function() return false end
    handler(nil, "QUEST_COMPLETE"); _G.ForeverLazy_HandsInQuests = nil
    assert(#did.reward == 1)
end)
test("stays quiet beside an older Forever Lazy", function()
    Setup(); fl = true
    for _, e in ipairs({ "QUEST_COMPLETE", "QUEST_PROGRESS", "GOSSIP_SHOW", "QUEST_GREETING" }) do handler(nil, e) end
    assert(#did.reward == 0 and did.complete == 0 and #did.gossip == 0 and #did.greeting == 0)
end)
test("never accepts a quest", function()
    Setup(); AcceptQuest = function() error("accepted") end
    handler(nil, "QUEST_DETAIL"); handler(nil, "GOSSIP_SHOW")
end)

print(string.format("%d passed, %d failed", passes, fails))
os.exit(fails == 0 and 0 or 1)
