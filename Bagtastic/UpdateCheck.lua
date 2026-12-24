-- Which version is running, and whether a newer one is out, for the options page of each of our addons.
-- An addon cannot ask CurseForge anything, so it learns of a newer version from other players who have one: only the addon's
-- name and version number travel, as a hidden message to my group, and to my guild once after logging in.
-- Forever Lazy and Bagtastic have their own version note (Version.lua) and only borrow the lines for the options.
--   addon.UpdateNow()                      running version, newer version or nil, who has it
--   addon.UpdateLines()                    two lines of words for the options
--   addon.UpdateRow(parent, x, y, width)   the two lines drawn on an options page; returns the height they take
local ADDON, ns = ...
local addon = ns.addon or ns          -- (Pillbox UF has no ns.addon: its functions sit on ns)

local function Meta(key)
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    return get and get(ADDON, key) or nil
end
local function Running() return Meta("Version") or "?" end

-- 1 when a is newer than b, -1 when older, 0 when the same
local function Compare(a, b)
    local pa, pb = {}, {}
    for n in tostring(a):gmatch("%d+") do pa[#pa + 1] = tonumber(n) end
    for n in tostring(b):gmatch("%d+") do pb[#pb + 1] = tonumber(n) end
    for i = 1, math.max(#pa, #pb) do
        local x, y = pa[i] or 0, pb[i] or 0
        if x ~= y then return x > y and 1 or -1 end
    end
    return 0
end
addon.UpdateCompare = Compare

local builtIn = addon.loaded and addon.loaded["Version.lua"]        -- Forever Lazy and Bagtastic keep their own
local newer, from = nil, nil

function addon.UpdateNow()
    if builtIn or addon.newerVersion then return Running(), addon.newerVersion, addon.newerFrom end
    return Running(), newer, from
end

local WHERE = {
    ForeverLazy = "curseforge.com/wow/addons/foreverlazy",
    TrueNorth = "curseforge.com/wow/addons/truenorth",
    Pallyative = "curseforge.com/wow/addons/pallyative",
}

function addon.UpdateLines()
    local running, other, who = addon.UpdateNow()
    local title = Meta("Title") or ADDON
    local first = string.format("%s %s is running.", title, tostring(running))
    local second
    if other then
        second = string.format("|cff6fd98aUpdate available: %s|r%s. Get it on CurseForge or in the CurseForge app, then fully restart the game.",
            tostring(other), who and (" (" .. tostring(who) .. " has it)") or "")
    else
        second = "No newer version seen. Players in your group or guild who run a newer one tell you here, because an addon cannot look it up online."
    end
    return first, second, WHERE[ADDON]
end

-- the same in one short line, for a crowded window
function addon.UpdateShort()
    local running, other, who = addon.UpdateNow()
    local title = Meta("Title") or ADDON
    if other then
        return string.format("%s %s is running. |cff6fd98aUpdate available: %s|r%s", title, tostring(running), tostring(other), who and (" (" .. tostring(who) .. " has it)") or "")
    end
    return string.format("%s %s is running. No newer version seen.", title, tostring(running))
end

local rows = {}
local function RefreshRows()
    for _, r in ipairs(rows) do
        local a, b = addon.UpdateLines()
        r.first:SetText(a); r.second:SetText(b)
    end
    if addon.UpdateOnChange then pcall(addon.UpdateOnChange) end
end
addon.UpdateRowsRefresh = RefreshRows

function addon.UpdateRow(parent, x, y, width)
    local first = parent:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    first:SetPoint("TOPLEFT", x or 16, y or 0)
    first:SetJustifyH("LEFT")
    local second = parent:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    second:SetPoint("TOPLEFT", first, "BOTTOMLEFT", 0, -4)
    second:SetWidth(width or 420)
    second:SetJustifyH("LEFT")
    rows[#rows + 1] = { first = first, second = second }
    RefreshRows()
    if parent.HookScript then parent:HookScript("OnShow", RefreshRows) end
    return 52
end

-- the rest is only for addons without a version note of their own
if builtIn then
    do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["UpdateCheck.lua"] = true end end
    return
end

local PREFIX = "FLUPD"
if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
elseif RegisterAddonMessagePrefix then pcall(RegisterAddonMessagePrefix, PREFIX) end

local function Send(channel)
    local msg = ADDON .. "=" .. Running()
    if C_ChatInfo and C_ChatInfo.SendAddonMessage then pcall(C_ChatInfo.SendAddonMessage, PREFIX, msg, channel)
    elseif SendAddonMessage then pcall(SendAddonMessage, PREFIX, msg, channel) end
end

local told = {}
local function Heard(message, sender)
    local name, version = tostring(message or ""):match("^([%w_]+)=([%d%.]+)$")
    if name ~= ADDON or not version or #version > 20 then return end
    local who = (sender or "?"):match("^([^%-]+)") or sender
    if who == UnitName("player") then return end
    if Compare(version, Running()) > 0 and (not newer or Compare(version, newer) > 0) then
        newer, from = version, who
        RefreshRows()
        if not told[version] then
            told[version] = true
            local title = Meta("Title") or ADDON
            local say = addon.Print or print
            say(string.format("%s runs a newer %s (%s, you have %s). Update it on CurseForge or in the CurseForge app.", who, title, version, Running()))
        end
    end
end

local pending
local function Announce()
    pending = false
    local channel = (IsInRaid and IsInRaid() and "RAID") or (IsInGroup and IsInGroup() and "PARTY")
    if channel then Send(channel) end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "CHAT_MSG_ADDON", "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD" }) do pcall(ev.RegisterEvent, ev, e) end
local loggedIn = false
ev:SetScript("OnEvent", function(self, event, prefix, message, channel, sender)
    if event == "CHAT_MSG_ADDON" then
        if prefix == PREFIX then Heard(message, sender) end
    elseif event == "GROUP_ROSTER_UPDATE" then
        if pending or not C_Timer then return end
        pending = true
        C_Timer.After(8, Announce)
    elseif event == "PLAYER_ENTERING_WORLD" then
        if loggedIn or not C_Timer then return end
        loggedIn = true
        C_Timer.After(15, function()
            if IsInGuild and IsInGuild() then Send("GUILD") end
            Announce()
        end)
    end
end)

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["UpdateCheck.lua"] = true end end
