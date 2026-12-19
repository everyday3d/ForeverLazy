-- Bagtastic on its own, and staying quiet beside Forever Lazy (no game needed): lua tests/bagtastic.lua
local FILES = { "Core.lua", "Report.lua", "Inventory.lua", "Protect.lua", "LootTools.lua", "BagWindow.lua", "BankSlots.lua", "Version.lua", "Options.lua" }
local FOLDER = { ["Core.lua"] = "Bagtastic", ["Options.lua"] = "Bagtastic", ["Version.lua"] = "Bagtastic" }          -- the rest are the originals

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n      " .. tostring(err)) end
end

local function Load(withForeverLazy, withBagnon, oldSave, oldInstalled)
    local frames, said = {}, {}
    _G.BagtasticDB, _G.LazyBagsDB, _G.SlashCmdList, _G.UISpecialFrames = nil, oldSave, {}, {}
    _G.CreateFrame = function()
        local f = setmetatable({ scripts = {} }, { __index = function() return function() end end })
        f.SetScript = function(self, n, fn) self.scripts[n] = fn end
        frames[#frames + 1] = f
        return f
    end
    _G.C_Timer = { After = function() end }
    _G.UIParent = {}
    _G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) said[#said + 1] = m end }
    _G.C_AddOns = { IsAddOnLoaded = function(n) return (n == "ForeverLazy" and withForeverLazy) or (n == "Bagnon" and withBagnon) or (n == "LazyBags" and oldInstalled) or false end }
    _G.GetCVar, _G.SetCVar = function() return "1" end, function() end
    _G.InCombatLockdown = function() return false end
    _G.ToggleAllBags = function() return "the game's" end
    _G.hooksecurefunc = function(name, hook)
        local o = _G[name]
        _G[name] = function(...) local r = o(...); hook(...); return r end
    end
    _G.gameToggle = _G.ToggleAllBags
    local ns = {}
    for _, file in ipairs(FILES) do
        assert(loadfile((FOLDER[file] or "ForeverLazy") .. "/" .. file))("Bagtastic", ns)
    end
    local function fire(e, arg)
        for _, f in ipairs(frames) do if f.scripts.OnEvent then pcall(f.scripts.OnEvent, f, e, arg) end end
    end
    fire("ADDON_LOADED", "Bagtastic")
    fire("PLAYER_LOGIN")
    local function heard(text) for _, m in ipairs(said) do if m:find(text, 1, true) then return true end end return false end
    return ns.addon, heard, fire, frames
end

test("on its own it takes the bag keys, and its commands speak of /bt", function()
    local addon, heard = Load(false)
    assert(addon.BagSyncWrappers and addon.ToggleBags, "the bag window loaded")
    assert(addon.GetDB().bagsReplace == true and addon.GetRoot() == BagtasticDB)
    assert(ToggleAllBags ~= gameToggle and ToggleAllBags() == "the game's", "hooked: the game's own function still runs and stays the game's")
    SlashCmdList.BAGTASTIC("sellgray on")
    assert(addon.GetDB().sellGray == true and heard("/bt sellgray") and not heard("/lazy"))
    SlashCmdList.BAGTASTIC("replace off")
    assert(ToggleAllBags() == "the game's")
    SlashCmdList.BAGTASTIC("keep Linen Cloth")
    assert(addon.IsKeptItem("linen cloth"))
    SlashCmdList.BAGTASTIC("nonsense")
    assert(heard("/bt opens your bags"))
end)

test("coming from LazyBags: its saved settings come along", function()
    local addon = Load(false, false, { settings = { setUp = true, cols = 9 }, chars = { Bob = true } })
    assert(addon.GetDB().cols == 9 and addon.GetRoot().chars.Bob, "old settings and characters kept")
end)

test("with the old LazyBags still installed it waits and says what to do", function()
    local addon, heard = Load(false, false, nil, true)
    assert(addon.bagsQuiet == true)
    SlashCmdList.BAGTASTIC("")
    assert(heard("Remove the LazyBags folder"))
end)
test("faster auto loot is on to start with, an older install gets it once, and unticking it sticks", function()
    local addon = Load(false)
    assert(addon.GetDB().fastLoot == true, "on in a new install")
    SlashCmdList.BAGTASTIC("fastloot off")
    assert(addon.GetDB().fastLoot == nil)
    addon.InitDB()
    assert(addon.GetDB().fastLoot == nil, "a later login must not turn it back on")
    local db = addon.GetDB()
    db.fastLootSet, db.fastLoot = nil, nil          -- how an install from before this looks
    addon.InitDB()
    assert(addon.GetDB().fastLoot == true, "an older install gets it once")
    addon.GetDB().fastLoot = nil
    addon.InitDB()
    assert(addon.GetDB().fastLoot == nil, "and then it is theirs")
end)
test("a newer version heard from someone turns the arrow on; junk, older and hidden ones do not", function()
    _G.C_AddOns = nil
    _G.GetTime = function() return 1000 end
    local sent = {}
    _G.C_ChatInfo = { RegisterAddonMessagePrefix = function() end, SendAddonMessage = function(_, v, c) sent[#sent + 1] = v .. " " .. c end }
    local addon, _, _, frames = Load(false)
    _G.C_AddOns.GetAddOnMetadata = function() return "0.2.0" end
    local function hear(msg, channel)
        for _, f in ipairs(frames) do if f.scripts.OnEvent then pcall(f.scripts.OnEvent, f, "CHAT_MSG_ADDON", "BAGTASTICVER", msg, channel or "GUILD") end end
    end
    hear("banana"); hear("0.2.0")
    assert(addon.newerVersion == nil and #sent == 0)
    hear("0.1.0")
    assert(addon.newerVersion == nil and sent[1] == "0.2.0 GUILD", "someone behind is told")
    local secret = "0.9.0"
    _G.issecretvalue = function(v) return v == secret end
    hear(secret)
    assert(addon.newerVersion == nil)
    _G.issecretvalue = nil
    hear("0.10.0"); hear("0.3.0")
    assert(addon.newerVersion == "0.10.0")
    local made = 0
    local window = {}
    local real = _G.CreateFrame
    _G.CreateFrame = function(...) made = made + 1; return real(...) end
    local thing = setmetatable({}, { __index = function() return function() return setmetatable({}, { __index = function() return function() end end }) end end })
    _G.CreateFrame = function() made = made + 1; return thing end
    addon.DecorateBagWindow(window)
    assert(window.lbUpdate and made == 1)
    _G.CreateFrame, _G.C_ChatInfo = real, nil
end)

test("with Bagnon installed the bag keys are left alone", function()
    local addon = Load(false, true)
    assert(addon.GetDB().bagsReplace == nil and ToggleAllBags() == "the game's")
end)

test("beside Forever Lazy it does nothing but say so", function()
    local addon, heard = Load(true)
    assert(addon.ToggleBags == nil and addon.BagSyncWrappers == nil and addon.HandleExtraCommand == nil)
    assert(ToggleAllBags() == "the game's" and heard("its own bags are in charge (/lazy bags)"))
    SlashCmdList.BAGTASTIC("toss")
end)

print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end
