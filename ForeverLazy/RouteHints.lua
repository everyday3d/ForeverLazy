-- Follow the levelling route (off until you turn it on). With it on, the arrow follows a 1-60 route's order of quests instead of
-- the plan's own XP-weighted order: pick up this quest, do it, hand it in, then the next one the route says.
--   /lazy route on|off   switch it on or off         /lazy route   show or hide the little panel
--   /lazy route list     the next pick-ups in chat   /lazy route skips   quests in your log that the route leaves out
-- The route is PoleStar's 1-60 guide (GPL-3.0, as converted for OpenXP 2.0): only the ORDER of its quests is used (data/Route.lua).
-- It finds how far along the route you are (the furthest route quest you have done or are doing), then takes the first step
-- you can do: pick up a quest (race, class, level and the quests before it all fit), finish one you are on, hand one in.
local ADDON, ns = ...
local L = ns.L
local addon = ns.addon
local data = ns.data
local Print = addon.Print

local function DB() return addon.GetDB() end
local function On() local d = DB(); return d and d.routeHints == true end

local BEHIND, AHEAD = 30, 80          -- how far back (missed ones) and ahead in the route to look
local SHOW = 3                        -- how many to offer at once

--------------------------------------------------------------------------------
-- The route (pure logic: tests/route.lua)
--------------------------------------------------------------------------------
local function Norm(s) return (tostring(s or ""):lower():gsub("[%s_%-]", "")) end

