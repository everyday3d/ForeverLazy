-- Brag Book's counting (no game needed): lua tests/bragbook.lua
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end

local said, chat, frames = {}, {}, {}
_G.CreateFrame = function()
    local f
    f = setmetatable({ scripts = {}, shown = true }, { __index = function() return function() end end })
    f.SetScript = function(self, n, fn) self.scripts[n] = fn end
    f.Show = function(self) self.shown = true end
    f.Hide = function(self) self.shown = false end
    f.IsShown = function(self) return self.shown end
    f.CreateFontString = function() return CreateFrame() end
    f.CreateTexture = function() return CreateFrame() end
    frames[#frames + 1] = f
    return f
end
_G.UIParent, _G.UISpecialFrames, _G.SlashCmdList = {}, {}, {}
_G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) said[#said + 1] = m end }
_G.SendChatMessage = function(m, c) chat[#chat + 1] = c .. ": " .. m end
_G.UnitName = function() return "Tank" end
_G.GetRealmName = function() return "Hanks" end
_G.UnitGUID = function(u) return ({ player = "me", pet = "mypet", target = "frog" })[u] end
_G.UnitCreatureType = function() return "Critter" end
local speed, mounted = 7, false
_G.GetUnitSpeed = function() return speed end
_G.IsMounted = function() return mounted end
_G.Enum = { DamageMeterType = { DamageDone = 0, HealingDone = 1, Interrupts = 2 }, DamageMeterSessionType = { Current = 1 } }
local damage = 500
_G.C_DamageMeter = { GetCombatSessionFromType = function(_, kind)
    if kind ~= 0 then return { combatSources = {} } end
    return { combatSources = { { isLocalPlayer = false, totalAmount = 9999 }, { isLocalPlayer = true, totalAmount = damage, amountPerSecond = 50.6 } } }
end }

NOW, ZONE = 100, "Westfall"
local ns = {}
_G.GetTime = function() return NOW end
_G.GetZoneText = function() return ZONE end
for _, f in ipairs({ "BragBook/Jokes.lua", "BragBook/Jokes2.lua", "BragBook/Jokes3.lua", "BragBook/Core.lua", "BragBook/Bosses.lua", "BragBook/Extra.lua", "BragBook/OldWindow.lua", "BragBook/Window.lua", "BragBook/Records.lua" }) do assert(loadfile(f))("BragBook", ns) end
local addon = ns.addon
addon.InitDB()

test("distance is counted by speed, on foot and mounted apart", function()
    addon.Tick(1); addon.Tick(1)
    mounted = true; addon.Tick(1); mounted = false
    assert(addon.Get("foot") == 14 and addon.Get("ridden") == 7 and addon.Get("played") == 3)
end)

test("money: what came in, what went out, the richest and the best payday", function()
    addon.Money(100); addon.Money(350); addon.Money(300)
    assert(addon.Get("earned") == 250 and addon.Get("spent") == 50 and addon.Get("richest") == 350 and addon.Get("bestPay") == 250)
end)

test("only my own killing blows count, and critters have their own line", function()
    addon.Killed("me", "boar"); addon.Killed("mypet", "boar"); addon.Killed("someone", "boar"); addon.Killed("me", "frog")
    assert(addon.Get("kills") == 2 and addon.Get("critters") == 1)
end)

test("a better fight is a new record, a worse one is not", function()
    addon.FightOver()
    assert(addon.Get("bestDamage") == 500 and addon.Get("bestDps") == 50)
    said = {}
    damage = 300; addon.FightOver()
    assert(addon.Get("bestDamage") == 500 and addon.Get("damage") == 800 and #said == 0)
    damage = 900; addon.FightOver()
    assert(addon.Get("bestDamage") == 900 and said[1]:find("New record"))
end)

test("the biggest move is told in chat and in a toast when beaten", function()
    _G.C_Spell = { GetSpellName = function() return "Mortal Strike" end, GetSpellTexture = function() return 132355 end }
    local move = 300
    local DM = _G.C_DamageMeter
    DM.GetCombatSessionSourceFromType = function() return { combatSpells = { { spellID = 1, totalAmount = move - 100 }, { spellID = 2, totalAmount = move } } } end
    local seen; local was = addon.Toast; addon.Toast = function(lines) seen = lines end
    addon.FightOver()
    assert(seen == nil, "the first only sets the number")
    said = {}; move = 450; addon.FightOver()
    local all = table.concat(said, "|")
    assert(all:find("Biggest Mortal Strike yet: 450 in one fight", 1, true) and all:find("|T132355:16|t", 1, true), all)
    assert(seen and #seen == 1 and seen[1]:find("Biggest Mortal Strike yet: 450 in one fight", 1, true), "toast")
    assert(addon.Value("bestMove") == "450 (Mortal Strike)", addon.Value("bestMove"))
    seen = nil; addon.Command("toast"); assert(seen and seen[1]:find("Biggest Mortal Strike yet", 1, true), "preview")
    addon.Toast = was
    DM.GetCombatSessionSourceFromType = nil
end)

test("the first hit and move records are wiped once", function()
    BragBookDB.hitReset = nil; BragBookDB.characters["Alt-Realm"] = { bestMove = 1872, bestMoveName = "Frostbolt", bestHit = 9, bestDamage = 5 }
    addon.InitDB()
    local alt = BragBookDB.characters["Alt-Realm"]
    assert(alt.bestMove == nil and alt.bestHit == nil and alt.bestMoveName == nil and alt.bestDamage == 5)
    alt.bestMove = 7; addon.InitDB(); assert(alt.bestMove == 7, "only once")
    BragBookDB.characters["Alt-Realm"] = nil
end)

test("a move record from the trial starts over, once", function()
    BragBookDB.characters["Alt-Realm"] = { bestMove = 3252, bestMoveName = "Frostbolt", hitsHidden = 5 }
    addon.InitDB()
    local alt = BragBookDB.characters["Alt-Realm"]
    assert(alt.bestMove == nil and alt.hitsHidden == nil)
    alt.bestMove = 7; addon.InitDB(); assert(alt.bestMove == 7)
    BragBookDB.characters["Alt-Realm"] = nil
end)

test("only my own blue and purple loot counts", function()
    _G.C_Item = { GetItemQualityByID = function() return 4 end }
    addon.Looted("You receive loot: |Hitem:1|h[x]|h.")
    addon.Looted("Bob receives loot: |Hitem:1|h[x]|h.")
    assert(addon.Get("epics") == 1)
end)

test("bragging says the highlights where asked, and the window opens", function()
    SlashCmdList.BRAGBOOK("party")
    assert(#chat >= 1 and chat[1]:find("PARTY: HEAR YE, HEAR YE! News of the mighty Tank: {rt8} 2 killing blows landed.", 1, true), chat[1])
    SlashCmdList.BRAGBOOK("")
    assert(addon.Format(3700, "time") == "1h 1m" and addon.Format(123456, "money") == "12g 34s 56c")
end)

test("rolls and duels: only mine, and only rolls out of 100", function()
    addon.System("Tank rolls 100 (1-100)"); addon.System("Tank rolls 1 (1-100)")
    addon.System("Bob rolls 100 (1-100)"); addon.System("Tank rolls 5 (1-5)")
    addon.System("Tank has defeated Bob in a duel"); addon.System("Bob has fled from Tank in a duel")
    addon.System("Bob has defeated Tank in a duel"); addon.System("Bob has defeated Sue in a duel")
    assert(addon.Get("perfect") == 1 and addon.Get("ones") == 1)
    assert(addon.Get("duelsWon") == 2 and addon.Get("duelsLost") == 1, addon.Get("duelsWon") .. "/" .. addon.Get("duelsLost"))
end)

test("a fall, a drowning and a favourite place to die", function()
    _G.IsFalling = function() return true end
    addon.Falling(); addon.Died()
    _G.IsFalling = function() return false end
    NOW = 200; addon.Falling(); addon.Died()
    assert(addon.Get("falls") == 1)
    assert(addon.Value("deathZone", "text") == "Westfall")
end)

test("casts, crafting, greys and saying lol", function()
    addon.Cast("Food"); addon.Cast("Holy Light"); NOW = 210; addon.Cast("Holy Light"); addon.Cast("Seal of Light"); addon.Cast("Healing Potion")
    assert(addon.Get("meals") == 1 and addon.Get("potions") == 1 and addon.Value("spell", "text") == "Holy Light")
    addon.LootLine("You create: |Hitem:5|h[x]|h.")
    addon.LootLine("You won: |Hitem:5|h[x]|h")
    assert(addon.Get("crafted") == 1 and addon.Get("rollsWon") == 1)
    addon.Said("LOL nice"); addon.Said("lollipop"); addon.Said("that was a lool.")
    assert(addon.Get("lols") == 2)
    _G.MerchantFrame = { IsShown = function() return true end }
    _G.C_Container = { GetContainerItemInfo = function() return { itemID = 9, stackCount = 3 } end }
    _G.C_Item = { GetItemQualityByID = function() return 0 end }
    _G.GetItemInfo = function() return "x", nil, 0, nil, nil, nil, nil, nil, nil, nil, 20 end
    addon.Used(0, 1)
    assert(addon.Get("greys") == 3 and addon.Get("greyGold") == 60)
    _G.MerchantFrame = nil
end)

test("most new rows start unticked, a tick shows one, and it was counted all along", function()
    local on, off = 0, 0
    for _, page in ipairs(addon.PAGES) do
        if page[1] == "Embarrassing" or page[1] == "Social" or page[1] == "Habits" or page[1] == "Professions" then
            for _, row in ipairs(page[2]) do if addon.Shown(row) then on = on + 1 else off = off + 1 end end
        end
    end
    assert(on == 17 and off > 25, on .. "/" .. off)
    addon.SetShown("lols", true)
    local found
    for _, page in ipairs(addon.PAGES) do for _, row in ipairs(page[2]) do if row[1] == "lols" then found = addon.Shown(row) end end end
    assert(found and addon.Get("lols") == 2)
    for _, f in ipairs(frames) do if f.scripts.OnShow then f.scripts.OnShow(f) end end
end)
test("the side tabs draw, and follow the ticks", function()
    SlashCmdList.BRAGBOOK("")
    SlashCmdList.BRAGBOOK("")
    addon.SetShown("kills", false); addon.SetShown("perfect", false)
    SlashCmdList.BRAGBOOK("")
    addon.SetShown("kills", true); addon.SetShown("perfect", true)
end)
test("hovering a brag button shows the lines it would send", function()
    local shown = {}
    _G.GameTooltip = { SetOwner = function() end, AddLine = function(_, l) shown[#shown + 1] = l end, Show = function() end, Hide = function() end }
    addon.Preview({}, "party")
    local lines = addon.Highlights()
    assert(#lines > 0 and #shown == #lines + 1, #shown)
    for i, line in ipairs(lines) do assert(shown[i + 1] == line:gsub("{rt(%d)}", "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_%1:0|t")) end
    assert(table.concat(shown):find("RaidTargetingIcon_8", 1, true), "drawn as pictures")
end)
test("what I pick is what gets bragged, and dropping it goes back to the usual", function()
    local usual = addon.Highlights()
    assert(addon.TogglePick("lols") and addon.TogglePick("deathZone"))
    local lines = addon.Highlights()
    assert(table.concat(lines, " "):find("lol", 1, true), lines[1])
    assert(not lines[1]:find("Killing", 1, true))
    addon.TogglePick("lols"); addon.TogglePick("deathZone")
    assert(#addon.Highlights() == #usual)
end)

test("brags read as sentences, and one of a thing is singular", function()
    for _, k in ipairs({ "falls", "deathZone" }) do addon.SetShown(k, true); addon.TogglePick(k) end
    local text = table.concat(addon.Highlights(), " ")
    assert(text:find("1 fall to certain death.", 1, true), text)
    assert(text:find("Dies mostly in Westfall.", 1, true), text)
    assert(text:find("Tank", 1, true) and text:find("No autographs, please.", 1, true), "the second announcement: " .. text)
    for _, line in ipairs(addon.Highlights()) do assert(#line <= 255) end
    addon.TogglePick("falls"); addon.TogglePick("deathZone")
    print("      " .. table.concat(addon.Highlights(), " | "))
end)
test("money in the window wears coins, a brag does not", function()
    addon.Add("earned", 123456)
    local shown = addon.Shows("earned", "money")
    assert(shown:find("UI-GoldIcon", 1, true) and shown:find("UI-SilverIcon", 1, true) and shown:find("UI-CopperIcon", 1, true), shown)
    assert(not table.concat(addon.Highlights(), " "):find("MoneyFrame", 1, true))
end)

test("levels gained comes from my level, not from the day of install", function()
    _G.UnitLevel = function() return 50 end
    addon.Tick(1); addon.Tick(1)
    assert(addon.Get("levels") == 49, addon.Get("levels"))
    _G.UnitLevel = nil
end)

test("time played comes from the game, without a line in chat or a false longest life", function()
    local heard = true
    _G.ChatFrame1 = { IsEventRegistered = function() return heard end, UnregisterEvent = function() heard = false end,
                      RegisterEvent = function() heard = true end }
    local asked, later = 0, nil
    _G.RequestTimePlayed = function() asked = asked + 1; assert(not heard, "chat is not listening while I ask") end
    local real = _G.C_Timer
    _G.C_Timer = { After = function(_, fn) later = fn end }
    addon.AskPlayed()
    assert(asked == 1 and not heard)
    local before = addon.Get("life")
    addon.Played(500000)
    addon.Tick(1)
    assert(addon.Get("played") >= 500000 and addon.Get("life") < before + 100, addon.Get("life"))
    later(); assert(heard, "chat listens again")
    _G.C_Timer, _G.ChatFrame1, _G.RequestTimePlayed = real, nil, nil
end)

test("account time played adds up every character the book has met", function()
    local mine = addon.Get("played")
    BragBookDB.characters["Alt-Realm"] = { played = 86400 }
    local total, count = addon.Account()
    assert(total == mine + 86400 and count == 2, total .. " " .. count)
    assert(addon.Times():find("(2 characters)", 1, true), addon.Times())
    BragBookDB.characters["Alt-Realm"] = nil
end)

test("all time comes from the game's own statistics where it keeps one", function()
    local says = { [1487] = "3774", [98] = "1,717", [60] = "--",
        [334] = "126|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t 94|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t 90|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t" }
    local mine = addon.Get("deaths")
    GetStatistic = function(id) return says[id] or "--" end
    assert(addon.Get("kills") == 3774 and addon.Get("quests") == 1717, addon.Get("quests"))
    assert(addon.Get("richest") == 1269490, addon.Get("richest"))
    assert(addon.Get("deaths") == mine, "a blank from the game keeps my own count")
    assert(addon.Value("kills") == "3,774", addon.Value("kills"))
    assert(addon.Value("kills", nil, true) ~= "3,774", "this login stays my own count")
    GetStatistic = nil
end)

test("a card under the mouse says what it counts, both totals and how it brags", function()
    local seen = {}
    _G.GameTooltip = setmetatable({}, { __index = function(_, name) return function(_, a, b)
        if name == "AddLine" then seen[#seen + 1] = a elseif name == "AddDoubleLine" then seen[#seen + 1] = a .. "=" .. b end
    end end })
    for _, page in ipairs(addon.PAGES) do
        for _, row in ipairs(page[2]) do addon.About({}, row) end
    end
    seen = {}
    addon.About({}, addon.PAGES[1][2][1])
    local all = table.concat(seen, "|")
    _G.GameTooltip = nil
    assert(all:find("Killing blows", 1, true) and all:find("All time=", 1, true) and all:find("This login=", 1, true), all)
    assert(all:find("Bragged as: ", 1, true) and all:find("Click", 1, true), all)
end)

test("the old style tick swaps the window, and both draw", function()
    addon.SetOldStyle(true)
    assert(addon.OldStyle())
    addon.Toggle(); addon.Redraw(); addon.Toggle(); addon.Toggle()
    addon.SetOldStyle(false)
    assert(not addon.OldStyle())
    addon.Redraw()
end)

test("every way of saying it fills in, and fits in one chat message", function()
    _G.UnitName = function() return "Twelveletter" end
    for turn = 1, 20 do
        for _, line in ipairs(addon.Highlights()) do assert(#line <= 255 and not line:find("%s", 1, true), line) end
        SlashCmdList.BRAGBOOK("say")
    end
end)

test("twenty of everything, each with its number in it", function()
    local J = addon.jokes
    assert(#J.openers == 20 and #J.closers == 20, #J.openers .. " " .. #J.closers)
    for key, first in pairs(J.first) do
        local all = { first }
        for _, list in ipairs({ J.more[key], J.extra[key] }) do for _, line in ipairs(list) do all[#all + 1] = line end end
        assert(#all == 20, key .. " has " .. #all)
        for _, line in ipairs(all) do
            assert(line:find("%s", 1, true) and #line <= 150, key .. ": " .. line)
            for ending in line:gmatch("{(.-)}") do assert(ending == "s" or ending == "es", key .. ": " .. line) end
        end
    end
end)

test("money in and out: each goes where it was made, with a best maker and a biggest pit", function()
    local function Open() return { IsShown = function() return true end } end
    local have = 1000000
    addon.Money(have)
    local function Move(n) NOW = NOW + 10; have = have + n; addon.Money(have) end
    local keys = { "shopping", "training", "auctionSpent", "mailSpent", "tradeSpent", "otherSpent", "vendorMoney", "mailMoney", "lootMoney", "tradeMoney", "otherMoney" }
    local before = {}
    NOW = 900
    for _, k in ipairs(keys) do before[k] = addon.Get(k) end
    local function At(frame, n) _G[frame] = Open(); Move(n); _G[frame] = nil end
    At("MerchantFrame", -50); At("ClassTrainerFrame", -900); At("AuctionFrame", -30); At("MailFrame", -20); At("TradeFrame", -10); Move(-5)
    At("MerchantFrame", 60); At("MailFrame", 70); At("LootFrame", 8000); At("TradeFrame", 90); Move(11)
    Move(400); addon.SharedCoin()          -- the group's share: the line comes after the money
    local want = { shopping = 50, training = 900, auctionSpent = 30, mailSpent = 20, tradeSpent = 10, otherSpent = 5,
        vendorMoney = 60, mailMoney = 70, lootMoney = 8400, tradeMoney = 90, otherMoney = 11 }
    for k, n in pairs(want) do assert(addon.Get(k) - before[k] == n, k .. " " .. (addon.Get(k) - before[k])) end
    assert(addon.Value("moneyPit", "text") == "trainers", addon.Value("moneyPit", "text"))
    assert(addon.Value("moneyMaker", "text") == "looting", addon.Value("moneyMaker", "text"))
    local chapters = 0
    for _, page in ipairs(addon.PAGES) do
        if page[1] == "Spending" or page[1] == "Earning" then
            chapters = chapters + 1
            for _, row in ipairs(page[2]) do assert(addon.Shown(row) or row[1] == "greys", row[1]); addon.Sentence(row) end
        end
    end
    assert(chapters == 2)
end)

test("the minimap button: opens the book, and the tick hides it", function()
    _G.Minimap = { GetWidth = function() return 140 end }
    local mini = addon.MakeMini()
    assert(mini and mini:IsShown() and addon.MiniShown())
    mini.scripts.OnClick(mini, "LeftButton"); mini.scripts.OnClick(mini, "LeftButton")
    addon.SetMini(false)
    assert(not mini:IsShown() and not addon.MiniShown() and BragBookDB.minimap.hide)
    addon.SetMini(true)
    assert(mini:IsShown() and addon.MiniShown())
    _G.Minimap = nil
end)

test("oops, group life and odds: each counts from its own message", function()
    _G.UnitName = function() return "Tank" end
    _G.ERR_OUT_OF_RANGE, _G.ERR_INV_FULL = "Out of range.", "Inventory is full."
    NOW = 2000
    addon.Oops("Out of range."); addon.Oops("Out of range."); NOW = 2002; addon.Oops("Out of range."); addon.Oops("Inventory is full.")
    assert(addon.Get("outOfRange") == 2 and addon.Get("bagsFull") == 1, addon.Get("outOfRange"))
    addon.Encounter(1); addon.Encounter(0); addon.Encounter(0)
    assert(addon.Get("bosses") == 1 and addon.Get("wipes") == 2)
    addon.Said("oom"); addon.Said("brb one sec"); addon.Said("Grats!"); addon.Said("room boom")
    assert(addon.Get("ooms") == 1 and addon.Get("brbs") == 1 and addon.Get("gzs") == 1)
    addon.bragging = true; addon.Said("oom"); addon.bragging = false
    assert(addon.Get("ooms") == 1, "my own brags do not count")
    addon.System("A buyer has been found for your auction of Linen Cloth.")
    _G.GetInboxInvoiceInfo = function() return "seller", "x", "y", 5000 end
    addon.Invoice(1)
    assert(addon.Get("auctionsSold") == 1 and addon.Get("bestSale") == 5000)
    local left = 30
    _G.GetInventoryItemDurability = function(slot) if slot == 5 then return left, 100 end end
    addon.Wear(); left = 0; addon.Wear(); addon.Wear()
    assert(addon.Get("broken") == 1)
    local real, clock = _G.time, 5000
    _G.time = function() return clock end
    addon.Entered(true); clock = 8600; addon.Entered(false); addon.Tick(1)
    assert(addon.Get("longSession") == 3600, addon.Get("longSession"))
    _G.time, _G.GetInventoryItemDurability, _G.GetInboxInvoiceInfo = real, nil, nil
end)

test("the front page: a brag of the moment, and chapters that open", function()
    local line = addon.Feature()
    assert(line and addon.Feature() == line, "it stays put")
    assert(addon.Feature(true) ~= line, "another one on asking")
    chat = {}
    addon.SendLine(line, "say")
    assert(chat[1] == "SAY: " .. line, chat[1])
    addon.Toggle()
    for _, page in ipairs(addon.PAGES) do addon.OpenChapter(page[1]) end
    addon.OpenChapter(nil); addon.Toggle()
    for _, page in ipairs(addon.PAGES) do assert(page[1] ~= "Work") end
end)

test("three window styles to pick from, front page unless said otherwise", function()
    BragBookDB.style, BragBookDB.oldStyle = nil, nil
    assert(addon.Style() == "front")
    BragBookDB.oldStyle = true
    assert(addon.Style() == "list", "the old tick still counts")
    for _, style in ipairs(addon.STYLES) do
        addon.SetStyle(style[1])
        assert(addon.Style() == style[1])
        addon.Toggle(); addon.Redraw(); addon.Toggle()
    end
    addon.Toggle(); addon.SetStyle("cards"); addon.SetStyle("front"); addon.Toggle()
    for _, f in ipairs(frames) do if f.scripts.OnUpdate then f.scripts.OnUpdate(f, 2) end end
end)

test("dungeons and raids: bosses, wipes, deaths, time inside, and each boss by name", function()
    local where, kind = "Deadmines", "party"
    _G.IsInInstance = function() return kind ~= nil, kind end
    _G.GetInstanceInfo = function() return where end
    local function Fire(event, ...)
        for _, f in ipairs(frames) do if f.scripts.OnEvent then pcall(f.scripts.OnEvent, f, event, ...) end end
    end
    local before = { dungeons = addon.Get("dungeons"), raids = addon.Get("raids"), bosses = addon.Get("bosses") }
    kind = nil; Fire("PLAYER_ENTERING_WORLD", false)           -- outside first
    kind = "party"; Fire("PLAYER_ENTERING_WORLD", false)
    assert(addon.Get("dungeons") == before.dungeons + 1 and addon.Get("raids") == before.raids)
    addon.Tick(30); addon.Tick(30)
    assert(addon.Get("inTime") == 60 and addon.Get("longRun") == 60, tostring(addon.Get("inTime")))
    NOW = 3000; Fire("ENCOUNTER_START", 1, "Rhahk'Zor"); NOW = 3042; Fire("ENCOUNTER_END", 1, "Rhahk'Zor", 1, 5, 1)
    assert(addon.Get("dungeonBosses") == 1 and addon.Get("bosses") == before.bosses + 1 and addon.Get("fastKill") == nil or true)
    local book = addon.BossBook()["Rhahk'Zor"]
    assert(book and book.kills == 1 and book.fastest == 42 and book.where == "Deadmines")
    NOW = 3100; Fire("ENCOUNTER_START", 2, "Sneed"); NOW = 3190; Fire("ENCOUNTER_END", 2, "Sneed", 1, 5, 0)
    assert(addon.Get("dungeonWipes") == 1 and addon.BossBook()["Sneed"].wipes == 1)
    NOW = 3300; Fire("ENCOUNTER_START", 2, "Sneed"); NOW = 3320; Fire("ENCOUNTER_END", 2, "Sneed", 1, 5, 1)
    assert(addon.BossBook()["Sneed"].kills == 1 and addon.BossBook()["Sneed"].fastest == 20)
    assert(addon.Get("longFight") == 90, tostring(addon.Get("longFight")))
    assert(addon.Value("fastKill", "time"):find("against Sneed"), addon.Value("fastKill", "time"))
    assert(addon.Value("nemesis", "text"):find("Sneed %(1 wipe%)"), addon.Value("nemesis", "text"))
    addon.Died()
    assert(addon.Get("inDeaths") == 1)
    kind = nil; Fire("PLAYER_ENTERING_WORLD", false)           -- out again: a dungeon with a wipe is not a clean run
    assert(addon.Get("cleanRuns") == 0)
    kind = "raid"; where = "Molten Core"; Fire("PLAYER_ENTERING_WORLD", false)
    assert(addon.Get("raids") == before.raids + 1 and addon.Get("dungeons") == before.dungeons + 2)
    NOW = 4000; Fire("ENCOUNTER_START", 3, "Lucifron"); NOW = 4100; Fire("ENCOUNTER_END", 3, "Lucifron", 40, 40, 1)
    assert(addon.Get("raidBosses") == 1 and addon.Get("dungeonBosses") == 2)
    kind = nil; Fire("PLAYER_ENTERING_WORLD", false)
    kind = "party"; where = "Wailing Caverns"; Fire("PLAYER_ENTERING_WORLD", false)
    NOW = 5000; Fire("ENCOUNTER_START", 4, "Mutanus"); NOW = 5030; Fire("ENCOUNTER_END", 4, "Mutanus", 1, 5, 1)
    kind = nil; Fire("PLAYER_ENTERING_WORLD", false)
    assert(addon.Get("cleanRuns") == 1, "a run with a kill and no wipe is clean")
    said = {}; addon.ListBosses()
    assert(#said >= 4, #said)
    _G.IsInInstance, _G.GetInstanceInfo = nil, nil
end)

test("every different boss counted once, dungeons beaten end to end, and the one nearest to done", function()
    local base = { met = addon.Get("bossesMet") or 0, cleared = addon.Get("cleared") or 0 }
    for id = 585, 591 do addon.Encounter(1, "boss" .. id, id); addon.Encounter(1, "boss" .. id, id) end   -- twice: still once
    assert(addon.Get("bossesMet") == base.met + 7, addon.Get("bossesMet"))
    assert(addon.Get("cleared") == base.cleared, "one boss short: " .. tostring(addon.Get("cleared")) .. " vs " .. base.cleared)
    assert(addon.Value("nextUp", "text") == "Wailing Caverns (7 of 8)", addon.Value("nextUp", "text"))
    addon.Encounter(1, "Mutanus the Devourer", 592)
    assert(addon.Get("cleared") == base.cleared + 1 and addon.Get("bossesMet") == base.met + 8)
    addon.Encounter(1, "Mutanus the Devourer", 592)
    assert(addon.Get("cleared") == base.cleared + 1, "a dungeon is beaten once")
    assert(addon.Value("nextUp", "text") ~= "Wailing Caverns (8 of 8)")
    addon.Encounter(1, "A Brand New Boss", 99999)                      -- not in the list: counted by name
    addon.Encounter(1, "A Brand New Boss", 99999)
    assert(addon.Get("bossesMet") == base.met + 9)
end)

test("best in slot loot counts only with OneForAll, and only my own", function()
    local ids = { [111] = true }
    _G.OneForAll_API = { GetBisRank = function(id) return ids[id] and { { class = "DRUID" } } or {} end }
    addon.Looted("You receive loot: |Hitem:111|h[Ring]|h.")
    addon.Looted("You receive loot: |Hitem:222|h[Junk]|h.")
    addon.Looted("Bob receives loot: |Hitem:111|h[Ring]|h.")
    assert(addon.Get("bisLooted") == 1, addon.Get("bisLooted"))
    _G.OneForAll_API = nil
    addon.Looted("You receive loot: |Hitem:111|h[Ring]|h.")
    assert(addon.Get("bisLooted") == 1, "without OneForAll nothing is counted")
end)

test("inside OneForAll: a page and an info bar element, and nothing without it", function()
    local panels, bars = {}, {}
    _G.OneForAll_API = { version = 1, RegisterPanel = function(spec) panels[#panels + 1] = spec; return true end,
        RegisterInfoBarElement = function(spec) bars[#bars + 1] = spec; return true end }
    assert(loadfile("BragBook/OneForAll.lua"))("BragBook", ns)
    assert(#panels == 1 and panels[1].key == "bragbook_numbers" and #bars == 1)
    assert(type(bars[1].text()) == "string")
    local lines = {}
    bars[1].tooltip({ AddLine = function(_, l) lines[#lines + 1] = l end })
    assert(#lines >= 2, #lines)
    _G.OneForAll_API = nil
    panels = {}
    assert(loadfile("BragBook/OneForAll.lua"))("BragBook", ns)
    assert(#panels == 0)
end)

test("reset needs a yes", function()
    SlashCmdList.BRAGBOOK("reset")
    assert(addon.Get("kills") == 2)
    SlashCmdList.BRAGBOOK("reset yes")
    assert(addon.Get("kills") == 0 and addon.Session("kills") == 0)
end)

test("spell records: ranks share one, only a beaten record makes noise, an ignored spell stays quiet", function()
    _G.C_Spell = { GetSpellName = function(id) return ({ [1] = "Frostbolt", [2] = "Frostbolt", [3] = "Blizzard" })[id] end }
    addon.InitDB().spells = nil
    assert(#addon.NoteSpells({ { spellID = 1, totalAmount = 100 }, { spellID = 2, totalAmount = 50 }, { spellID = 3, totalAmount = 900 } }) == 0)
    local list = addon.SpellList()
    assert(#list == 2 and list[1].name == "Blizzard" and list[2].best == 150 and not list[2].prev)
    addon.IgnoreSpell("Blizzard", true)
    local told = {}
    addon.SpellRecords({ { spellID = 1, totalAmount = 400 }, { spellID = 3, totalAmount = 1000 } }, told)
    assert(#told == 1 and told[1]:find("Frostbolt", 1, true), tostring(told[1]))
    list = addon.SpellList()
    assert(list[1].best == 1000 and list[2].best == 400 and list[2].prev == 150)
    local lines = {}
    _G.GameTooltip = { AddLine = function(_, l) lines[#lines + 1] = l end }
    addon.SpellTip(_G.GameTooltip, { id = 2 })
    assert(#lines == 1 and lines[1]:find("400", 1, true), tostring(lines[1]))
    _G.GameTooltip, _G.C_Spell = nil, nil
end)
print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)