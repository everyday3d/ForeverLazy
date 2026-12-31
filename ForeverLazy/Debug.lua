-- "/<command> debug" (or "why"): the version, what stopped things and any errors from this addon, printed in chat.
-- The same file in all my addons; the original is ForeverLazy\Debug.lua.
local ADDON, ns = ...

local SLASH = {
    ForeverLazy = "FOREVERLAZY", ForeverLazyBlessings = "FOREVERLAZYBLESSINGS", Pallyative = "FOREVERLAZYBLESSINGS", ForeverLazyCompass = "FOREVERLAZYCOMPASS", TrueNorth = "FOREVERLAZYCOMPASS",
    Bagtastic = "BAGTASTIC", LazyRider = "LAZYRIDER", LazyShaman = "LAZYSHAMAN", PillboxUF = "PILLBOXUF", Tipple = "TIPPLE",
    BragBook = "BRAGBOOK", Cubbyhole = "CUBBYHOLE", Deepster = "DEEPSTER", Gabby = "GABBY", Skillbench = "SKILLBENCH", Heyo = "HEYO", GlassSkin = "GLASSSKIN", GlassThreat = "GLASSTHREAT",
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

--------------------------------------------------------------------------------
-- The What's new window. ONE window for all of my addons: every addon that is installed adds itself to the list on the left
-- (its logo and name), and the right side shows what changed in the one picked, older versions one click back.
-- The words of each addon come from its WhatsNew.lua (made from its CHANGELOG by tools\make_whatsnew.ps1).
-- Forever Lazy and Heyo add themselves too, and open this window for their own "what's new".
--------------------------------------------------------------------------------
local OWN_NEWS = { ForeverLazy = true, Heyo = true }       -- these tell about an update in their own way
local News = _G.LazyFamilyNews
if not News then News = { list = {}, order = {} }; _G.LazyFamilyNews = News end

if not News.Open then
    local C = { panel = { 0.055, 0.065, 0.11 }, edge = { 0.2, 0.26, 0.4 }, text = { 0.93, 0.95, 1 }, muted = { 0.6, 0.65, 0.78 },
                teal = { 0.2, 0.84, 0.75 }, gold = { 0.96, 0.78, 0.38 }, side = { 0.04, 0.05, 0.085 } }
    local function Tint(tex, c, a) tex:SetColorTexture(c[1], c[2], c[3], a or 1) end
    local function Words(fs, size, c)
        fs:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, "")
        fs:SetTextColor(c[1], c[2], c[3])
        return fs
    end
    local function Button(parent, label, w, main, fn)
        local b = CreateFrame("Button", nil, parent)
        b:SetSize(w, 28)
        b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetAllPoints(); if EverydayKit and EverydayKit.Soften then EverydayKit.Soften(b.bg) end Tint(b.bg, main and C.gold or { 0.12, 0.15, 0.24 }, 1)
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.12)
        b.text = Words(b:CreateFontString(nil, "OVERLAY"), 13, main and { 0.1, 0.1, 0.1 } or C.text)
        b.text:SetPoint("CENTER"); b.text:SetText(label)
        b:SetScript("OnClick", fn)
        return b
    end

    local win, selected, index = nil, nil, 1

    -- an addon adds itself: News.Register(name, { title =, logo =, data = { { version =, date =, changes = {} } }, new = true when just updated })
    function News.Register(name, spec)
        if not (name and spec and type(spec.data) == "table" and #spec.data > 0) then return end
        local meta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
        local e = News.list[name]
        if not e then News.order[#News.order + 1] = name; e = {}; News.list[name] = e end
        e.title = spec.title or (meta and meta(name, "Title")) or name
        e.logo = spec.logo or (meta and meta(name, "IconTexture"))
        e.data = spec.data
        if spec.new then e.new = true end
    end

    local function Sorted()
        local names = {}
        for _, n in ipairs(News.order) do names[#names + 1] = n end
        table.sort(names, function(x, y)
            local a, b = News.list[x], News.list[y]
            if (a.new and true or false) ~= (b.new and true or false) then return a.new and true or false end
            return a.title:lower() < b.title:lower()
        end)
        return names
    end

    local function Render()
        local e = selected and News.list[selected]
        if not (win and e) then return end
        local r = e.data[index]
        if not r then return end
        win.logo:SetTexture(e.logo or "Interface\\Icons\\INV_Misc_QuestionMark")
        win.title:SetText("What's new in " .. e.title)
        win.sub:SetText(#r.changes .. (#r.changes == 1 and " change" or " changes") .. (index == 1 and " in this release" or " in this version"))
        win.ver:SetText("v" .. r.version)
        win.latest:SetShown(index == 1)
        win.date:SetText(r.date or "")
        local lines = {}
        for _, c in ipairs(r.changes) do lines[#lines + 1] = "-  " .. c end
        win.body:SetText(table.concat(lines, "\n\n"))
        win.holder:SetHeight(math.max(10, (tonumber(win.body:GetStringHeight()) or 100) + 8))
        if win.scroll.SetVerticalScroll then win.scroll:SetVerticalScroll(0) end
        win.older:SetAlpha(index < #e.data and 1 or 0.4)
        win.newer:SetAlpha(index > 1 and 1 or 0.4)
        for _, row in ipairs(win.rows) do row.pick:SetShown(row.name == selected) end
    end

    local function Rows()
        local names = Sorted()
        for i, name in ipairs(names) do
            local e = News.list[name]
            local row = win.rows[i]
            if not row then
                row = CreateFrame("Button", nil, win)
                row:SetSize(168, 28)
                row:SetPoint("TOPLEFT", 6, -58 - (i - 1) * 29)
                row.pick = row:CreateTexture(nil, "BACKGROUND"); row.pick:SetAllPoints(); Tint(row.pick, C.teal, 0.2); row.pick:Hide()
                local hl = row:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.08)
                row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(20, 20); row.icon:SetPoint("LEFT", 6, 0)
                row.label = Words(row:CreateFontString(nil, "OVERLAY"), 12, C.text)
                row.label:SetPoint("LEFT", row.icon, "RIGHT", 7, 0); row.label:SetWidth(100); row.label:SetJustifyH("LEFT")
                row.tag = Words(row:CreateFontString(nil, "OVERLAY"), 10, C.teal)
                row.tag:SetPoint("RIGHT", -6, 0)
                win.rows[i] = row
            end
            row.name = name
            row.icon:SetTexture(e.logo or "Interface\\Icons\\INV_Misc_QuestionMark")
            row.label:SetText(e.title)
            row.tag:SetText(e.new and "NEW" or "")
            row:SetScript("OnClick", function() selected, index = name, 1; Render() end)
            row:Show()
        end
        for i = #names + 1, #win.rows do win.rows[i]:Hide() end
    end

    -- open the window on one addon (by name) or, with none given, on the first one that just updated
    function News.Open(name, idx)
        if not CreateFrame then return false end
        if not win then
            win = CreateFrame("Frame", "LazyFamily_WhatsNew", UIParent)
            win:SetSize(680, 470)
            win:SetPoint("CENTER", 0, 30)
            win:SetFrameStrata("FULLSCREEN_DIALOG")
            win:SetClampedToScreen(true)
            win:SetMovable(true); win:EnableMouse(true); win:RegisterForDrag("LeftButton")
            win:SetScript("OnDragStart", win.StartMoving); win:SetScript("OnDragStop", win.StopMovingOrSizing)
            win.rows = {}
            win.bg = win:CreateTexture(nil, "BACKGROUND"); win.bg:SetAllPoints(); Tint(win.bg, C.panel, 0.99)
            local side = win:CreateTexture(nil, "BORDER")
            side:SetPoint("TOPLEFT", 1, -1); side:SetPoint("BOTTOMLEFT", 1, 1); side:SetWidth(180); Tint(side, C.side, 1)
            for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
                local t = win:CreateTexture(nil, "BORDER"); t:SetPoint(e[1]); t:SetPoint(e[2])
                if e[3] then t:SetHeight(1) else t:SetWidth(1) end
                Tint(t, C.edge, 1)
            end
            local head = Words(win:CreateFontString(nil, "OVERLAY"), 13, C.muted)
            head:SetPoint("TOPLEFT", 16, -22); head:SetText("Your addons")
            local shout = Words(win:CreateFontString(nil, "OVERLAY"), 11, C.gold)
            shout:SetPoint("BOTTOMLEFT", 14, 16); shout:SetWidth(156); shout:SetJustifyH("LEFT")
            shout:SetText("Shout out to our guild\nLeave it to Cleaver")
            win.logo = win:CreateTexture(nil, "OVERLAY")
            win.logo:SetSize(46, 46); win.logo:SetPoint("TOPLEFT", 200, -16)
            win.title = Words(win:CreateFontString(nil, "OVERLAY"), 20, C.text)
            win.title:SetPoint("TOPLEFT", win.logo, "TOPRIGHT", 14, -2)
            win.sub = Words(win:CreateFontString(nil, "OVERLAY"), 13, C.teal)
            win.sub:SetPoint("TOPLEFT", win.logo, "BOTTOMRIGHT", 14, 12)
            local close = Button(win, "x", 26, false, function() win:Hide() end)
            close:SetPoint("TOPRIGHT", -12, -12)
            local line = win:CreateTexture(nil, "BORDER")
            line:SetPoint("TOPLEFT", 192, -76); line:SetPoint("TOPRIGHT", -18, -76); line:SetHeight(1); Tint(line, C.edge, 1)
            win.ver = Words(win:CreateFontString(nil, "OVERLAY"), 17, C.text)
            win.ver:SetPoint("TOPLEFT", 200, -90)
            win.latest = CreateFrame("Frame", nil, win)
            win.latest:SetSize(54, 20); win.latest:SetPoint("LEFT", win.ver, "RIGHT", 12, 0)
            win.latest.bg = win.latest:CreateTexture(nil, "BACKGROUND"); win.latest.bg:SetAllPoints(); Tint(win.latest.bg, C.teal, 0.22)
            local lt = Words(win.latest:CreateFontString(nil, "OVERLAY"), 11, C.teal); lt:SetPoint("CENTER"); lt:SetText("Latest")
            win.date = Words(win:CreateFontString(nil, "OVERLAY"), 12, C.muted)
            win.date:SetPoint("TOPRIGHT", -24, -94)
            win.scroll = CreateFrame("ScrollFrame", nil, win, "UIPanelScrollFrameTemplate")
            win.scroll:SetPoint("TOPLEFT", 196, -122); win.scroll:SetPoint("BOTTOMRIGHT", -36, 66)
            win.holder = CreateFrame("Frame", nil, win.scroll)
            win.holder:SetSize(420, 100)
            win.scroll:SetScrollChild(win.holder)
            win.body = Words(win.holder:CreateFontString(nil, "OVERLAY"), 13, C.text)
            win.body:SetPoint("TOPLEFT", 4, -2); win.body:SetWidth(412); win.body:SetJustifyH("LEFT")
            local line2 = win:CreateTexture(nil, "BORDER")
            line2:SetPoint("BOTTOMLEFT", 192, 58); line2:SetPoint("BOTTOMRIGHT", -18, 58); line2:SetHeight(1); Tint(line2, C.edge, 1)
            win.older = Button(win, "< Older", 90, false, function()
                local e = News.list[selected]
                if e and index < #e.data then index = index + 1; Render() end
            end)
            win.older:SetPoint("BOTTOMLEFT", 198, 18)
            win.newer = Button(win, "Newer >", 90, false, function()
                if index > 1 then index = index - 1; Render() end
            end)
            win.newer:SetPoint("LEFT", win.older, "RIGHT", 8, 0)
            local done = Button(win, "Done", 100, true, function() win:Hide() end)
            done:SetPoint("BOTTOMRIGHT", -18, 18)
            if UISpecialFrames then table.insert(UISpecialFrames, "LazyFamily_WhatsNew") end
        end
        local names = Sorted()
        if #names == 0 then return false end
        if not (name and News.list[name]) then name = names[1] end
        selected = name
        local e = News.list[name]
        index = math.min(math.max(tonumber(idx) or 1, 1), #e.data)
        Rows()
        Render()
        win:Show()
        return true
    end

    -- one window a session, for whichever addons were just updated (the first to ask sets the timer)
    function News.Announce()
        if News.timer then return end
        News.timer = true
        local function Go()
            for _, name in ipairs(Sorted()) do
                if News.list[name].new then News.Open(name, 1); return end
            end
        end
        if C_Timer and C_Timer.After then C_Timer.After(6, Go) else Go() end
    end
end
if ns then ns.ShowWhatsNew = function(idx) return News.Open(ADDON, idx) end end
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
    -- with the words in a WhatsNew.lua, the one shared window tells about it (all updated addons in the same window)
    if not OWN_NEWS[ADDON] and ns.NewsData and ns.NewsData[1] and ns.NewsData[1].version == version then
        News.Register(ADDON, { data = ns.NewsData, new = true })
        News.Announce()
        return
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
    -- every addon that has its words in the list, updated or not, so "what's new" can show any of them
    if ADDON == "Heyo" then News.Register(ADDON, { data = ns.WhatsNew })
    elseif not OWN_NEWS[ADDON] then News.Register(ADDON, { data = ns.NewsData }) end
    WhatsNew()
    local key = SLASH[ADDON]
    local old = key and SlashCmdList and SlashCmdList[key]
    if not old then return end
    SlashCmdList[key] = function(msg, ...)
        local word = tostring(msg or ""):lower():match("^%s*(.-)%s*$")
        -- Forever Lazy's "why" is already the plan's own; some of the others had a "debug" of their own, which still runs
        if (word == "new" or word == "whatsnew") and not OWN_NEWS[ADDON] and News.list[ADDON] and News.Open(ADDON, 1) then return end
        if word == "debug" or (word == "why" and ADDON ~= "ForeverLazy") then
            Report()
            if word == "debug" and OWN_DEBUG[ADDON] then return old(msg, ...) end
            return
        end
        return old(msg, ...)
    end
end)