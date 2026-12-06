-- ForeverLazy Blessings on its own and beside Forever Lazy (no game needed): lua tests/lazyblessings.lua
-- Needs the shared files: tools\sync_blessings.ps1
local now = 1000
GetTime = function() return now end
tinsert, unpack = table.insert, table.unpack
InCombatLockdown = function() return false end
local frames, flHere, sent, said = {}, false, {}, {}
local function Frame(name)
    local f = { shown = true, attrs = {}, scripts = {} }
    f.SetAttribute = function(self, k, v) self.attrs[k] = v end
    f.GetAttribute = function(self, k) return self.attrs[k] end
    f.SetText = function(self, t) self.text = t end
    f.GetText = function(self) return self.text end
    f.SetChecked = function(self, v) self.checked = v end
    f.GetChecked = function(self) return self.checked end
    f.Show = function(self) self.shown = true end
    f.Hide = function(self) self.shown = false end
    f.IsShown = function(self) return self.shown end
    f.SetScript = function(self, w, fn) self.scripts[w] = fn end
    f.HookScript = f.SetScript
    f.CreateFontString = function() return Frame() end
    f.CreateTexture = function() return Frame() end
    setmetatable(f, { __index = function(_, k) if type(k) == "string" and k:match("^%u") then return function() end end end })
    if name then frames[name] = f end
    return f
