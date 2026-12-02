-- Quest sounds, all from the WoW client (no sound file ships with the addon):
--   the quest is ready to hand in: the voice, Alliance Peasant "Job's done!", Horde Peon "Work complete!"
--   all the items or kills a quest step needs are done: a different sound, an effect
--   /lazy sound on|off|try|next|next done     (also in the options, under Quest sounds)
-- It also tells my group about quests: a completed quest (on unless I untick it) and, each off until ticked, a finished
-- objective, a quest accepted, a quest abandoned, and looting an item that starts a quest
local ADDON, ns = ...
local L = ns.L
local addon = ns.addon
local Print = addon.Print

local function DB() return addon.GetDB() end

-- the sounds to choose from: name, sound kit id.
--   a step done (all the items or kills a quest step needs): a sound effect
--   a quest ready to hand in: the voice, "Job's done!"
local STEP = {
    { "Quest list chime", 878 },
    { "Ready check", 8960 },
    { "Ding", 888 },
    { "Raid warning", 8959 },
}
local DONE = {
    { "Peasant: Job's done!", 6200 },
    { "Peon: Work complete!", 6199 },
}

local function Pick(list, key)
    local db = DB()
    local i = db and db[key]
    if list[i or 0] then return list[i] end
    return nil
end
local function StepVoice() return Pick(STEP, "questSoundStep") or STEP[1] end
local function DoneSound()
    local v = Pick(DONE, "questSoundDone")
    if v then return v end
    -- the default: the voice of my faction
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    return faction == "Horde" and DONE[2] or DONE[1]
end

--------------------------------------------------------------------------------
-- Telling my group
--------------------------------------------------------------------------------
local function Channel()
    if IsInRaid and IsInRaid() then return "RAID" end
    if IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if IsInGroup and IsInGroup() then return "PARTY" end
    return nil
end
local function Tell(message)
    local channel = Channel()
    if channel and SendChatMessage then pcall(SendChatMessage, "[Forever Lazy] " .. message, channel) end
end

local titles = {}                       -- quest id -> name, remembered because a dropped quest no longer has one in my log
local function TitleOf(id)
    local name = C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(id)
    return name or titles[id] or ("quest " .. id)
end

local lastStep, lastDone = 0, 0
local function PlayStep(force)
    if not force and GetTime() - lastStep < 1.5 then return end
    lastStep = GetTime()
    pcall(PlaySound, StepVoice()[2], "Master")
end
local function PlayDone(force)
    if not force and GetTime() - lastDone < 1.5 then return end
    lastDone = GetTime()
    pcall(PlaySound, DoneSound()[2], "Master")
end

function addon.QuestSoundTryStep() PlayStep(true); Print(L("step done sound: ") .. StepVoice()[1]) end
function addon.QuestSoundTryDone() PlayDone(true); Print(L("ready to hand in sound: ") .. DoneSound()[1]) end

local function Next(list, key, current)
    local db = DB()
    local idx = 1
    for i, v in ipairs(list) do if v == current then idx = i end end
    db[key] = idx % #list + 1