-- the steps of the route for this faction, race and class, in order: { kind = "a"|"t", id =, class = "warlock" or nil, optional = bool }
function addon.RouteSteps(route, faction, raceToken, raceName)
    local out = {}
    local fac, tok, nam = Norm(faction), Norm(raceToken), Norm(raceName)
    for _, g in ipairs((route and route[faction]) or {}) do
        local only = Norm(g.only)
        local mine = only == "" or only == fac or only == tok or only == nam
        if not mine and only:find("skyborne", 1, true) and (tok:find("skyborne", 1, true) or nam:find("skyborne", 1, true)) then mine = true end
        if mine then
            for token in tostring(g.steps or ""):gmatch("%S+") do
                local kind, id = token:match("^(%a)(%d+)")
                if kind == "a" or kind == "t" then
                    out[#out + 1] = { kind = kind, id = tonumber(id), class = (token:match("!(%a+)") or ""):lower(), optional = token:find("?", 1, true) ~= nil, guide = g.name }
                end
            end
        end
    end
    return out
end

-- ctx: { done(id), inLog(id), available(id) (my race, class, level and the quests before it), class = "warlock" }
-- returns the next quests to pick up (ids, at most max) and how far along the route I am (a step number)
function addon.RouteNextPickups(steps, ctx, max)
    local function Mine(s) return s.class == "" or s.class == ctx.class end
    local progress = 0
    for i, s in ipairs(steps) do
        if s.kind == "a" and Mine(s) and (ctx.done(s.id) or ctx.inLog(s.id)) then progress = i end
    end
    local out, seen = {}, {}
    for i = math.max(1, progress - BEHIND), math.min(#steps, progress + AHEAD) do
        local s = steps[i]
        if s.kind == "a" and not s.optional and Mine(s) and not seen[s.id] and not ctx.done(s.id) and not ctx.inLog(s.id) and ctx.available(s.id) then
            seen[s.id] = true
            out[#out + 1] = s.id
            if #out >= (max or SHOW) then break end
        end
    end
    return out, progress
end

-- the step to do now: { act = "pickup"|"objectives"|"turnin", id = quest, index = step number } or nil
--   ctx adds: complete(id) (a quest in my log that is finished)
function addon.RouteCurrentStep(steps, ctx)
    local function Mine(s) return s.class == "" or s.class == ctx.class end
    local progress = 0
    for i, s in ipairs(steps) do
        if s.kind == "a" and Mine(s) and (ctx.done(s.id) or ctx.inLog(s.id)) then progress = i end
    end
    for i = math.max(1, progress - BEHIND), math.min(#steps, progress + AHEAD) do
        local s = steps[i]
        if Mine(s) then
            if s.kind == "a" then
                if not s.optional and not ctx.done(s.id) and not ctx.inLog(s.id) and ctx.available(s.id) then return { act = "pickup", id = s.id, index = i } end
            elseif ctx.inLog(s.id) and not ctx.done(s.id) then
                return { act = (ctx.complete and ctx.complete(s.id)) and "turnin" or "objectives", id = s.id, index = i }
            end
        end
    end
    return nil
end

-- quests in my log that no step of the route mentions
function addon.RouteSkips(steps, logIds)
    local inRoute = {}
    for _, s in ipairs(steps) do inRoute[s.id] = true end
    local out = {}
    for _, id in ipairs(logIds) do if not inRoute[id] then out[#out + 1] = id end end
    return out
end

-- The guides of the route, in order: { name, zone, lo, hi, first, last, count } (first and last are step numbers)
function addon.RouteGuides(steps)
    local list, byName = {}, {}
    for i, s in ipairs(steps) do
        local name = s.guide or "?"
        local g = byName[name]
        if not g then
            local lo, hi, zone = name:match("^(%d+)%-(%d+)%s+(.+)$")
            g = { name = name, zone = zone or name, lo = tonumber(lo), hi = tonumber(hi), first = i, last = i, count = 0 }
            byName[name] = g
            list[#list + 1] = g
        end
        g.last = i
        g.count = g.count + 1
    end
    return list
end

-- Where I am in the guides: { guides, cur = the guide I am in, done, total, complete, outlevelled, next }.
-- at: the step number I am at. ctx as for RouteCurrentStep, with level.
function addon.RouteGuideState(steps, ctx, at)
    local guides = addon.RouteGuides(steps)
    if #guides == 0 then return nil end
    local cur = 1
    for i, g in ipairs(guides) do if at and at >= g.first and at <= g.last then cur = i end end
    local g = guides[cur]
    local done, total, remaining = 0, 0, 0
    for i = g.first, g.last do
        local s = steps[i]
        if (s.class == "" or s.class == ctx.class) and not s.optional then
            total = total + 1
            if s.kind == "a" then
                if ctx.done(s.id) or ctx.inLog(s.id) then done = done + 1
                elseif ctx.available(s.id) then remaining = remaining + 1 end
            elseif ctx.done(s.id) then
                done = done + 1
            elseif ctx.inLog(s.id) then
                remaining = remaining + 1
            end
        end
    end
    local nextGuide = guides[cur + 1]
    local level = ctx.level or 0
    local complete = total > 0 and remaining == 0 and done > 0 and (done * 10 >= total * 6 or (g.hi ~= nil and level > g.hi))
    return { guides = guides, cur = cur, guide = g, done = done, total = total, complete = complete,
             outlevelled = nextGuide ~= nil and g.hi ~= nil and level > g.hi, next = nextGuide }
end
--------------------------------------------------------------------------------
-- Reading my character and my quests
--------------------------------------------------------------------------------
local function Field(kind, id, name)
    local ok, v = pcall(data.Field, kind, id, name)
    if ok then return v end
end

local function Mask(mask, n)
    mask = tonumber(mask)
    if not mask or mask == 0 or not n then return true end
    return math.floor(mask / 2 ^ (n - 1)) % 2 == 1
end

local cache = {}
local function Context()
    local raceName, raceToken, raceId = UnitRace("player")
    local _, classToken, classId = UnitClass("player")
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    local level = UnitLevel("player") or 1
    local function Done(id) return addon.QuestCompleted and addon.QuestCompleted(id) or false end
    local function Available(id)
        if Field("quests", id, "name") == nil then return false end                               -- not in our data: not offered
        if not (Mask(Field("quests", id, "requiredRaces"), raceId) and Mask(Field("quests", id, "requiredClasses"), classId)) then return false end
        if (tonumber(Field("quests", id, "requiredLevel")) or 0) > level then return false end
        if (tonumber(Field("quests", id, "questLevel")) or 0) > level + 5 then return false end
        -- the quests that must be done first
        local group = Field("quests", id, "preQuestGroup")
        if type(group) == "table" then for _, q in ipairs(group) do if not Done(q) then return false end end end
        local single = Field("quests", id, "preQuestSingle")
        if type(single) == "table" and #single > 0 then
            local any = false
            for _, q in ipairs(single) do if Done(q) then any = true; break end end
            if not any then return false end
        end
        return true
    end
    return { faction = faction, raceToken = raceToken, raceName = raceName, class = Norm(classToken), done = Done,
             inLog = function(id) return addon.QuestInLog and addon.QuestInLog(id) or false end, available = Available, level = level,
             complete = function(id) local ok, c = pcall(C_QuestLog.IsComplete, id); return ok and c == true end }
end

local steps, stepsFor
local function MySteps(ctx)
    local key = tostring(ctx.faction) .. "|" .. tostring(ctx.raceToken)
    local from = addon.RouteFrom and addon.RouteFrom()
    key = key .. "|" .. tostring(from)
    if stepsFor ~= key then
        stepsFor = key
        steps = addon.RouteSteps(ns.dataset and ns.dataset.route, ctx.faction, ctx.raceToken, ctx.raceName)
        if from then
            local first
            for i, s in ipairs(steps) do if s.guide == from then first = i; break end end
            if first and first > 1 then
                local rest = {}
                for i = first, #steps do rest[#rest + 1] = steps[i] end
                steps = rest
            end
        end
    end
    return steps
end

local function LogIds()
    local out = {}
    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
        for i = 1, (C_QuestLog.GetNumQuestLogEntries() or 0) do
            local ok, info = pcall(C_QuestLog.GetInfo, i)
            if ok and type(info) == "table" and not info.isHeader and info.questID then out[#out + 1] = info.questID end
        end
    end
    return out
end

-- what the route offers now: { ids = {...}, progress = n, skips = {...}, total = n }
function addon.RouteNow()
    local ctx = Context()
    if not ctx.faction then return { ids = {}, skips = {}, progress = 0, total = 0 } end
    local st = MySteps(ctx)
    local step = addon.RouteCurrentStep(st, ctx)
    local ids, progress = addon.RouteNextPickups(st, ctx, SHOW + 1)
    -- the next pick-ups after the one being done now
    local later = {}
    for _, id in ipairs(ids) do if not (step and step.act == "pickup" and step.id == id) and #later < SHOW - 1 then later[#later + 1] = id end end
    local state = addon.RouteGuideState(st, ctx, step and step.index or progress)
    return { step = step, ids = later, progress = progress, total = #st, skips = addon.RouteSkips(st, LogIds()), state = state, level = ctx.level }
end

--------------------------------------------------------------------------------
-- The panel
--------------------------------------------------------------------------------
local frame

local function Scale()
    local db = DB()
    return math.min(2.6, math.max(0.7, tonumber(db and db.routeScale) or 1))
end
local function SavedSize()
    local db = DB()
    return db and db.pos and db.pos.routeSize
end

local function Giver(id)
    local by = Field("quests", id, "startedBy")
    local npc = type(by) == "table" and type(by[1]) == "table" and by[1][1]
    return npc and Field("npcs", npc, "name") or nil
end

local function ZoneOf(id)
    local z = tonumber(Field("quests", id, "zoneOrSort")) or 0
    if z > 0 and addon.AreaLabel then return addon.AreaLabel(z) end
end

-- A jump to a later guide is remembered for each character: the guides before it are left out of the route
local function Who() return (UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "") end
function addon.RouteFrom()
    local db = DB()
    return db and db.routeFromBy and db.routeFromBy[Who()] or nil
end
local function JumpTo(name)
    local db = DB()
    if not db then return end
    db.routeFromBy = db.routeFromBy or {}
    db.routeFromBy[Who()] = name
end
addon.RouteJump = JumpTo

local HEAD, ROW = 30, 20
local function Cmd(word, rest) addon:HandleExtraCommand(word, rest) end

local function Build()
    local Look = addon.Look
    local f = CreateFrame("Frame", "ForeverLazy_Route", UIParent)
    local size = SavedSize()
    f:SetSize(math.max(260, size and size.w or 340), 80)
    f:SetResizable(true)
    pcall(f.SetResizeBounds, f, 260, 60, 800, 600)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    Look.Panel(f)
    -- the top strip: the guide I am in as a tab, how far along I am, a menu and a close button
    local head = CreateFrame("Button", nil, f)
    head:SetPoint("TOPLEFT"); head:SetPoint("TOPRIGHT"); head:SetHeight(HEAD)
    head:RegisterForDrag("LeftButton")
    head:SetScript("OnDragStart", function() if not DB().locked then f:StartMoving() end end)
    head:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        local point, _, _, x, y = f:GetPoint()
        DB().pos = DB().pos or {}
        DB().pos.route = { point = point, x = x, y = y }
    end)
    f.title = Look.Font(head:CreateFontString(nil, "OVERLAY"), 13, Look.gold)
    f.title:SetPoint("LEFT", 12, 0)
    f.tabLine = head:CreateTexture(nil, "ARTWORK")
    f.tabLine:SetColorTexture(Look.gold[1], Look.gold[2], Look.gold[3], 1)
    f.tabLine:SetHeight(2)
    f.tabLine:SetPoint("BOTTOMLEFT", f.title, "BOTTOMLEFT", -4, -7)
    f.tabLine:SetPoint("BOTTOMRIGHT", f.title, "BOTTOMRIGHT", 4, -7)
    local close = CreateFrame("Button", nil, f)
    close:SetSize(22, 22); close:SetPoint("TOPRIGHT", -6, -4)
    close:SetFrameLevel(f:GetFrameLevel() + 6)
    close.x = Look.Font(close:CreateFontString(nil, "OVERLAY"), 15, Look.muted)
    close.x:SetPoint("CENTER"); close.x:SetText("x")
    close:SetScript("OnEnter", function() Look.Font(close.x, 15, Look.gold) end)
    close:SetScript("OnLeave", function() Look.Font(close.x, 15, Look.muted) end)
    close:SetScript("OnClick", function()
        DB().routePanel = false; f:Hide()
        Print(L("route: panel closed. /lazy route brings it back."))
    end)
    local menu = CreateFrame("Button", nil, f)
    menu:SetSize(24, 22); menu:SetPoint("RIGHT", close, "LEFT", -2, 0)
    menu:SetFrameLevel(f:GetFrameLevel() + 6)
    menu.x = Look.Font(menu:CreateFontString(nil, "OVERLAY"), 15, Look.muted)
    menu.x:SetPoint("CENTER", 0, 3); menu.x:SetText("...")
    menu:SetScript("OnEnter", function() Look.Font(menu.x, 15, Look.gold) end)
    menu:SetScript("OnLeave", function() Look.Font(menu.x, 15, Look.muted) end)
    menu:SetScript("OnClick", function()
        if not addon.ShowMenu then return end
        addon.ShowMenu({
            { text = L("Bigger text"), fn = function() DB().routeScale = math.min(2.6, Scale() + 0.15); f:SetScale(Scale()) end },
            { text = L("Smaller text"), fn = function() DB().routeScale = math.max(0.7, Scale() - 0.15); f:SetScale(Scale()) end },
            { text = L("Put the panel back at the top"), fn = function() Cmd("route", "reset") end },
            { text = L("Start the route over from the first guide"), fn = function()
                local db = DB()
                if db.routeFromBy then db.routeFromBy[Who()] = nil end
                if addon.RouteRefresh then addon.RouteRefresh() end
            end },
            { text = L("Turn the route off"), fn = function() Cmd("route", "off") end },
        }, L("Levelling route"))
    end)
    f.counter = Look.Font(f:CreateFontString(nil, "OVERLAY"), 12, Look.muted)
    f.counter:SetPoint("RIGHT", menu, "LEFT", -6, 0)
    f.rule = f:CreateTexture(nil, "ARTWORK")
    f.rule:SetColorTexture(Look.edge[1], Look.edge[2], Look.edge[3], 1)
    f.rule:SetHeight(1)
    f.rule:SetPoint("TOPLEFT", 0, -HEAD); f.rule:SetPoint("TOPRIGHT", 0, -HEAD)
    -- a banner: I am past this guide
    f.banner = CreateFrame("Frame", nil, f)
    f.banner:SetHeight(34)
    f.banner.bg = f.banner:CreateTexture(nil, "BACKGROUND")
    f.banner.bg:SetAllPoints(); f.banner.bg:SetColorTexture(Look.raised[1], Look.raised[2], Look.raised[3], 1)
    f.banner.text = Look.Font(f.banner:CreateFontString(nil, "OVERLAY"), 12, Look.text)
    f.banner.text:SetPoint("TOPLEFT", 12, -5)
    f.banner.text:SetText(L("You have outlevelled this guide."))
    f.banner.jump = Look.Button(f.banner, "", "quiet", nil, function() if f.banner.target then JumpTo(f.banner.target); if addon.RouteRefresh then addon.RouteRefresh() end end end)
    f.banner.jump:SetPoint("BOTTOMLEFT", 2, 1)
    f.banner.jump.label:ClearAllPoints(); f.banner.jump.label:SetPoint("LEFT", 10, 0)
    Look.Font(f.banner.jump.label, 12, Look.gold)
    -- the steps: now, then the next pick-ups
    f.rows = {}
    for i = 1, SHOW do
        local r = CreateFrame("Button", nil, f)
        r:SetHeight(ROW)
        r:RegisterForClicks("LeftButtonUp")
        local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.07)
        r.text = Look.Font(r:CreateFontString(nil, "OVERLAY"), 12, Look.text)
        r.text:SetPoint("LEFT", 12, 0); r.text:SetPoint("RIGHT", -8, 0); r.text:SetJustifyH("LEFT"); r.text:SetWordWrap(false)
        r:SetScript("OnClick", function(self)
            if not self.id then return end
            if self.act == "objectives" and addon.FocusQuest then addon:FocusQuest(self.id, self.qname)
            elseif addon.QuestPointAt then addon.QuestPointAt(self.id, self.qname) end
        end)
        r:SetScript("OnEnter", function(self)
            if not self.id then return end
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:AddLine(self.qname or "?", 1, 0.82, 0)
            local giver, zone = Giver(self.id), ZoneOf(self.id)
            if giver then GameTooltip:AddLine(L("From: ") .. giver, 1, 1, 1) end
            if zone then GameTooltip:AddLine(zone, 0.7, 0.7, 0.7) end
            GameTooltip:AddLine(self.act == "pickup" and L("Click: point the compass at where to pick it up.") or L("Click: point the compass here."), 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f.rows[i] = r
    end
    -- the guide is finished: what is next
    local d = CreateFrame("Frame", nil, f)
    f.done = d
    d.check = d:CreateTexture(nil, "ARTWORK")
    d.check:SetSize(34, 34); d.check:SetPoint("TOP", 0, -10)
    d.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    d.check:SetVertexColor(0.35, 0.85, 0.5)
    d.title = Look.Font(d:CreateFontString(nil, "OVERLAY"), 16, Look.text)
    d.title:SetPoint("TOP", d.check, "BOTTOM", 0, -4)
    d.title:SetText(L("Guide complete"))
    d.sub = Look.Font(d:CreateFontString(nil, "OVERLAY"), 12, Look.muted)
    d.sub:SetPoint("TOP", d.title, "BOTTOM", 0, -4)
    d.skips = Look.Font(d:CreateFontString(nil, "OVERLAY"), 12, Look.gold)
    d.skips:SetPoint("TOP", d.sub, "BOTTOM", 0, -6)
    d.tile = CreateFrame("Frame", nil, d)
    d.tile:SetHeight(86)
    d.tile.bg = d.tile:CreateTexture(nil, "BACKGROUND")
    d.tile.bg:SetAllPoints(); d.tile.bg:SetColorTexture(Look.raised[1], Look.raised[2], Look.raised[3], 1)
    d.tile.label = Look.Font(d.tile:CreateFontString(nil, "OVERLAY"), 12, Look.gold)
    d.tile.label:SetPoint("TOPLEFT", 14, -10); d.tile.label:SetText(L("Play next"))
    d.tile.name = Look.Font(d.tile:CreateFontString(nil, "OVERLAY"), 14, Look.text)
    d.tile.name:SetPoint("TOPLEFT", d.tile.label, "BOTTOMLEFT", 0, -4)
    d.tile.info = Look.Font(d.tile:CreateFontString(nil, "OVERLAY"), 12, Look.muted)
    d.tile.info:SetPoint("TOPLEFT", d.tile.name, "BOTTOMLEFT", 0, -4)
    d.tile.start = Look.Button(d.tile, L("Start"), "primary", 90, function()
        if d.target then JumpTo(d.target); if addon.RouteRefresh then addon.RouteRefresh() end end
    end)
    d.tile.start:SetPoint("BOTTOMRIGHT", -12, 10)
    f.foot = CreateFrame("Button", nil, f)
    f.foot:SetHeight(16)
    f.foot.text = Look.Font(f.foot:CreateFontString(nil, "OVERLAY"), 11, Look.muted)
    f.foot.text:SetPoint("LEFT", 12, 0)
    f.foot:SetScript("OnEnter", function(self)
        if not self.skips or #self.skips == 0 then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine(L("In your log, but not on the route:"), 1, 0.82, 0)
        for i = 1, math.min(12, #self.skips) do
            GameTooltip:AddLine(tostring(Field("quests", self.skips[i], "name") or ("quest " .. self.skips[i])), 0.8, 0.8, 0.8)
        end
        if #self.skips > 12 then GameTooltip:AddLine(string.format(L("... and %d more"), #self.skips - 12), 0.5, 0.5, 0.5) end
        GameTooltip:AddLine(L("The route may leave them out because they are slow or optional: your call."), 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    f.foot:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- resize from the corner
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -1, 1)
    grip:SetFrameLevel(f:GetFrameLevel() + 20)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() f.sizing = true; f:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function()
        f:StopMovingOrSizing(); f.sizing = false
        DB().pos = DB().pos or {}
        DB().pos.routeSize = { w = f:GetWidth(), h = f:GetHeight() }
    end)
    local pos = DB() and DB().pos and DB().pos.route or { point = "TOP", x = 0, y = -100 }          -- top centre: clear of the tracker and the minimap
    f:SetPoint(pos.point, UIParent, pos.point, pos.x, pos.y)
    f:Hide()
    return f
end

local Follow                 -- defined below Refresh (Refresh calls it)

local function Refresh()
    local db = DB()
    if not db then return end
    if not On() then if frame then frame:Hide() end; return end
    frame = frame or Build()
    local now = addon.RouteNow()
    Follow(now.step)
    if db.routePanel == false then frame:Hide(); return end
    local st = now.state
    -- the strip: the guide I am in, and how far along it I am
    if st then
        frame.title:SetText(string.format("%s  |cff9aa3b8(%s-%s)|r", st.guide.zone, tostring(st.guide.lo or "?"), tostring(st.guide.hi or "?")))
        frame.counter:SetText(string.format("%d / %d", st.done, st.total))
    else
        frame.title:SetText(L("Levelling route"))
        frame.counter:SetText("")
    end
    local y = HEAD + 1
    -- the banner: outlevelled
    local jumpTo = st and st.outlevelled and not st.complete and st.next or nil
    frame.banner:SetShown(jumpTo ~= nil)
    if jumpTo then
        frame.banner.target = jumpTo.name
        frame.banner.jump:SetLabel(string.format(L("Jump to %s"), jumpTo.zone) .. "  >")
        frame.banner:ClearAllPoints()
        frame.banner:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -y); frame.banner:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -y)
        y = y + 34
    end
    -- the step being done now first, then the next pick-ups
    local entries = {}
    if now.step then entries[1] = { id = now.step.id, act = now.step.act, now = true } end
    for _, id in ipairs(now.ids) do entries[#entries + 1] = { id = id, act = "pickup" } end
    local VERB = { pickup = L("Pick up"), objectives = L("Do"), turnin = L("Hand in") }
    local finished = st and st.complete and #entries == 0 and st.next ~= nil
    local shown = 0
    for i = 1, SHOW do
        local r, e = frame.rows[i], entries[i]
        if e and not finished then
            local name = Field("quests", e.id, "name") or ("quest " .. e.id)
            local lvl = tonumber(Field("quests", e.id, "questLevel")) or 0
            local zone = ZoneOf(e.id)
            r.id, r.qname, r.act = e.id, name, e.act
            r.text:SetText(string.format("%s%s|r |cffcccccc[%d]|r %s%s", e.now and "|cff6fd98a" or "|cff8a93a8", VERB[e.act] or "", lvl, name, zone and ("  |cff6c7590" .. zone .. "|r") or ""))
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -(y + 6 + shown * ROW)); r:SetPoint("RIGHT", frame, "RIGHT", 0, 0)
            r:Show(); shown = shown + 1
        else
            r.id = nil; r:Hide()
        end
    end
    local footer = ""
    if #now.skips > 0 then footer = string.format(L("%d in your log are not on the route"), #now.skips) end
    local bottom
    if finished then
        -- the guide is done: say so and offer the next one
        local d = frame.done
        d:ClearAllPoints()
        d:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -y); d:SetPoint("RIGHT", frame, "RIGHT", 0, 0)
        d.sub:SetText(string.format(L("%s (%s-%s) is done."), st.guide.zone, tostring(st.guide.lo or "?"), tostring(st.guide.hi or "?")))
        d.skips:SetText(#now.skips > 0 and string.format(L("%d quests aren't part of your route"), #now.skips) or "")
        d.tile:ClearAllPoints()
        d.tile:SetPoint("TOPLEFT", d, "TOPLEFT", 12, -(#now.skips > 0 and 104 or 88)); d.tile:SetPoint("RIGHT", d, "RIGHT", -12, 0)
        d.target = st.next.name
        d.tile.name:SetText(string.format("%s  |cff9aa3b8(%s-%s)|r", st.next.zone, tostring(st.next.lo or "?"), tostring(st.next.hi or "?")))
        d.tile.info:SetText(string.format(L("Next in your route  -  your level %d  -  %d steps"), now.level or 0, st.next.count))
        local h = (#now.skips > 0 and 104 or 88) + 86 + 12
        d:SetHeight(h)
        d:Show()
        bottom = y + h
        footer = ""
    else
        frame.done:Hide()
        if shown == 0 then
            local r = frame.rows[1]
            r.id = nil
            r.text:SetText("|cff8a93a8" .. ((now.total == 0) and L("no route for your faction") or L("nothing to do on the route right now")) .. "|r")
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -(y + 6)); r:SetPoint("RIGHT", frame, "RIGHT", 0, 0)
            r:Show()
            shown = 1
        end
        bottom = y + 6 + shown * ROW + 8
    end
    frame.foot:ClearAllPoints()
    frame.foot:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -bottom)
    frame.foot:SetPoint("RIGHT", frame, "RIGHT", -20, 0)
    frame.foot.text:SetText(footer)
    frame.foot.skips = now.skips
    frame.foot:SetShown(footer ~= "")
    if footer ~= "" then bottom = bottom + 18 end
    frame:SetScale(Scale())
    if not frame.sizing then
        local size = SavedSize()
        frame:SetHeight(math.max(bottom + 6, size and size.h or 0))
    end
    frame:Show()
end-- With the route on, the arrow goes where the route's current step says. It moves only when the step changes.
local lastStep, lastAt = nil, 0
function Follow(step)
    if not On() then return end
    local key = step and (step.act .. ":" .. step.id) or "none"
    if key == lastStep then return end
    if GetTime() - lastAt < 2 then return end                                   -- not twice in a breath
    lastStep, lastAt = key, GetTime()
    if not step then return end
    local name = Field("quests", step.id, "name") or ("quest " .. step.id)
    if step.act == "objectives" then
        if addon.FocusQuest then pcall(addon.FocusQuest, addon, step.id, name) end
    else
        if addon.QuestPointAt then pcall(addon.QuestPointAt, step.id, name) end
        local giver = Giver(step.id)
        Print(string.format(L("route: %s %s%s"), step.act == "pickup" and L("pick up") or L("hand in"), name, giver and (" (" .. giver .. ")") or ""))
    end
end

addon.RouteRefresh = Refresh

-- a refresh that never fails silently: the first error is said in chat (once)
local lastErr
local function SafeRefresh()
    local ok, err = pcall(Refresh)
    if not ok and tostring(err) ~= lastErr then lastErr = tostring(err); Print(L("route: an error stopped the panel: ") .. lastErr) end
end

local pending
local function Soon()
    if not On() then return end
    if pending or not (C_Timer and C_Timer.After) then SafeRefresh(); return end
    pending = true
    C_Timer.After(1.0, function() pending = false; SafeRefresh() end)
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "QUEST_LOG_UPDATE", "QUEST_TURNED_IN", "QUEST_ACCEPTED", "QUEST_REMOVED",
                     "PLAYER_LEVEL_UP", "ZONE_CHANGED_NEW_AREA" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        if C_Timer then C_Timer.After(6, SafeRefresh) end                               -- the quest list is read in the background first
        return
    end
    Soon()
end)

--------------------------------------------------------------------------------
-- /lazy route
--------------------------------------------------------------------------------
-- Switching the route off: forget what the route pointed at and rebuild the plan, so the arrow goes back to the plan's next stop.
local function ToPlan()
    local db = DB()
    if not db then return end
    lastStep = nil
    db.planFocus = nil
    for i = #(db.waypoints or {}), 1, -1 do
        if db.waypoints[i].questMapPin then table.remove(db.waypoints, i) end
    end
    local X = ns.extras
    addon.planWhy = "the levelling route was switched off"
    local ok = addon.PlanRoute and pcall(addon.PlanRoute, addon, (X and X.LastPlanAll and X.LastPlanAll()) and true or false, true)
    local wp = db.waypoints and db.waypoints[1]
    if ok and wp and wp.name then
        Print(L("route: off, back to the plan. Next: ") .. tostring(ns.LocalizeLabel and ns.LocalizeLabel(wp.name) or wp.name))
    else
        Print(L("route: off, the plan's own order is back"))
    end
    if addon.RefreshPins then pcall(addon.RefreshPins, addon) end
end

addon.RouteToPlan = ToPlan

local prev = addon.HandleExtraCommand
function addon:HandleExtraCommand(cmd, rest)
    if (cmd or ""):lower() == "route" then
        local a = ((rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", ""))
        local db = DB()
        -- my saved waypoint routes use this word too: save, load and delete are theirs, and so is list while the route is off
        local word = a:match("^%S*")
        if prev and (word == "save" or word == "load" or word == "delete" or (a == "list" and not On())) then return prev(self, cmd, rest) end
        if a == "on" then db.routeHints = true; db.routePanel = nil; Print(L("route: on. The compass now follows the levelling route (pick up, do, hand in, next quest) instead of the plan's own order. /lazy route off switches it off."))
        elseif a == "off" then db.routeHints = nil; ToPlan()
        elseif a == "list" or a == "skips" then
            if not On() then Print(L("the route is off: /lazy route on")); return true end
            local now = addon.RouteNow()
            if a == "list" then
                local ctx = Context()
                local st = MySteps(ctx)
                local ids = addon.RouteNextPickups(st, ctx, 10)
                if #ids == 0 then Print(L("route: nothing new to pick up (step ") .. now.progress .. "/" .. now.total .. ")") end
                for i, id in ipairs(ids) do Print(string.format("route %d: [%s] %s%s", i, tostring(Field("quests", id, "questLevel") or "?"),
                    tostring(Field("quests", id, "name") or id), Giver(id) and (" - " .. Giver(id)) or "")) end
            else
                if #now.skips == 0 then Print(L("route: every quest in your log is on the route")) end
                for _, id in ipairs(now.skips) do Print("route skip: " .. tostring(Field("quests", id, "name") or id)) end
            end
            return true
        elseif a == "reset" then
            if db.pos then db.pos.route = nil; db.pos.routeSize = nil end
            db.routeScale = nil
            db.routeHints = true; db.routePanel = nil
            if frame then frame:SetWidth(340); frame:SetScale(1) end
            if frame then frame:ClearAllPoints(); frame:SetPoint("TOP", UIParent, "TOP", 0, -100) end
            Print(L("route: panel put back at the top centre of the screen"))
        else
            -- plain /lazy route: show or hide the panel (turns the feature on first time)
            if not On() then db.routeHints = true; db.routePanel = nil; Print(L("route: on. The compass now follows the levelling route (pick up, do, hand in, next quest) instead of the plan's own order. /lazy route off switches it off."))
            else db.routePanel = (db.routePanel == false) and nil or false end
        end
        if addon.RefreshOptions then addon.RefreshOptions() end
        local okR, errR = pcall(Refresh)
        if not okR then Print(L("route: an error stopped the panel: ") .. tostring(errR))
        elseif On() then
            Print(frame and frame:IsShown() and L("route: the panel is showing (top centre of the screen; /lazy route reset puts it there)") or L("route: on, but the panel is hidden (/lazy route shows it)"))
        end
        return true
    end
    if prev then return prev(self, cmd, rest) end
end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["RouteHints.lua"] = true end end
