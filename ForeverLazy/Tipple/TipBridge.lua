-- Tipple inside Forever Lazy: the glass tooltips and the lines Tipple adds, as the usual tooltips here.
-- One tick ("Tipple tooltips") turns the lot off, and the tooltips are what they were before.
-- The other files in this folder are Forever Lazy's own copies of Tipple's. This one stands where Tipple's settings did.
--   /lazy tooltips [on|off]     /lazy note <text>     /lazy notes
local ADDON, ns = ...
local L = ns.L
local addon = ns.addon

local tipple = {}
ns.tipple = tipple

local function DB() return addon.GetDB() end

function tipple.Print(msg) addon.Print(msg) end
function tipple.Loaded(name)
    local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    return loaded ~= nil and loaded(name) and true or false
end

function tipple.Master()
    local db = DB()
    return db ~= nil and db.tippleTips ~= false
end

-- the standalone Tipple with its override ticked dresses and fills the tooltips itself
local function StandaloneInCharge()
    local theirs = _G.TippleDB
    return tipple.Loaded("Tipple") and theirs and theirs.settings and theirs.settings.override == true or false
end

function tipple.Quiet() return not tipple.Master() or StandaloneInCharge() or (addon.Boxer and addon.Boxer("tipple")) or false end

-- what Tipple calls a setting -> what it is called in my settings
local KEYS = {
    look = "tipLook", edges = "tipEdges", tipSpec = "tipShowSpec", tipTalents = "tipTalents", factSources = "tipSources",
    factQuests = "tipQuests", sellPrice = "tipPrice", factRecipes = "tipRecipes", craftAlts = "tipCraftAlts", keepSell = "tipKeepSell",
}

-- everything starts on except other characters' recipes
function tipple.IsOn(key)
    local db = DB()
    if not (db and KEYS[key]) then return false end
    if key == "craftAlts" then return db[KEYS[key]] == true end
    return db[KEYS[key]] ~= false
end

function tipple.NoteStore()
    local db = DB()
    db.tipNotes = db.tipNotes or {}
    return db.tipNotes
end

local prev = addon.HandleExtraCommand
function addon:HandleExtraCommand(cmd, rest)
    local c = (cmd or ""):lower()
    if c == "tooltips" then
        local word = ((rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", ""))
        local db = DB()
        if word == "on" then db.tippleTips = nil
        elseif word == "off" then db.tippleTips = false
        elseif word == "" then if tipple.Master() then db.tippleTips = false else db.tippleTips = nil end end
        if tipple.ApplyLook then tipple.ApplyLook() end
        addon.Print(L("Tipple tooltips: ") .. (tipple.Master() and "on" or "off") .. L("  (/lazy tooltips on|off)"))
        if addon.RefreshOptions then addon.RefreshOptions() end
        return true
    end
    if c == "note" or c == "notes" then
        if tipple.Quiet() then addon.Print(L("notes are part of the Tipple tooltips, which are off: /lazy tooltips on")); return true end
        if tipple.HandleExtraCommand then tipple:HandleExtraCommand(c, rest) end
        return true
    end
    if prev then return prev(self, cmd, rest) end
end

local ev = CreateFrame("Frame")
pcall(ev.RegisterEvent, ev, "PLAYER_LOGIN")
ev:SetScript("OnEvent", function() if tipple.ApplyLook then tipple.ApplyLook() end end)

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["TipBridge.lua"] = true end end