end
function addon.QuestSoundNextStep() Next(STEP, "questSoundStep", StepVoice()); addon.QuestSoundTryStep() end
function addon.QuestSoundNextDone() Next(DONE, "questSoundDone", DoneSound()); addon.QuestSoundTryDone() end
--------------------------------------------------------------------------------
-- Watch the quest log: an objective finished, or a quest ready to hand in
--------------------------------------------------------------------------------
local before = nil          -- questId -> { done = objectives finished, complete = bool }
local function Snapshot()
    local now = {}
    if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo and C_QuestLog.GetQuestObjectives) then return now end
    for i = 1, (C_QuestLog.GetNumQuestLogEntries() or 0) do
        local ok, info = pcall(C_QuestLog.GetInfo, i)
        if ok and type(info) == "table" and not info.isHeader and info.questID then
            local done = 0
            local texts = {}
            local okO, objs = pcall(C_QuestLog.GetQuestObjectives, info.questID)
            if okO and type(objs) == "table" then
                for _, o in ipairs(objs) do
                    if o.finished then done = done + 1 end
                    texts[#texts + 1] = o.text or ""
                end
            end
            local okC, complete = pcall(C_QuestLog.IsComplete, info.questID)
            titles[info.questID] = info.title or titles[info.questID]
            local finishedAt = {}
            if okO and type(objs) == "table" then
                for i, o in ipairs(objs) do finishedAt[i] = o.finished and true or false end
            end
            now[info.questID] = { done = done, complete = okC and complete and true or false, title = info.title, texts = texts, finishedAt = finishedAt }
        end
    end
    return now
end

local function Check()
    local db = DB()
    if not db or (db.questSound == false and db.questAnnounce == false and not db.announceProgress and not db.announceAbandoned) then before = nil; return end
    local now = Snapshot()
    if before then
        local stepDone, questDone = false, false
        local finished = {}
        for qid, s in pairs(now) do
            local b = before[qid]
            -- only quests I already had: a quest just accepted, or one found at login, does not ring
            if b then
                if s.done > b.done then stepDone = true end
                -- each objective that has just been finished (the one completing the quest is told by the quest's own message)
                if db.announceProgress and not (s.complete and not b.complete and db.questAnnounce ~= false) then
                    for i, isDone in ipairs(s.finishedAt or {}) do
                        if isDone and b.finishedAt and b.finishedAt[i] == false and (s.texts[i] or "") ~= "" then
                            Tell(tostring(s.title or TitleOf(qid)) .. ": " .. s.texts[i])
                        end
                    end
                end
                if s.complete and not b.complete then
                    questDone = true
                    -- the objective that completed it: the one whose text changed, else the last one
                    local what
                    for i, t in ipairs(s.texts or {}) do
                        if t ~= "" and (b.texts or {})[i] ~= t then what = t end
                    end
                    if not what then
                        for i = #(s.texts or {}), 1, -1 do if s.texts[i] ~= "" then what = s.texts[i]; break end end
                    end
                    -- a plain "go talk to X" quest (nothing to kill or collect) is not worth announcing,
                    -- unless it is the end of its chain
                    local announce = what ~= nil
                    if not announce then
                        local nextQ = ns.data and ns.data.Field and ns.data.Field("quests", qid, "nextQuestInChain")
                        announce = not (tonumber(nextQ) and tonumber(nextQ) > 0)
                    end
                    if announce then finished[#finished + 1] = { title = s.title or ("quest " .. qid), what = what } end
                end
            end
        end
        -- tell the party: a whole quest is complete (not a single step)
        if #finished > 0 and db.questAnnounce ~= false then
            for _, f in ipairs(finished) do
                local msg = "Completed quest " .. tostring(f.title)
                if f.what then msg = msg .. " - " .. f.what end
                Tell(msg)
            end
        end
        if db.questSound == false then stepDone, questDone = false, false end
        if stepDone then PlayStep(false) end
        if questDone then
            -- the effect first, then "Job's done!" a moment later
            if stepDone and C_Timer then C_Timer.After(1.2, function() PlayDone(false) end) else PlayDone(false) end
        end
    end
    before = now
end

local pending
local ev = CreateFrame("Frame")
for _, e in ipairs({ "QUEST_LOG_UPDATE", "UNIT_QUEST_LOG_CHANGED" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function()
    if pending or not C_Timer then return end
    pending = true
    C_Timer.After(0.4, function() pending = false; pcall(Check) end)
end)

-- quests accepted, abandoned, and items that start one
do
    -- does this quest start from an item that dropped? Then that item
    local function DropItem(qid)
        local by = ns.data and ns.data.Field and ns.data.Field("quests", qid, "startedBy")
        local items = type(by) == "table" and by[3]
        if type(items) ~= "table" then return nil end
        for _, id in pairs(items) do if type(id) == "number" then return id end end
        return nil
    end

    local handedIn = {}
    local function Accepted(qid)
        local db = DB()
        if not db or not qid then return end
        titles[qid] = TitleOf(qid)
        local item = DropItem(qid)
        if item and db.questAnnounce ~= false then
            local name = GetItemInfo and GetItemInfo(item)
            Tell("New quest from a drop: " .. tostring(titles[qid]) .. (name and (" (" .. name .. ")") or ""))
        elseif db.announceAccepted then
            Tell("Accepted quest " .. tostring(titles[qid]))
        end
    end

    -- a quest leaves my log when it is handed in too: wait a moment to see which it was
    local function Removed(qid)
        local db = DB()
        if not (db and db.announceAbandoned and qid) then return end
        local title = TitleOf(qid)
        local function Look()
            if handedIn[qid] then return end
            if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(qid) then return end
            if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
                local index = C_QuestLog.GetLogIndexForQuestID(qid)
                if index and index > 0 then return end
            end
            Tell("Abandoned quest " .. tostring(title))
        end
        if C_Timer and C_Timer.After then C_Timer.After(1, function() pcall(Look) end) else pcall(Look) end
    end

    -- item id -> the quest it starts, made from the quest data the first time something is looted with the option on
    local startsFrom
    local function QuestFromItem(itemId)
        if not startsFrom then
            startsFrom = {}
            for qid in pairs(ns.dataset and ns.dataset.quests or {}) do
                local item = DropItem(qid)
                if item then startsFrom[item] = qid end
            end
        end
        return startsFrom[itemId]
    end

    -- is this loot line about me? The game's own words for "You receive loot: %s." tell, in any language
    local function Mine(text)
        for _, global in ipairs({ LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE, LOOT_ITEM_PUSHED_SELF, LOOT_ITEM_PUSHED_SELF_MULTIPLE }) do
            local start = global and global:match("^(.-)%%")
            if start and start ~= "" and text:sub(1, #start) == start then return true end
        end
        return false
    end
    local told = {}
    local function Looted(text)
        local db = DB()
        if not (db and db.announceItems) then return end
        if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) or not Mine(text) then return end
        local itemId = tonumber(text:match("item:(%d+)"))
        local qid = itemId and not told[itemId] and QuestFromItem(itemId)
        if not qid then return end
        told[itemId] = true
        local link = text:match("(|c.-|h|r)") or (GetItemInfo and GetItemInfo(itemId)) or ("item " .. itemId)
        Tell("Looted " .. link .. ", which starts a quest: " .. tostring((ns.data.Field("quests", qid, "name")) or TitleOf(qid)))
    end

    local f = CreateFrame("Frame")
    for _, e in ipairs({ "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED", "CHAT_MSG_LOOT" }) do pcall(f.RegisterEvent, f, e) end
    f:SetScript("OnEvent", function(_, event, a, b)
        if event == "QUEST_ACCEPTED" then
            -- older clients give the place in the log and then the quest id; newer ones only the quest id
            local qid = tonumber(b)
            if not qid and a then
                local inLog = C_QuestLog and C_QuestLog.GetLogIndexForQuestID and (C_QuestLog.GetLogIndexForQuestID(a) or 0) > 0
                if inLog or not (C_QuestLog and C_QuestLog.GetQuestIDForLogIndex) then qid = a
                else qid = C_QuestLog.GetQuestIDForLogIndex(a) or a end
            end
            if qid then handedIn[qid] = nil end
            pcall(Accepted, qid)
        elseif event == "QUEST_TURNED_IN" then
            if a then handedIn[a] = true end
        elseif event == "QUEST_REMOVED" then
            pcall(Removed, a)
        else
            pcall(Looted, a)
        end
    end)
end
--------------------------------------------------------------------------------
-- /lazy sound
--------------------------------------------------------------------------------
local prev = addon.HandleExtraCommand
function addon:HandleExtraCommand(cmd, rest)
    if (cmd or ""):lower() == "announce" then
        local a = (rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
        local db = DB()
        if a == "off" then db.questAnnounce = false elseif a == "on" then db.questAnnounce = nil end
        Print(L("telling my party when I complete a quest: ") .. (db.questAnnounce == false and "OFF" or "on") .. L("  (/lazy announce on|off)"))
        return true
    end
    if (cmd or ""):lower() == "sound" then
        local a = (rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
        local db = DB()
        if a == "off" then db.questSound = false; before = nil
        elseif a == "on" then db.questSound = nil
        elseif a == "next" or a == "next step" then addon.QuestSoundNextStep(); return true
        elseif a == "next done" then addon.QuestSoundNextDone(); return true
        elseif a == "try" or a == "" then addon.QuestSoundTryStep(); C_Timer.After(1.4, addon.QuestSoundTryDone); return true end
        Print(L("quest sounds: ") .. (db.questSound == false and "OFF" or "on") .. L(" (step done: ") .. StepVoice()[1] .. L(", ready to hand in: ") .. DoneSound()[1] .. ")")
        return true
    end
    if prev then return prev(self, cmd, rest) end
end

-- Party announcements start with "[Forever Lazy]". As Questie does with its own, the chat of everyone who runs the addon shows a
-- picture in its place: the quest picture that fits the news. The text itself is sent plain, so people without the addon read it.
do
    local TAG = "[Forever Lazy]"
    local NEWS = {          -- how the message starts, and its picture
        { "Completed quest", "Interface\\GossipFrame\\ActiveQuestIcon" },
        { "Accepted quest", "Interface\\GossipFrame\\AvailableQuestIcon" },
        { "New quest from a drop", "Interface\\GossipFrame\\AvailableQuestIcon" },
        { "Looted", "Interface\\GossipFrame\\AvailableQuestIcon" },
        { "Abandoned quest", "Interface\\Buttons\\UI-GroupLoot-Pass-Up" },
    }
    local PROGRESS = "Interface\\GossipFrame\\IncompleteQuestIcon"          -- a finished objective: "Quest: Wolves slain: 8/8"
    local function Tint(_, _, msg, ...)
        if type(msg) == "string" and not (issecretvalue and issecretvalue(msg)) and msg:sub(1, #TAG) == TAG then
            local rest = msg:sub(#TAG + 1):gsub("^%s+", "")
            local icon = PROGRESS
            for _, n in ipairs(NEWS) do if rest:sub(1, #n[1]) == n[1] then icon = n[2]; break end end
            return false, "|T" .. icon .. ":0|t " .. rest, ...
        end
        return false
    end
    if ChatFrame_AddMessageEventFilter then
        for _, e in ipairs({ "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER" }) do
            pcall(ChatFrame_AddMessageEventFilter, e, Tint)
        end
    end
end
-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["QuestSounds.lua"] = true end end
