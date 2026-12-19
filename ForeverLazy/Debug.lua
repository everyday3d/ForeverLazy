-- "/<command> debug" (or "why"): the version, what stopped things and any errors from this addon, printed in chat.
-- The same file in all my addons; the original is ForeverLazy\Debug.lua.
local ADDON, ns = ...

local SLASH = {
    ForeverLazy = "FOREVERLAZY", ForeverLazyBlessings = "FOREVERLAZYBLESSINGS", Pallyative = "FOREVERLAZYBLESSINGS", ForeverLazyCompass = "FOREVERLAZYCOMPASS", TrueNorth = "FOREVERLAZYCOMPASS",
    Bagtastic = "BAGTASTIC", LazyRider = "LAZYRIDER", LazyShaman = "LAZYSHAMAN", PillboxUF = "PILLBOXUF", Tipple = "TIPPLE",
    BragBook = "BRAGBOOK", Cubbyhole = "CUBBYHOLE", Deepster = "DEEPSTER", Skillbench = "SKILLBENCH", Heyo = "HEYO",
}

local OWN_DEBUG = { ForeverLazyBlessings = true, Pallyative = true, ForeverLazyCompass = true, TrueNorth = true, Bagtastic = true, Deepster = true, Skillbench = true }

local errors = {}
local function Note(text)
    for _, e in ipairs(errors) do
        if e.text == text then e.times = e.times + 1; return end
    end
    errors[#errors + 1] = { text = text, times = 1 }
    if #errors > 8 then table.remove(errors, 1) end
end

-- errors that name this addon's folder are kept; every error still goes on to the usual handler
if geterrorhandler and seterrorhandler then
    local before = geterrorhandler()
    seterrorhandler(function(msg, ...)
        local text = tostring(msg)
        if text:find("AddOns[/\\]" .. ADDON .. "[/\\]") then Note(text) end
        if before then return before(msg, ...) end
    end)
end

local function Say(line)
    line = "|cff33d6c0" .. ADDON .. " debug:|r " .. line
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage(line) else print(line) end
end

local function Report()
    local meta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local game, build = "?", "?"
    if GetBuildInfo then game, build = GetBuildInfo() end
    Say("version " .. tostring(meta and meta(ADDON, "Version") or "?") .. ", game " .. tostring(game) .. " (" .. tostring(build) .. ")")
    local why = ns.addon and ns.addon.RideWhy
    if why then
        local ok, lines = pcall(why)
        if ok then for _, line in ipairs(lines) do Say(line) end else Say("the riding report failed: " .. tostring(lines)) end
    end
    if #errors == 0 then Say("no errors from this addon since you logged in") end
    for _, e in ipairs(errors) do Say("error (x" .. e.times .. "): " .. e.text) end
end

-- After an update, what changed, in chat, once. The words are the "X-Whats-New" line of the .toc:
-- "version | one thing | another". A line left over from an older version says nothing.
local function WhatsNew()
    local meta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    if not meta then return end
    local version, news = meta(ADDON, "Version"), meta(ADDON, "X-Whats-New")
    if not (version and news) then return end
    local items = {}
    for item in (news .. " | "):gmatch("(.-) | ") do items[#items + 1] = item end
    if table.remove(items, 1) ~= version then return end
    local key = ADDON .. "Seen"                  -- a saved variable named in the .toc
    if _G[key] == version then return end
    _G[key] = version
    local head = "|cff33d6c0" .. (meta(ADDON, "Title") or ADDON) .. " v" .. version .. " - What's new|r - "
    local function Tell()
        for _, item in ipairs(items) do
            if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage(head .. item) else print(head .. item) end
        end
    end
    -- after the login chatter, so it is not scrolled straight off
    if C_Timer and C_Timer.After then C_Timer.After(6, Tell) else Tell() end
end

local events = CreateFrame("Frame")
pcall(events.RegisterEvent, events, "PLAYER_LOGIN")
pcall(events.RegisterEvent, events, "ADDON_ACTION_BLOCKED")
pcall(events.RegisterEvent, events, "ADDON_ACTION_FORBIDDEN")
events:SetScript("OnEvent", function(_, event, who, what)
    if event ~= "PLAYER_LOGIN" then
        if who == ADDON then Note("the game blocked " .. tostring(what)) end
        return
    end
    WhatsNew()
    local key = SLASH[ADDON]
    local old = key and SlashCmdList and SlashCmdList[key]
    if not old then return end
    SlashCmdList[key] = function(msg, ...)
        local word = tostring(msg or ""):lower():match("^%s*(.-)%s*$")
        -- Forever Lazy's "why" is already the plan's own; some of the others had a "debug" of their own, which still runs
        if word == "debug" or (word == "why" and ADDON ~= "ForeverLazy") then
            Report()
            if word == "debug" and OWN_DEBUG[ADDON] then return old(msg, ...) end
            return
        end
        return old(msg, ...)
    end
end)