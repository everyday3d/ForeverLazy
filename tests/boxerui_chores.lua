-- Repair, restock, duels, old ranks, buff reminder, sparkle. Run: lua tests\boxerui_chores.lua
local failed, passed = 0, 0
local function check(name, ok) if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end end
local function Fake()
    local o = { attrs = {}, shown = true }
    setmetatable(o, { __index = function() return function() return Fake() end end })
    o.Show = function(s) s.shown = true end
    o.Hide = function(s) s.shown = false end
    o.SetAttribute = function(s, k, v) s.attrs[k] = v end
    o.GetTexture = function() return "Interface\\Cursor\\UnableMine" end
    return o
end
UIParent, UISpecialFrames = Fake(), {}
local made = {}
function CreateFrame(_, name) local f = Fake(); if name then made[name] = f end; return f end
function UnitName() return "Bad" end
function GetRealmName() return "R" end
local now = 1000
function GetTime() return now end
local db, said = {}, {}
local ns = { B = { DB = function() return db end, Print = function(s) said[#said + 1] = s end } }
local B = ns.B
for _, f in ipairs({ "Chores", "SpellRanks", "BuffReminder", "NodeSparkle" }) do assert(loadfile("BoxerUI/" .. f .. ".lua"))("BoxerUI", ns) end

-- repair
local repaired, money = 0, 5000
function CanMerchantRepair() return true end
function GetRepairAllCost() return 1200, true end
function GetMoney() return money end
function RepairAllItems() repaired = repaired + 1 end
B.Repair(); check("off to start with", repaired == 0)
B.SetRepair(true); B.Repair(); check("repairs when on", repaired == 1)
function IsShiftKeyDown() return true end
B.Repair(); check("Shift skips it", repaired == 1)
function IsShiftKeyDown() return false end
money = 100; B.Repair(); check("not without the money", repaired == 1)

-- restock
local bought = {}
C_Item = { GetItemCount = function() return 30 end, GetItemNameByID = function() return "Arrow" end }
function GetMerchantNumItems() return 1 end
function GetMerchantItemID() return 2515 end
function GetMerchantItemInfo() return "Arrow", 1, 10, 200 end
function GetMerchantItemMaxStack() return 100 end
function BuyMerchantItem(i, n) bought[#bought + 1] = n end
B.RestockCommand("restock 250 |cffffffff|Hitem:2515::::|h[Arrow]|h|r")
money = 100000; B.Restock()
check("buys up to the number, a stack at a time", #bought == 3 and bought[1] + bought[2] + bought[3] == 220)
bought = {}; money = 5; B.Restock(); check("buys only what you can pay for", (bought[1] or 0) == 100 and #bought == 1)
B.RestockCommand("restock clear"); check("the list empties", next(B.RestockList()) == nil)

-- duels
local cancelled = 0
function CancelDuel() cancelled = cancelled + 1 end
B.DeclineDuel("Bob"); check("duels left alone when off", cancelled == 0)
B.SetNoDuels(true); B.DeclineDuel("Bob"); check("declined when on", cancelled == 1)

-- ranks
local placed, cursor = {}, nil
C_SpellBook = { GetNumSpellBookSkillLines = function() return 1 end,
    GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = 2 } end,
    GetSpellBookItemInfo = function(i) return { name = "Wrath", subName = "Rank " .. i, spellID = 100 + i } end,
    IsSpellKnown = function() return true end }
C_Spell = { GetSpellName = function() return "Wrath" end, GetSpellSubtext = function(id) return "Rank " .. (id - 100) end,
    PickupSpell = function(id) cursor = id end }
function GetActionInfo(slot) if slot == 1 or slot == 61 then return "spell", 101 elseif slot == 2 then return "spell", 102 end end
function ClearCursor() cursor = nil end
function GetCursorInfo() return cursor end
function PlaceAction(slot) placed[slot] = cursor end
local list = B.RankScan()
check("finds the low rank on both buttons", #list == 1 and list[1].newRank == 2 and #list[1].slots == 2)
check("puts the best rank there", B.RankUpdate(list) == 2 and placed[1] == 102 and placed[61] == 102)
db.rankKeep = { [101] = true }; check("a kept rank is left alone", #B.RankScan() == 0)

-- buffs
local auras = { { name = "Mark of the Wild", icon = 1, duration = 1800, expirationTime = now + 1700, spellId = 5, isFromPlayerOrPlayerPet = true },
                { name = "Stranger's Blessing", icon = 2, duration = 1800, expirationTime = now + 1700, spellId = 6, isFromPlayerOrPlayerPet = false } }
C_UnitAuras = { GetAuraDataByIndex = function(_, i) return auras[i] end }
check("nothing due while fresh", #B.BuffsDue() == 0)
now = now + 1660; local due = B.BuffsDue(); check("warns in the last minute, only for mine", #due == 1 and due[1].name == "Mark of the Wild" and due[1].left)
auras = {}; due = B.BuffsDue(); check("says when it has gone", #due == 1 and not due[1].left)
B.SetBuffs(true)
check("the button casts it on you", made.BoxerUIBuff1.attrs.spell == "Mark of the Wild" and made.BoxerUIBuff1.attrs.unit == "player")

-- sparkle: the settings are saved and put back
local cvars = { SoftTargetInteract = "1", SoftTargetIconGameObject = "0", SoftTargetInteractRange = "10", SoftTargetInteractArc = "0",
                SoftTargetInteractOnlyInRange = "1", SoftTargetNameplateInteract = "0", GamePadEnable = "0", outlineModeShowLootEffectWhenDisabled = "0" }
C_CVar = { GetCVar = function(n) return cvars[n] end, SetCVar = function(n, v) cvars[n] = v end }
function UnitIsGameObject() return true end
function SetUnitCursorTexture() end
C_NamePlate = { GetNamePlateForUnit = function() return nil end }
check("knows a vein by its cursor", B.NodeKind("softinteract") == "ore")
check("on to start with", B.SparkleOn())
B.SetSparkle(true); check("quest things glow too", cvars.outlineModeShowLootEffectWhenDisabled == "1")
B.SparkleRestore(); check("turning BoxerUI off puts them back and keeps the tick", cvars.outlineModeShowLootEffectWhenDisabled == "0" and B.SparkleOn())
B.SetSparkle(true); check("switches the soft target on", cvars.SoftTargetInteract == "3" and cvars.SoftTargetInteractRange == "15")
B.SetSparkle(false); check("puts every setting back", cvars.SoftTargetInteract == "1" and cvars.SoftTargetInteractRange == "10" and db.sparkleSaved == nil and cvars.SoftTargetNameplateInteract == "0")

-- run history, keys and search
do
    local clock, inside = 5000, true
    time = function() return clock end
    date = nil
    function IsInInstance() return inside, inside and "party" or "none" end
    function GetInstanceInfo() return "The Deadmines" end
    LOOT_ITEM_SELF = "You receive loot: %s."
    B.Who = function() return "Bad-R" end
    B.Lines = function() return function() end end
    for _, f in ipairs({ "RunHistory", "KeyChart", "Search", "QuestPrep" }) do assert(loadfile("BoxerUI/" .. f .. ".lua"))("BoxerUI", ns) end
    B.RunZone(); B.RunDeath(); B.RunBoss("Edwin VanCleef", 1); B.RunBoss("A wipe", 0)
    B.RunLoot("You receive loot: |cff1eff00|Hitem:1::::|h[Good Boots]|h|r.")
    B.RunLoot("You receive loot: |cffffffff|Hitem:2::::|h[Cloth]|h|r.")
    B.RunLoot("Bob receives loot: |cff1eff00|Hitem:3::::|h[His Boots]|h|r.")
    local r = B.Runs()[1]
    check("a run keeps deaths, bosses and your own good loot", r.deaths == 1 and #r.bosses == 1 and #r.loot == 1)
    inside = false; clock = clock + 100; B.RunZone(); inside = true; clock = clock + 100; B.RunZone()
    check("running back is the same run", #B.Runs() == 1 and not B.Runs()[1].left)
    inside = false; B.RunZone(); clock = clock + 700; B.RunZone()
    check("ten minutes away ends it", B.Runs()[1].done == true)

    C_QuestLog = { IsQuestFlaggedCompleted = function(id) return id == 7848 end, IsOnQuest = function() return false end }
    C_Item.GetItemCount = function(id) return id == 7146 and 1 or 0 end
    local bits = B.KeyString()
    check("keys read from bags and quests", bits:sub(2, 2) == "1" and bits:sub(10, 10) == "1" and bits:sub(1, 1) == "0")
    B.KeyHeard("K" .. bits, "Friend-R")
    check("a guildmate's keys are listed", table.concat(B.KeyLines(), "\n"):find("Friend", 1, true) ~= nil)

    ns.mods = { TrueNorth = { dataset = { quests = { [7] = '{"Linen Run",{},2}' }, items = {} } } }
    B.Findable("Decline duels", "feat")
    local found = B.Find("linen", {})
    check("search finds a quest, with its picture", found.quests[1]:find("^|T.-|t Linen Run$") ~= nil)
    check("search finds a setting", B.Find("duel", {}).settings[1].page == "feat")
    check("one letter finds nothing", #B.Find("l", {}).quests == 0)
end

print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end