end
local made = {}
CreateFrame = function(_, name) local f = Frame(name); made[#made + 1] = f; return f end
UIParent, GameTooltip, UISpecialFrames = Frame(), Frame(), {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, line) said[#said + 1] = line end }
SlashCmdList = {}
C_AddOns = { IsAddOnLoaded = function(n) return n == "ForeverLazy" and flHere end }
IsShiftKeyDown = function() return false end
IsInGroup = function() return true end
IsInRaid = function() return false end
UnitIsDeadOrGhost = function() return false end
UnitIsConnected = function() return true end
local group = { player = { "Tank", "PALADIN" } }
UnitExists = function(u) return group[u] ~= nil end
UnitName = function(u) return group[u] and group[u][1] end
UnitClass = function(u) local g = group[u] or group.player; return g[2], g[2] end
C_UnitAuras = { GetBuffDataByIndex = function() return nil end }
C_Spell = { IsSpellInRange = function() return true end, GetSpellTexture = function() return "icon" end }
GetNumSpellTabs = function() return 1 end
GetSpellTabInfo = function() return "Holy", "i", 0, 1 end
GetSpellBookItemName = function() return "Blessing of Might" end
local comm = { Embed = function(_, t)
    t.RegisterComm = function(self, prefix, method) self.comms = self.comms or {}; self.comms[prefix] = method end
    t.SendCommMessage = function(_, prefix, text, channel) sent[#sent + 1] = { prefix, text, channel } end
end }
LibStub = function(name) if name == "AceComm-3.0" then return comm end end

local function Load()
    frames, made, sent, said = {}, {}, {}, {}
    ForeverLazyBlessingsDB = nil
    local ns = {}
    for _, file in ipairs({ "Core.lua", "Report.lua", "Blessings.lua", "Options.lua" }) do
        assert(loadfile("ForeverLazyBlessings/" .. file))("ForeverLazyBlessings", ns)
    end
    for _, f in ipairs(made) do
        if f.scripts.OnEvent then pcall(f.scripts.OnEvent, f, "ADDON_LOADED", "ForeverLazyBlessings") end
    end
    return ns.addon
end

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end

test("the shared blessing file is the same as Forever Lazy's (run tools\\sync_blessings.ps1)", function()
    for _, f in ipairs({ "Blessings.lua", "Report.lua" }) do
        local a, b = io.open("ForeverLazy/" .. f, "rb"), io.open("ForeverLazyBlessings/" .. f, "rb")
        assert(a:read("a") == b:read("a"), f); a:close(); b:close()
    end
end)

test("on its own the panel is on, uses its own frame names and casts", function()
    flHere = false
    local addon = Load()
    assert(addon.GetDB().blessPanel == true)
    addon.GetDB().blessSolo = true
    addon.BlessingsRefresh()
    local b = frames.ForeverLazyBlessingsButton
    assert(b, "no button")
    assert(not frames.ForeverLazyBlessButton and not frames.ForeverLazyBlessings)
    assert(b.attrs.macrotext == "/cast [@player,help,nodead] Blessing of Might", tostring(b.attrs.macrotext))
end)

test("it speaks the same language to other paladins as Forever Lazy", function()
    flHere = false
    local addon = Load()
    assert(addon.comms.FLBLS == "OnBlessSync" and addon.comms.FLBLSP == "OnBlessNames")
    addon.BlessSend("U")
    assert(#sent == 2 and sent[1][1] == "FLBLS" and sent[1][2]:match("^1|U|.*PALADIN=Might") and sent[1][3] == "PARTY", sent[1] and sent[1][2])
    assert(sent[2][1] == "FLBLSP" and sent[2][2] == "1|", "going by class sends no names: " .. sent[2][2])
end)

test("/fb turns the panel off and on, and says /fb, not /lazy", function()
    flHere = false
    local addon = Load()
    SlashCmdList.FOREVERLAZYBLESSINGS("")
    assert(addon.GetDB().blessPanel == false)
    SlashCmdList.FOREVERLAZYBLESSINGS("on")
    assert(addon.GetDB().blessPanel == true)
    SlashCmdList.FOREVERLAZYBLESSINGS("nonsense")
    assert(addon.GetDB().blessPanel == true, "an unknown word must not toggle the panel")
    for _, line in ipairs(said) do assert(not line:find("/lazy", 1, true) and not line:find("Forever Lazy: ", 1, true), line) end
end)

test("rewording keeps up with several mentions", function()
    local addon = Load()
    assert(addon.Reword("/lazy blessings on or /lazy blessings off") == "/fb on or /fb off")
end)

test("beside Forever Lazy it stays quiet: no panel, no messages to others", function()
    flHere = true
    local addon = Load()
    addon.GetDB().blessSolo = true
    addon.BlessingsRefresh()
    addon.BlessSend("H")
    addon:OnBlessSync("FLBLS", "1|H|PALADIN=Might", "PARTY", "Other")
    assert(not frames.ForeverLazyBlessingsButton, "it built a panel")
    assert(#sent == 0, "it sent " .. #sent)
    SlashCmdList.FOREVERLAZYBLESSINGS("on")
    assert(said[#said]:find("/lazy blessings on", 1, true), said[#said])
end)

test("the quiet note at login is said once", function()
    flHere = true
    Load()
    local function Login() for _, f in ipairs(made) do if f.scripts.OnEvent then pcall(f.scripts.OnEvent, f, "PLAYER_LOGIN") end end end
    Login(); Login()
    local n = 0
    for _, line in ipairs(said) do if line:find("staying out of the way", 1, true) then n = n + 1 end end
    assert(n == 1, "said " .. n .. " times")
end)

test("the settings page builds and its boxes change the settings", function()
    flHere = false
    local addon = Load()
    local page = frames.ForeverLazyBlessings_Options
    local before = #made
    page.scripts.OnShow(page)
    local boxes = {}
    for i = before + 1, #made do if made[i].scripts.OnClick then boxes[#boxes + 1] = made[i] end end
    local share = boxes[5]
    share.checked = false; share.scripts.OnClick(share)
    assert(addon.GetDB().blessShare == false)
    share.checked = true; share.scripts.OnClick(share)
    assert(addon.GetDB().blessShare == nil)
end)

test("PallyPower: the leader's assignments for me win, only when I follow it", function()
    flHere = false
    local addon = Load()
    GetSpellTabInfo = function() return "Holy", "i", 0, 2 end
    GetSpellBookItemName = function(i) return ({ "Blessing of Might", "Blessing of Kings" })[i] end
    UnitIsGroupLeader = function(n) return n == "Lead" end
    UnitIsGroupAssistant = function(n) return n == "Helper" end
    assert(addon.comms.PLPWR == "OnBlessPP")
    local avail = addon.BlessingsAvailable()
    local function Warrior() return addon.BlessingFor("WARRIOR", avail) end
    assert(Warrior() == "Blessing of Might")
    addon:OnBlessPP("PLPWR", "ASSIGN Tank 1 3", "RAID", "Lead-Realm")
    assert(Warrior() == "Blessing of Might", "it listened while not following")
    SlashCmdList.FOREVERLAZYBLESSINGS("pp")
    assert(addon.GetDB().blessFollowPP == true)
    addon:OnBlessPP("PLPWR", "ASSIGN Tank 1 3", "RAID", "Nobody")
    addon:OnBlessPP("PLPWR", "ASSIGN Other 1 3", "RAID", "Lead")
    assert(Warrior() == "Blessing of Might", "someone not leading, or someone else's line, was believed")
    addon:OnBlessPP("PLPWR", "ASSIGN Tank 1 3", "RAID", "Lead-Realm")
    assert(Warrior() == "Blessing of Kings", tostring(Warrior()))
    assert(addon.BlessingFor("ROGUE", avail) == "Blessing of Might", "another class changed")
    addon:OnBlessPP("PLPWR", "ASSIGN Tank 1 0", "RAID", "Helper")
    assert(Warrior() == nil, "an assistant's none was not followed")
    addon:OnBlessPP("PLPWR", "MASSIGN Tank 2", "RAID", "Lead")
    assert(Warrior() == "Blessing of Might" and addon.BlessingFor("PRIEST", avail) == "Blessing of Might")
    addon:OnBlessPP("PLPWR", "MASSIGN Tank 3", "RAID", "Lead")
    assert(addon.BlessingFor("PRIEST", avail) == "Blessing of Kings")
    addon:OnBlessPP("PLPWR", "CLEAR", "RAID", "Lead")
    assert(Warrior() == "Blessing of Might" and addon.BlessingFor("ROGUE", avail) == "Blessing of Might" and addon.BlessingFor("PRIEST", avail) == nil, "clear did not bring my choices back")
    addon:OnBlessPP("PLPWR", "ASSIGN Tank 1 3", "RAID", "Lead")
    SlashCmdList.FOREVERLAZYBLESSINGS("pp off")
    assert(addon.GetDB().blessFollowPP == nil and Warrior() == "Blessing of Might")
end)

test("soft pill look: on to start with, and the old look can be switched back", function()
    flHere = false
    local addon = Load()
    assert(addon.GetDB().blessPlain == nil)
    addon.GetDB().blessSolo = true
    addon.BlessingsRefresh()
    local panel = frames.ForeverLazyBlessingsButton
    assert(panel and panel.capsule, "the button has no rounded shape")
    SlashCmdList.FOREVERLAZYBLESSINGS("pill off")
    addon.BlessingsRefresh()
    assert(addon.GetDB().blessPlain == true)
    SlashCmdList.FOREVERLAZYBLESSINGS("pill")
    assert(addon.GetDB().blessPlain == nil)
end)

local function Party()
    group.party1 = { "Anna", "WARRIOR" }
    group.party2 = { "Bort", "WARRIOR" }
    GetSpellTabInfo = function() return "Holy", "i", 0, 2 end
    GetSpellBookItemName = function(i) return ({ "Blessing of Might", "Blessing of Kings" })[i] end
end
local function RowFor(name)
    for _, f in ipairs(made) do if f.player == name and f.shown then return f end end
end

test("by player: two warriors can get different blessings, and a row casts on its own player", function()
    flHere = false; Party()
    local addon = Load()
    SlashCmdList.FOREVERLAZYBLESSINGS("players")
    assert(addon.GetDB().blessByPlayer == true)
    local anna, bort = RowFor("Anna"), RowFor("Bort")
    assert(anna and bort and RowFor("Tank"), "a row for each player")
    bort.scripts.OnClick(bort, "RightButton", false)             -- Might -> Kings
    assert(addon.GetDB().blessPlayers.Bort == "Blessing of Kings", tostring(addon.GetDB().blessPlayers.Bort))
    assert(RowFor("Anna").attrs.macrotext1 == "/cast [@party1,help,nodead] Blessing of Might", tostring(RowFor("Anna").attrs.macrotext1))
    assert(RowFor("Bort").attrs.macrotext1 == "/cast [@party2,help,nodead] Blessing of Kings", tostring(RowFor("Bort").attrs.macrotext1))
    assert(addon.BlessingForMember({ name = "Bort", class = "WARRIOR" }, addon.BlessingsAvailable()) == "Blessing of Kings")
end)

test("by player: a class with mixed blessings is not claimed to other paladins, a same one is", function()
    flHere = false; Party()
    local addon = Load()
    addon.GetDB().blessByPlayer = true
    local function Classes() return sent[#sent - 1][2] end
    addon.BlessSend("U")
    assert(Classes():find("WARRIOR=Might", 1, true), Classes())
    addon.GetDB().blessPlayers = { Bort = "Blessing of Kings", Tank = "none" }
    addon.BlessSend("U")
    assert(not Classes():find("WARRIOR", 1, true), Classes())
    assert(sent[#sent][2] == "1|Anna:Might,Bort:Kings,Tank:none", sent[#sent][2])
end)

-- another paladin, "Alba", comes before "Tank" in the alphabet; "Zed" comes after
local function With(other)
    flHere = false; Party()
    group.party3 = { other, "PALADIN" }
    local addon = Load()
    addon.GetDB().blessByPlayer = true
    addon.GetDB().blessPlayers = { [other] = "none" }
    addon.BlessingsRefresh()
    return addon
end
local function Casts(name) return RowFor(name).attrs.macrotext1 end

test("a name another paladin gives is theirs, and only that name", function()
    local addon = With("Alba")
    addon:OnBlessSync("FLBLS", "1|U|", "PARTY", "Alba")
    addon:OnBlessNames("FLBLSP", "1|Bort:Might", "PARTY", "Alba")
    assert(Casts("Anna") == "/cast [@party1,help,nodead] Blessing of Might", tostring(Casts("Anna")))
    assert(Casts("Bort") == nil and RowFor("Bort").coveredBy == "Alba")
    assert(RowFor("Anna").coveredBy == nil)
end)

test("when two give the same to a name, the one later in the alphabet does not take it", function()
    local addon = With("Zed")
    addon:OnBlessNames("FLBLSP", "1|Bort:Might", "PARTY", "Zed")
    assert(Casts("Bort") == "/cast [@party2,help,nodead] Blessing of Might")
end)

test("their named choice beats their class choice", function()
    local addon = With("Alba")
    addon:OnBlessSync("FLBLS", "1|U|WARRIOR=Might", "PARTY", "Alba")
    addon:OnBlessNames("FLBLSP", "1|Bort:Kings", "PARTY", "Alba")
    assert(Casts("Anna") == nil, "the class choice still holds for Anna")
    assert(Casts("Bort") == "/cast [@party2,help,nodead] Blessing of Might", "Alba gives Bort Kings, so Might is mine")
    addon:OnBlessSync("FLBLS", "1|U|WARRIOR=Might", "PARTY", "Alba")
    assert(addon.BlessLastOthers().Alba.players.Bort == "Kings", "a class message keeps the names")
end)

test("an older version only knows classes: I leave it what it would cast anyway", function()
    local addon = With("Zed")
    addon.GetDB().blessPlayers.Bort = "Blessing of Kings"        -- my warriors are mixed, so Zed cannot know I give Anna Might
    addon:OnBlessSync("FLBLS", "1|U|WARRIOR=Might", "PARTY", "Zed")
    assert(Casts("Anna") == nil and RowFor("Anna").coveredBy == "Zed", "Zed will bless every warrior")
    assert(Casts("Bort") == "/cast [@party2,help,nodead] Blessing of Kings")
    addon.GetDB().blessPlayers.Bort = nil                        -- the same for both warriors: Zed hears it and steps back
    addon.BlessingsRefresh()
    assert(Casts("Anna") == "/cast [@party1,help,nodead] Blessing of Might")
end)

test("by class, a row is another paladin's only when they cover everyone of that class", function()
    local addon = With("Alba")
    addon.GetDB().blessByPlayer = nil
    addon:OnBlessNames("FLBLSP", "1|Bort:Might", "PARTY", "Alba")
    local row
    for _, f in ipairs(made) do if f.class == "WARRIOR" and f.shown and not f.player then row = f end end
    assert(row and row.coveredBy == nil and row.attrs.macrotext1 == "/cast [@party1,help,nodead] Blessing of Might", tostring(row and row.attrs.macrotext1))
    addon:OnBlessNames("FLBLSP", "1|Anna:Might,Bort:Might", "PARTY", "Alba")
    assert(row.coveredBy == "Alba" and row.attrs.macrotext1 == nil)
end)

test("split works by player, taking what the others do not give each one", function()
    local addon = With("Alba")
    addon:OnBlessNames("FLBLSP", "1|Anna:Might,Bort:Kings", "PARTY", "Alba")
    local n = addon.BlessSplit()
    local db = addon.GetDB()
    assert(n and n > 0)
    assert(db.blessPlayers.Anna == "Blessing of Kings", tostring(db.blessPlayers.Anna))
    assert(db.blessPlayers.Bort == "Blessing of Might", tostring(db.blessPlayers.Bort))
    assert(db.blessPlayers.Alba == "none", "someone I give nothing stays that way")
    assert(db.blessings == nil, "class choices are left alone")
end)

test("a raid goes by class, and turning it off brings the class rows back", function()
    flHere = false; Party()
    local addon = Load()
    SlashCmdList.FOREVERLAZYBLESSINGS("players")
    IsInRaid = function() return true end
    assert(addon.BlessByPlayer() == false)
    IsInRaid = function() return false end
    SlashCmdList.FOREVERLAZYBLESSINGS("players")
    assert(addon.GetDB().blessByPlayer == nil and not RowFor("Anna"))
end)

test("Forever Lazy does not offer by player", function()
    local addon = Load()
    addon.blessPlayersOption = nil
    addon.GetDB().blessByPlayer = true
    assert(addon.BlessByPlayer() == false)
end)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
