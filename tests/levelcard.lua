-- The level-up card (no game needed): lua tests/levelcard.lua
local made, handler = {}, nil
local function Thing()
    local t = { shown = true, scripts = {} }
    return setmetatable(t, { __index = function(_, k)
        if not k:find("^%u") then return nil end
        if k == "CreateFontString" or k == "CreateTexture" then return function() return Thing() end end
        if k == "SetScript" then return function(self, a, v) self.scripts[a] = v end end
        if k == "SetText" then return function(self, v) self.text = v end end
        if k == "Show" then return function(self) self.shown = true end end
        if k == "Hide" then return function(self) self.shown = false end end
        return function() end
    end })
end
local events
CreateFrame = function(_, name)
    local f = Thing()
    if not events then events = f end
    if name then made[name] = f end
    return f
end
UIParent = Thing()
local now, level, money, xp = 100, 5, 1000, 0
GetTime = function() return now end
UnitLevel = function() return level end
UnitXP = function() return xp end
UnitName = function() return "Tank" end
GetRealmName = function() return "Realm" end
GetMoney = function() return money end
local said
ChatFrame_OpenChat = function(s) said = s end
IsInGroup = function() return true end

local db, root = { pedo = { level = 300, lastLevel = 0 } }, {}
local addon = { GetDB = function() return db end, GetRoot = function() return root end, Print = function() end,
                PedometerFormat = function(y) return math.floor(y) .. " yd" end }
local ns = { addon = addon, L = function(s) return s end }
assert(loadfile("ForeverLazy/LevelCard.lua"))("ForeverLazy", ns)
local function fire(e, ...) events.scripts.OnEvent(events, e, ...) end

fire("PLAYER_LOGIN")
now = 700; fire("QUEST_TURNED_IN", 1)
fire("PLAYER_DEAD")
money = 13500; fire("PLAYER_MONEY")
money = 12000; fire("PLAYER_MONEY")          -- spending takes nothing off
now = 3820; level = 6                         -- the game may already say 6 as the ding arrives
db.pedo.lastLevel = 1234
fire("QUEST_TURNED_IN", 2)
fire("PLAYER_LEVEL_UP", 6)
assert(made.ForeverLazy_LevelCard and made.ForeverLazy_LevelCard.shown, "on unless unticked")

local card = root.levelCards["Tank-Realm"].last
assert(card.level == 6 and card.quests == 2 and card.deaths == 1 and card.earned == 12500 and card.whole)
assert(card.played == 3720 and card.yards == 1234)
assert(addon.LevelCardLine(card) == "Ding! Level 6: 1h 2m, 2 quests, 1234 yd walked, 1 death", addon.LevelCardLine(card))
local rows = addon.LevelCardRows(card)
assert(#rows == 5 and rows[4][2] == "1g 25s 0c")

addon:HandleExtraCommand("levelcard", "")
local f = made.ForeverLazy_LevelCard
assert(f and f.shown and f.title.text == "LEVEL 6!" and f.under.text == "How level 5 went")
f.share.scripts.OnClick(f.share)
assert(said:find("^/p Ding! Level 6"), said)
f.scripts.OnUpdate(f, 23); assert(not f.shown, "it goes away by itself")

-- ticked, it shows by itself; the new level starts from nothing
db.levelCard = true
now = 3900; level = 7; fire("PLAYER_LEVEL_UP", 7)
assert(f.shown and root.levelCards["Tank-Realm"].last.quests == 0 and root.levelCards["Tank-Realm"].last.played == 80)

-- gained a level while not counting: start again, and say it was only part of it
level, xp = 9, 50
fire("PLAYER_LOGIN")
assert(root.levelCards["Tank-Realm"].level == 9 and not root.levelCards["Tank-Realm"].whole)
addon:HandleExtraCommand("levelcard", "")
assert(f.title.text == "Level 9" and f.under.text == "So far (counted for part of it)", f.under.text)
-- dungeons: the last boss clears it, others only count; nothing outside a dungeon
level, xp = 9, 50
local where, kind = "The Deadmines", "party"
IsInInstance = function() return true, kind end
GetInstanceInfo = function() return where end
fire("ENCOUNTER_END", 1, "Rhahk'Zor", 1, 5, 1)
fire("ENCOUNTER_END", 2, "Edwin VanCleef", 1, 5, 0)          -- a wipe counts nothing
addon:HandleExtraCommand("levelcard", "now")
local function row(name) for i, line in ipairs(f.rows) do if line[1].text == name then return line[2].text end end end
assert(row("The Deadmines") == "1 boss", row("The Deadmines"))
fire("ENCOUNTER_END", 2, "Edwin VanCleef", 1, 5, 1)
where = "Ragefire Chasm"
fire("ENCOUNTER_END", 3, "Taragaman the Hungerer", 1, 5, 1)
fire("ENCOUNTER_END", 4, "Bazzalan", 1, 5, 1)                -- the same run: still one clear
where, kind = "Molten Core", "raid"
fire("ENCOUNTER_END", 5, "Lucifron", 1, 40, 1)
addon:HandleExtraCommand("levelcard", "now")
assert(row("The Deadmines") == "cleared" and row("Ragefire Chasm") == "cleared" and not row("Molten Core"))
assert(addon.LevelCardLine(f.card):find("2 dungeons cleared", 1, true), addon.LevelCardLine(f.card))
print("levelcard: all passed")
