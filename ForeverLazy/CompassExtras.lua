-- Extras for the compass bar: direction letters, the distance under each marker, icons that say what a marker is (each off until
-- ticked, options, Compass), and a tooltip when the mouse is over a marker. The bar itself is made in Extras.lua, which calls
-- addon.CompassDraw after placing the markers. The compass is its own thing: it has its own switch, hiding rules, size and lock,
-- and nothing about the arrows changes it.
local ADDON, ns = ...
local L = ns.L
local addon = ns.addon

local function DB() return addon.GetDB() end

local ICON = {
    kill = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8",
    give = "Interface\\GossipFrame\\AvailableQuestIcon",
    turnin = "Interface\\GossipFrame\\ActiveQuestIcon",
    talk = "Interface\\GossipFrame\\GossipGossipIcon",       -- only a word with someone: a speech bubble, not a skull
}
-- my body is a tombstone (our own drawing, tools/build_tombstone.lua)
local TOMBSTONE = "Interface\\AddOns\\" .. ADDON .. "\\media\\tombstone.tga"
-- facing is measured as the game does it: 0 is north and it grows to the left (west is a quarter turn)
local DIRECTIONS = { { "N", 0 }, { "W", math.pi / 2 }, { "S", math.pi }, { "E", 3 * math.pi / 2 } }
-- the ruler skin's numbers, as a compass card counts them (clockwise), at the bearings the game counts (to the left)
local DEGREES = { { "45", 7 * math.pi / 4 }, { "135", 5 * math.pi / 4 }, { "225", 3 * math.pi / 4 }, { "315", math.pi / 4 } }
local CLOSE = 12          -- markers this near each other on the bar share a tooltip
local LABEL_ROOM = 40     -- a distance is left out when another one is written this near

--------------------------------------------------------------------------------
-- The rules (no game needed: tests/compass.lua)
--------------------------------------------------------------------------------
-- where on the bar something at this bearing goes: pixels from the middle, or nil when it is behind me
function addon.CompassOffset(bearing, facing, half)
    local rel = (bearing - facing + math.pi) % (2 * math.pi) - math.pi
    if math.abs(rel) > math.pi / 2 + 0.0001 then return nil end
    return -rel / (math.pi / 2) * half
end

local function Clean(label)
    return (tostring(label or ""):gsub("^%d+%.%s*", ""))
end

-- which icon a target gets: "turnin", "give", "kill" (kill or collect) or nil (not a quest: it stays a coloured block)
function addon.CompassKind(name, quests)
    local n = quests and #quests or 0
    local turnin, give, talk = true, true, true
    for i = 1, n > 0 and n or 1 do          -- (asked for every marker at every redraw: no list is made)
        local l
        if n > 0 then l = Clean(quests[i].label) else l = Clean(name) end
        if not l:find("^Turn in:") then turnin = false end
        if not l:find("^Talk to") then talk = false end
        if not (l:find("^Pick up:") or l:find("^Accept") or l:find("^Class quest:")) then give = false end
    end
    if turnin then return "turnin" end
    if give then return "give" end
    if talk then return "talk" end
    if quests and #quests > 0 then return "kill" end
    return nil
end

