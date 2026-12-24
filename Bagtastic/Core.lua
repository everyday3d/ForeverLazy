-- Bagtastic: what the shared files stand on (settings, printing, /bt).
-- BagWindow, BankSlots, Inventory, LootTools, Protect and Report are shared with Forever Lazy and expect ns.addon and ns.L.
-- With Forever Lazy installed, its own bags are in charge and this addon stays quiet.
local ADDON, ns = ...

local addon = {}
ns.addon = addon

-- this client keeps the item functions in C_Item only: bring the old names back, or the shared files call nothing
if C_Item then
    if not GetItemInfo and C_Item.GetItemInfo then GetItemInfo = C_Item.GetItemInfo end
    if not GetItemCount and C_Item.GetItemCount then GetItemCount = C_Item.GetItemCount end
    if not GetItemIcon and C_Item.GetItemIconByID then GetItemIcon = C_Item.GetItemIconByID end
end

-- the shared files talk about Forever Lazy and its command: say mine instead
local SWAPS = {
    { "/lazy bags", "/bt" },
    { "/lazy ", "/bt " },
    { "Forever Lazy", "Bagtastic" },
}
function addon.Reword(s)
    if type(s) ~= "string" then return s end
    for _, swap in ipairs(SWAPS) do
        local from, to = swap[1], swap[2]
        local at = s:find(from, 1, true)
        while at do
            s = s:sub(1, at - 1) .. to .. s:sub(at + #from)
            at = s:find(from, at + #to, true)
        end
    end
    return s
end
ns.L = addon.Reword

local function Say(line)
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage(line) else print(line) end
end
function addon.Print(msg) Say("|cffd9a441Bagtastic:|r " .. addon.Reword(tostring(msg))) end

local function Loaded(name)
    local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    return loaded ~= nil and loaded(name) and true or false
end
function addon.ForeverLazyHere() return Loaded("ForeverLazy") end
-- decided now, before the shared files run: they do nothing at all when this is set (Forever Lazy loads first, see the .toc)
addon.oldHere = Loaded("LazyBags")           -- the old LazyBags still installed: only one of us can have the bags
addon.bagsQuiet = (addon.ForeverLazyHere() or addon.oldHere) or nil

local db
function addon.InitDB()
    -- renamed from LazyBags: take over its saved settings and what each character carries, once
    BagtasticDB = BagtasticDB or LazyBagsDB or {}
    BagtasticDB.settings = BagtasticDB.settings or {}
    db = BagtasticDB.settings
    if not db.setUp then
        db.setUp = true
        if not Loaded("Bagnon") then db.bagsReplace = true end       -- installing a bag addon is asking for the bag window
        db.bagsNewGlow = true
    end
    -- faster auto loot is part of Bagtastic: it goes on once, for everyone, and after that it is theirs to untick
    if not db.fastLootSet then
        db.fastLootSet = true
        if db.fastLoot == nil then db.fastLoot = true end
    end
    return db
end
function addon.GetDB() return db end
function addon.GetRoot() if db then return BagtasticDB end end       -- what each character carries is kept here, for the whole account

local QUIET = "Forever Lazy is installed, so its own bags are in charge (/lazy bags). Bagtastic is staying out of the way."
local OLD = "LazyBags is still installed, and it is now Bagtastic. Remove the LazyBags folder from your AddOns folder (your settings come with you), then /reload."
local HELP = "/bt opens your bags. Also: /bt replace on|off, cols <n>, scale <n>, reset, cat, has <item>, keep <item>, sellgray on|off, toss, fastloot on|off, bankslots, version, options"
local WINDOW = { replace = true, cols = true, scale = true, reset = true, debug = true, cat = true }
local PASSED_ON = { has = true, inventory = true, keep = true, sellgray = true, sellgrey = true, toss = true, fastloot = true, bankslots = true, version = true, arrow = true }

local function Command(msg)
    -- not through Reword: this one really does mean Forever Lazy's command
    if addon.bagsQuiet then Say("|cffd9a441Bagtastic:|r " .. (addon.oldHere and OLD or QUIET)); return end
    if not db then addon.InitDB() end
    msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local cmd, rest = msg:match("^(%S*)%s*(.*)$")
    cmd = cmd:lower()
    if cmd == "" then
        addon:HandleExtraCommand("bags", "")
    elseif WINDOW[cmd] then
        addon:HandleExtraCommand("bags", msg)
    elseif PASSED_ON[cmd] then
        addon:HandleExtraCommand(cmd, rest)
    elseif (cmd == "options" or cmd == "settings") and addon.OpenOptions then
        addon.OpenOptions()
    else
        addon.Print(HELP)
    end
    addon.RefreshOptions()
end
addon.Command = Command
function addon.RefreshOptions() if addon.OptionsRefresh then addon.OptionsRefresh() end end

SLASH_BAGTASTIC1 = "/bt"
SLASH_BAGTASTIC2 = "/bagtastic"
if SlashCmdList then SlashCmdList["BAGTASTIC"] = Command end

local events = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN" }) do pcall(events.RegisterEvent, events, e) end
events:SetScript("OnEvent", function(_, event, arg)
    if event == "ADDON_LOADED" then
        if arg == ADDON then addon.InitDB() end
        return
    end
    local settings = db or addon.InitDB()
    if addon.bagsQuiet and not settings.toldQuiet then
        settings.toldQuiet = true
        Say("|cffd9a441Bagtastic:|r " .. (addon.oldHere and OLD or QUIET))
    end
end)