-- Finished quests handed in near me get a ? of their own, whatever the plan has next. ready: { { title, spots = { { instance,
-- x, y }, ... } }, ... }; stop: the next stop, which has its marker already. The nearest first, no more than READY_MOST
local READY_REACH, READY_MOST, SAME_SPOT = 1500, 5, 30          -- yards, markers, yards
function addon.CompassReady(ready, px, py, pinst, stop, color)
    local found = {}
    for _, q in ipairs(ready) do
        local best, bd
        for _, s in ipairs(q.spots) do
            if s.instance == pinst and s.x then
                local d = (s.x - px) ^ 2 + (s.y - py) ^ 2
                if not bd or d < bd then best, bd = s, d end
            end
        end
        local shown = best and stop and stop.instance == pinst and stop.x
            and (stop.x - best.x) ^ 2 + (stop.y - best.y) ^ 2 < SAME_SPOT ^ 2
        if best and bd <= READY_REACH ^ 2 and not shown then found[#found + 1] = { d = bd, s = best, title = q.title } end
    end
    table.sort(found, function(a, b) return a.d < b.d end)
    local out = {}
    for i = 1, math.min(#found, READY_MOST) do
        local f = found[i]
        out[i] = { f.s.instance, f.s.x, f.s.y, color, nil, nil, { who = "Ready to hand in", name = "Turn in: " .. f.title, kind = "turnin" } }
    end
    return out
end

-- a stop made for a quest I picked carries only that quest's number: its icon comes from whether the quest is finished
local function PickedKind(wp)
    local id = wp and wp.focusId
    if not (id and C_QuestLog and C_QuestLog.IsComplete) then return nil end
    local ok, done = pcall(C_QuestLog.IsComplete, id)
    return (ok and done) and "turnin" or "kill"
end

--------------------------------------------------------------------------------
-- Asking a guard where something is: which picture the place gets
--------------------------------------------------------------------------------
local ICONS, TRACK = "Interface\\Icons\\", "Interface\\Minimap\\Tracking\\"
local SERVICES = {          -- words looked for, in this order, and the picture
    { { "tailor" }, ICONS .. "Trade_Tailoring" }, { { "blacksmith" }, ICONS .. "Trade_BlackSmithing" },
    { { "leatherwork" }, ICONS .. "Trade_LeatherWorking" }, { { "alchem" }, ICONS .. "Trade_Alchemy" },
    { { "enchant" }, ICONS .. "Trade_Engraving" }, { { "engineer" }, ICONS .. "Trade_Engineering" },
    { { "herbal" }, ICONS .. "Spell_Nature_NatureTouchGrow" }, { { "mining", "miner" }, ICONS .. "Trade_Mining" },
    { { "skinn" }, ICONS .. "INV_Misc_Pelt_Wolf_01" }, { { "cook" }, ICONS .. "INV_Misc_Food_15" },
    { { "fishing" }, ICONS .. "Trade_Fishing" }, { { "first aid" }, ICONS .. "Spell_Holy_SealOfSacrifice" },
    { { "weapon" }, ICONS .. "INV_Sword_04" }, { { "auction" }, TRACK .. "Auctioneer" }, { { "bank" }, TRACK .. "Banker" },
    { { "%f[%a]inn%f[%A]", "innkeeper" }, TRACK .. "Innkeeper" },
    { { "gryphon", "flight", "wind rider", "windrider", "hippogryph", "bat handler" }, TRACK .. "FlightMaster" },
    { { "mailbox", "%f[%a]mail%f[%A]" }, TRACK .. "Mailbox" }, { { "stable" }, TRACK .. "StableMaster" },
    { { "battlemaster", "battle master", "battleground" }, TRACK .. "BattleMaster" },
    { { "guild" }, ICONS .. "INV_Shirt_GuildTabard_01" }, { { "repair" }, TRACK .. "Repair" },
    { { "warrior", "paladin", "hunter", "rogue", "priest", "shaman", "mage", "warlock", "druid", "class trainer" }, TRACK .. "Class" },
    { { "profession", "trainer" }, TRACK .. "Profession" },
}
-- from what I picked in the guard's window, else from the name of the flag; nil when neither says
function addon.CompassServiceIcon(asked, name)
    for _, text in ipairs({ asked or "", name or "" }) do
        local low = tostring(text):lower()
        for _, s in ipairs(SERVICES) do
            for _, word in ipairs(s[1]) do if low:find(word) then return s[2] end end
        end
    end
    return nil
end

local choices, asked, askedAt = {}, nil, 0          -- the lines of the open gossip window, and the last one I picked
function addon.CompassAskedFor()
    if asked and GetTime() - askedAt < 120 then return asked end
    return nil
end
function addon.CompassAskedStamp() return askedAt end
function addon.CompassNoteChoices(list)
    choices = {}
    for i, o in ipairs(list or {}) do
        if o.gossipOptionID then choices["id" .. o.gossipOptionID] = o.name end
        choices["n" .. (o.orderIndex or i - 1)] = o.name
    end
end
function addon.CompassNoteChoice(key)
    if choices[key] then asked, askedAt = choices[key], GetTime() end
end
if CreateFrame and C_GossipInfo then
    local gossip = CreateFrame("Frame")
    pcall(gossip.RegisterEvent, gossip, "GOSSIP_SHOW")
    gossip:SetScript("OnEvent", function()
        if C_GossipInfo.GetOptions then addon.CompassNoteChoices(C_GossipInfo.GetOptions()) end
    end)
    if hooksecurefunc then
        if C_GossipInfo.SelectOption then hooksecurefunc(C_GossipInfo, "SelectOption", function(id) addon.CompassNoteChoice("id" .. tostring(id)) end) end
        if C_GossipInfo.SelectOptionByIndex then hooksecurefunc(C_GossipInfo, "SelectOptionByIndex", function(i) addon.CompassNoteChoice("n" .. tostring(i)) end) end
    end
end

-- the red flag a guard puts on the map: map, x, y (0 to 1), its name, and a mark to tell one flag from the next
function addon.CompassGuardFlag()
    local gi = C_GossipInfo
    local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local list = gi and (gi.GetPoiForUiMapID or gi.GetGossipPoiForUiMapID)
    local one = gi and (gi.GetPoiInfo or gi.GetGossipPoiInfo)
    if not (map and list and one) then return nil end
    local ok, ids = pcall(list, map)
    if not ok then return nil end
    if type(ids) == "number" then ids = { ids } end
    for _, id in ipairs(type(ids) == "table" and ids or {}) do
        local okI, info = pcall(one, map, id)
        local pos = okI and type(info) == "table" and info.position
        if type(pos) == "table" then
            local x, y
            if pos.GetXY then x, y = pos:GetXY() else x, y = pos.x, pos.y end
            if tonumber(x) and tonumber(y) then
                return map, x, y, info.name or info.description or "where you asked", string.format("%d:%s:%.4f:%.4f", map, tostring(id), x, y)
            end
        end
    end
    return nil
end

function addon.CompassDistance(yards, units)
    if units == "steps" then return string.format("%d st", math.floor(yards / 0.8 + 0.001)) end
    local d = units == "m" and yards * 0.9144 or yards
    local mark = units == "m" and "m" or "yd"
    if d >= 1000 then return string.format("%.1fk %s", d / 1000, mark) end
    return string.format("%d %s", math.floor(d), mark)
end

-- the tooltip's lines for one marker's information: { who =, name =, wp =, yards = }
function addon.CompassLines(info, units)
    local lines = {}
    local quests = info.wp and info.wp.quests
    if quests and #quests > 1 then
        for _, q in ipairs(quests) do lines[#lines + 1] = Clean(q.label) end
    else
        lines[1] = Clean(info.name or (quests and quests[1] and quests[1].label) or "?")
    end
    local foot = {}
    if info.who then foot[#foot + 1] = L(info.who) end
    if info.yards then foot[#foot + 1] = addon.CompassDistance(info.yards, units) end
    if #foot > 0 then lines[#lines + 1] = table.concat(foot, "  -  ") end
    return lines
end

--------------------------------------------------------------------------------
-- The compass's own settings
--------------------------------------------------------------------------------
-- the compass used to follow the arrows' settings: the first time, it takes them over as they are, so nothing changes by itself
local function Own()
    local db = DB()
    if not db then return nil end
    if not db.compassSplit then
        db.compassSplit = true
        db.compassHideCombat = db.hideCombat == true
        db.compassHideResting = db.hideResting == true
        db.compassHideTaxi = db.hideTaxi == true
        db.compassHideInstance = db.hideInstance ~= false
        db.compassLocked = db.locked == true
        if db.mode == "off" then db.compassBar = false end      -- it was hidden along with the arrows
    end
    return db
end
addon.CompassSettings = Own

function addon.CompassHidden()
    local db = Own()
    if not db then return true end
    -- as a ghost it shows the way to my body, whatever would hide it while I am alive
    if UnitIsGhost and UnitIsGhost("player") then return false end
    if db.compassHideInstance and IsInInstance then
        local inside, kind = IsInInstance()
        if inside and (kind == "party" or kind == "raid") then return true end
    end
    if db.compassHideCombat and UnitAffectingCombat and UnitAffectingCombat("player") then return true end
    if db.compassHideResting and IsResting and IsResting() then return true end
    if db.compassHideTaxi and UnitOnTaxi and UnitOnTaxi("player") then return true end
    return false
end

function addon.CompassLocked()
    local db = Own()
    return db ~= nil and db.compassLocked == true
end

function addon.CompassScale()
    local db = Own()
    return math.max(0.6, math.min(2, tonumber(db and db.compassScale) or 1))
end

-- right-click on the bar: the compass's own menu
function addon.CompassMenu()
    local db = Own()
    if not (db and addon.ShowMenu) then return end
    local function Switch(text, key)
        return { text = (db[key] == true and "|cff55ff55on|r   " or "off  ") .. L(text), fn = function()
            db[key] = db[key] ~= true
            if addon.RefreshOptions then addon.RefreshOptions() end
        end }
    end
    addon.ShowMenu({
        Switch("Directions (N, E, S, W)", "compassDirections"),
        Switch("Distance under the markers", "compassDistance"),
        Switch("Quest icons", "compassIcons"),
        Switch("Next stop in words", "compassText"),
        Switch("Soft pill look", "compassPill"),
        Switch("Flash and ding on arrival", "compassArrive"),
        { text = (db.waypointArrowOff == false and "|cff55ff55on|r   " or "off  ") .. L("Main arrow (deprecated)"), fn = function()
            db.waypointArrowOff = db.waypointArrowOff == false          -- shown only when this is false
            if addon.RefreshOptions then addon.RefreshOptions() end
        end },
        Switch("Lock the compass", "compassLocked"),
        { text = L("Hide the compass"), fn = function()
            db.compassBar = false
            if addon.RefreshOptions then addon.RefreshOptions() end
            if addon.Print then addon.Print(L("compass bar off. /lazy compass brings it back.")) end
        end },
        Switch("Glow when closing in", "compassGlow"),
        { text = L("Skin: ") .. L(addon.CompassSkinName and addon.CompassSkinName() or "Usual") .. L("  (pick one)"), fn = function()
            if addon.CompassSkinPicker then addon.CompassSkinPicker() end
        end },
        { text = L("All the options"), fn = function() db.optPage = "Compass"; if addon.OpenOptions then addon:OpenOptions() end end },
    }, L("Compass"))
end

--------------------------------------------------------------------------------
-- Drawing
--------------------------------------------------------------------------------
local function Clicked(_, button)
    if button == "RightButton" then addon.CompassMenu() end
end

local function ShowTip(bar, marker)
    if not GameTooltip then return end
    GameTooltip:SetOwner(marker, "ANCHOR_BOTTOM", 0, -14)
    local first = true
    for _, other in ipairs(bar.drawn or {}) do
        if math.abs(other.offset - (marker.offset or 0)) <= CLOSE and other.info then
            if not first then GameTooltip:AddLine(" ") end
            for i, line in ipairs(addon.CompassLines(other.info, DB().units)) do
                if i == 1 then GameTooltip:AddLine(line, 1, 0.82, 0) else GameTooltip:AddLine(line, 1, 1, 1) end
            end
            first = false
        end
    end
    if first then GameTooltip:Hide() else GameTooltip:Show() end
end

local function Prepare(bar, m)
    if m.ready then return end
    m.ready = true
    m.dist = m:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    m.dist:SetPoint("TOP", m, "BOTTOM", 0, -1)
    m:EnableMouse(true)
    m:SetScript("OnEnter", function(self) bar.hover = self; ShowTip(bar, self) end)
    m:SetScript("OnLeave", function() bar.hover = nil; if GameTooltip then GameTooltip:Hide() end end)
    m:SetScript("OnMouseUp", Clicked)
    -- a marker must not stop the bar being dragged
    m:RegisterForDrag("LeftButton")
    for _, what in ipairs({ "OnDragStart", "OnDragStop" }) do
        m:SetScript(what, function() local fn = bar:GetScript(what); if fn then fn(bar) end end)
    end
end

local function Degrees(bar, facing, half)
    local on = bar.skin ~= nil and bar.skin.degrees == true and facing ~= nil
    if not bar.degrees then
        if not on then return end
        bar.degrees = {}
        for i, d in ipairs(DEGREES) do
            local fs = bar:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
            fs:SetText(d[1])
            bar.degrees[i] = fs
        end
    end
    for i, d in ipairs(DEGREES) do
        local fs = bar.degrees[i]
        local x = on and addon.CompassOffset(d[2], facing, half)
        if x then fs:ClearAllPoints(); fs:SetPoint("CENTER", bar, "CENTER", x, -4); fs:Show() else fs:Hide() end
    end
end

local function Directions(bar, facing, half)
    Degrees(bar, facing, half)
    local on = DB().compassDirections == true and facing ~= nil
    local pill = bar.pillOn == true
    if not bar.letters then
        if not on then return end
        bar.letters = {}
        for i, d in ipairs(DIRECTIONS) do
            local fs = bar:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
            fs:SetText(d[1])
            local font, size, flags = fs:GetFont()
            fs.plainFont = { font, size, flags }
            bar.letters[i] = fs
        end
        bar.lettersLook = nil
    end
    -- the pill and the skins have bigger, bolder letters; the plain bar keeps the small ones
    local skin = bar.skin
    local look = bar.look or (pill and "pill" or "plain")
    if bar.lettersLook ~= look then
        bar.lettersLook = look
        for i, d in ipairs(DIRECTIONS) do
            local fs = bar.letters[i]
            local north = d[1] == "N"
            pcall(fs.SetShadowColor, fs, 0, 0, 0, (skin and skin.flags == "") and 0 or 1)
            if skin then
                pcall(fs.SetFont, fs, skin.font or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 15, skin.flags or "OUTLINE")
                local c = north and skin.north or skin.letter
                fs:SetTextColor(c[1], c[2], c[3])
            elseif pill then
                pcall(fs.SetFont, fs, STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 15, "OUTLINE")
                if north then fs:SetTextColor(1, 0.55, 0.48) else fs:SetTextColor(0.93, 0.95, 0.98) end
            else
                local p = fs.plainFont
                if p and p[1] then pcall(fs.SetFont, fs, p[1], p[2], p[3]) end
                if north then fs:SetTextColor(1, 0.35, 0.3) else fs:SetTextColor(0.85, 0.85, 0.85) end
            end
        end
    end
    for i, d in ipairs(DIRECTIONS) do
        local fs = bar.letters[i]
        local x = on and addon.CompassOffset(d[2], facing, half)
        if x then
            fs:ClearAllPoints(); fs:SetPoint("CENTER", bar, "CENTER", x, 0); fs:Show()
            fs:SetAlpha(pill and (addon.CompassEdge and (addon.CompassEdge(math.abs(x) / half)) or 1) or 1)
        else
            fs:Hide()
        end
    end
end

-- the words under the bar: what the next stop is and what to do there (off until ticked), for those who hide the arrow.
-- The two lines for a target: its name, and what to do with the distance after it
function addon.CompassTargetLines(wp, yards, units)
    local name = tostring(wp.name or wp.label or "")
    local detail = wp.detail
    if addon.WaypointDetail then
        local ok, d = pcall(addon.WaypointDetail, wp)
        if ok and d then detail = d end
    end
    local foot = {}
    if detail and detail ~= "" then foot[#foot + 1] = tostring(detail) end
    if yards then foot[#foot + 1] = addon.CompassDistance(yards, units) end
    return name, table.concat(foot, "  -  ")
end

-- my body, as the compass wants it: the marker (a tombstone), and the same spot for the words under the bar
function addon.CompassBody(inst, x, y, label)
    local name = label or L("Your corpse")
    return {
        source = { inst, x, y, { 1, 1, 1 }, nil, nil, { who = "Your body", name = name, kind = "corpse" } },
        stop = { instance = inst, x = x, y = y, name = name },
    }
end

function addon.CompassTargetText(bar, wp, px, py, pinst)
    local db = DB()
    if not (db.compassText == true and wp) then
        if bar.target then bar.target:Hide() end
        return
    end
    if not bar.target then
        bar.target = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        -- below the row the distances use
        bar.target:SetPoint("TOP", bar, "BOTTOM", 0, -17)
        bar.target:SetWidth(420)
        bar.target:SetJustifyH("CENTER")
        bar.target:SetShadowOffset(1, -1)
    end
    local yards = (px and pinst == wp.instance) and math.sqrt((wp.x - px) ^ 2 + (wp.y - py) ^ 2) or nil
    local name, foot = addon.CompassTargetLines(wp, yards, db.units)
    if ns.LocalizeLabel then name = ns.LocalizeLabel(name) end
    bar.target:SetText("|cffffd100" .. name .. "|r" .. (foot ~= "" and ("\n" .. foot) or ""))
    bar.target:Show()
end

--------------------------------------------------------------------------------
-- Arriving at a pin or a guard's spot: the bar flashes gold and gives a soft ding (compassArrive)
--------------------------------------------------------------------------------
local FLASH = 1.4          -- seconds
local function Flash(bar)
    local f = bar.flash
    if not f then
        f = CreateFrame("Frame", nil, bar)
        f:SetAllPoints()
        f.rect = f:CreateTexture(nil, "OVERLAY")
        f.rect:SetAllPoints(); f.rect:SetColorTexture(1, 0.82, 0.1, 1)
        -- the pill's glow has its round ends
        f.round = {}
        for _, side in ipairs({ "LEFT", "RIGHT" }) do
            local d = f:CreateTexture(nil, "OVERLAY")
            d:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask"); d:SetVertexColor(1, 0.82, 0.1, 1)
            d:SetPoint(side, f, side, 0, 0)
            f.round[#f.round + 1] = d
        end
        f.mid = f:CreateTexture(nil, "OVERLAY")
        f.mid:SetColorTexture(1, 0.82, 0.1, 1)
        f:SetScript("OnUpdate", function(self, dt)
            self.t = (self.t or 0) + dt
            if self.t >= FLASH then self:Hide(); return end
            -- two beats, the second softer
            self:SetAlpha(0.65 * math.abs(math.sin(self.t / FLASH * 2 * math.pi)) * (1 - 0.4 * self.t / FLASH))
        end)
        bar.flash = f
    end
    local pill = bar.pillOn == true and not bar.skin          -- the skins glow as a plain strip
    local h = bar:GetHeight()
    f.rect:SetShown(not pill)
    for _, d in ipairs(f.round) do d:SetSize(h, h); d:SetShown(pill) end
    f.mid:ClearAllPoints()
    f.mid:SetPoint("TOPLEFT", f, "TOPLEFT", h / 2, 0); f.mid:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -h / 2, 0)
    f.mid:SetShown(pill)
    f.t = 0
    f:SetAlpha(0)
    f:Show()
end
-- true when it flashed: switched on, and the bar is there to flash
function addon.CompassArrived(bar)
    local db = DB()
    if not (db and db.compassArrive == true and bar and bar:IsShown()) then return false end
    Flash(bar)
    if PlaySound then pcall(PlaySound, (_G.SOUNDKIT and _G.SOUNDKIT.MAP_PING) or 3175, "Master") end
    return true
end

--------------------------------------------------------------------------------
-- Closing in (compassGlow, on to start with): the place I am heading for glows and grows over the last stretch, and pulses
-- faster the nearer I get
--------------------------------------------------------------------------------
local NEAR = 60            -- yards

-- is this marker somewhere I am going (and not a person, a lesser quest or my body)?
local function Heading(info)
    local who = info and info.who
    if not who then return false end
    return who == "Next stop" or who == "Focused quest" or who == "My pin" or who:find(" target$") ~= nil
end

-- how far in I am: 0 at the edge of the stretch, 1 on the spot; nil when further off
function addon.CompassCloseness(yards)
    if not yards or yards >= NEAR then return nil end
    return 1 - math.max(0, yards) / NEAR
end

-- near: from CompassCloseness, or nil to put the marker back as it was
local function Glow(m, near)
    if not near then
        if m.glowOn then
            m.glowOn = false
            m.glow:Hide()
            m.icon:SetSize(16, 16)
        end
        return
    end
    if not m.glow then
        m.glow = m:CreateTexture(nil, "ARTWORK")
        m.glow:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
        m.glow:SetVertexColor(1, 0.82, 0.2, 1)
        m.glow:SetBlendMode("ADD")
        m.glow:SetPoint("CENTER")
    end
    local beat = math.abs(math.sin((GetTime and GetTime() or 0) * (3 + 5 * near)))
    local size = 14 + 16 * near + 4 * beat
    m.glow:SetSize(size, size)
    m.glow:SetAlpha(0.2 + 0.25 * near + 0.25 * beat)
    m.glow:Show()
    local icon = 16 + 8 * near
    m.icon:SetSize(icon, icon)
    m.glowOn = true
end

-- drawn: the markers on the bar now, most important first: { { marker =, source =, offset = }, ... }
-- a source is { instance, x, y, colour, letter, raid icon, { who =, name =, wp = } }
function addon.CompassDraw(bar, drawn, facing, px, py)
    local db = DB()
    local half = bar:GetWidth() / 2 - 8
    if not bar.menuReady then bar.menuReady = true; bar:SetScript("OnMouseUp", Clicked) end
    Directions(bar, facing, half)
    -- the tooltip's list and the places already written under: kept and filled again (twenty redraws a second)
    local list, pool, written = bar.tipList, bar.tipPool, bar.written
    if not list then
        list, pool, written = {}, {}, {}
        bar.tipList, bar.tipPool, bar.written = list, pool, written
    end
    local count, taken = 0, 0
    local glowed = false                -- one marker at a time: the most important place I am heading for
    for _, d in ipairs(drawn) do
        local m, s = d.marker, d.source
        Prepare(bar, m)
        local info = s[7]
        local yards = (px and s[2]) and math.sqrt((s[2] - px) ^ 2 + (s[3] - py) ^ 2) or nil
        m.offset = d.offset
        count = count + 1
        local entry = pool[count]
        if not entry then entry = { kept = {} }; pool[count] = entry end
        entry.offset = d.offset
        if info then
            local k = entry.kept
            k.who, k.name, k.wp, k.yards = info.who, info.name, info.wp, yards
            entry.info = k
        else
            entry.info = nil
        end
        list[count] = entry
        -- icons: only on markers that are not already a person or a letter
        local pill = bar.pillOn == true
        m.dist:ClearAllPoints(); m.dist:SetPoint("TOP", m, "BOTTOM", 0, pill and -4 or -1)
        local kind = info and not s[5] and not s[6] and (db.compassIcons == true or pill)
            and (PickedKind(info.wp) or addon.CompassKind(info.name, info.wp and info.wp.quests) or info.kind)
        local item = kind == "use" and info.icon          -- "use this here": the item's own picture
        if item or (kind and ICON[kind]) then
            m.tex:SetColorTexture(0, 0, 0, 0)
            m.icon:SetTexture(item or ICON[kind])
            if item then m.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) else m.icon:SetTexCoord(0, 1, 0, 1) end
            m.icon:Show()
            m:SetSize(16, 18)
        end
        -- a lesser quest (ForeverLazyCompass): a thin tick (a small dot on the pill), so it never buries what matters
        if info and info.kind == "more" then
            m.icon:Hide()
            if pill then
                m.tex:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask"); m.tex:SetVertexColor(s[4][1], s[4][2], s[4][3], 0.9)
                m.tex:ClearAllPoints(); m.tex:SetSize(6, 6); m.tex:SetPoint("CENTER")
                m:SetSize(8, 18)
            else
                m.tex:SetColorTexture(s[4][1], s[4][2], s[4][3], 0.85)
                m:SetSize(4, 18)
            end
        end
        -- the next stop on the pill without a quest picture of its own: a diamond
        local service = info and info.wp and info.wp.serviceIcon
        if pill and info and info.who == "Next stop" and not service and not (kind and ICON[kind]) then
            m.tex:SetColorTexture(0, 0, 0, 0)
            m.icon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
            if SetRaidTargetIconTexture then SetRaidTargetIconTexture(m.icon, 3) end
            m.icon:Show()
            m:SetSize(16, 18)
        end
        -- where a guard sent me: the picture of what I asked for, whatever the icons option says
        if service then
            m.tex:SetColorTexture(0, 0, 0, 0)
            m.icon:SetTexture(service)
            m.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            m.icon:Show()
            m:SetSize(18, 18)
        end
        -- a spot I typed or dropped myself: its own flag, so it is never mistaken for the plan's markers
        if info and not service and (info.who == "My pin" or (info.wp and info.wp.typed)) then
            m.tex:SetColorTexture(0, 0, 0, 0)
            m.icon:SetTexture("Interface\\AddOns\\" .. tostring(ADDON) .. "\\media\\waypoint")
            m.icon:SetTexCoord(0, 1, 0, 1)
            m.icon:Show()
            m:SetSize(20, 20)
        end        -- the tombstone does not wait for the icons option: it is the only thing on the bar then
        if info and info.kind == "corpse" then
            m.tex:SetColorTexture(0, 0, 0, 0)
            m.icon:SetTexture(TOMBSTONE)
            m.icon:SetTexCoord(0, 1, 0, 1)
            m.icon:Show()
            m:SetSize(18, 18)
        end
        -- the spirit healer beside my body
        if info and info.kind == "healer" then
            m.tex:SetColorTexture(0, 0, 0, 0)
            m.icon:SetTexture("Interface\\Icons\\Spell_Holy_Resurrection")
            m.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            m.icon:Show()
            m:SetSize(18, 18)
        end
        local near = db.compassGlow == true and not glowed and Heading(info) and addon.CompassCloseness(yards) or nil
        if near then glowed = true end
        Glow(m, near)
        local text = ""
        if (db.compassDistance == true or (info and (info.kind == "corpse" or info.kind == "healer"))) and yards then
            local room = true
            for i = 1, taken do if math.abs(written[i] - d.offset) < LABEL_ROOM then room = false end end
            if room then
                taken = taken + 1
                written[taken] = d.offset
                text = addon.CompassDistance(yards, db.units)
            end
        end
        m.dist:SetText(text)
    end
    for i = #list, count + 1, -1 do list[i] = nil end
    bar.drawn = list
    -- the markers move as I turn: keep the tooltip right, and drop it when its marker has gone
    if bar.hover then
        local still = false
        for _, d in ipairs(drawn) do if d.marker == bar.hover then still = true end end
        if still then ShowTip(bar, bar.hover) else bar.hover = nil; if GameTooltip then GameTooltip:Hide() end end
    end
end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["CompassExtras.lua"] = true end end
