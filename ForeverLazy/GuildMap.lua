-- Guild members on the map: those in my guild who run Forever Lazy, TrueNorth or BoxerUI, and have this switched on too, show as
-- class-coloured dots on the world map and the minimap. Off to start with, and it goes both ways: turning it on also shows me to
-- them. Positions go to the guild only, and are forgotten after a minute and a half of silence. Nothing inside dungeons (the game
-- gives no position there). Guild members sharing their place with OpenMap show too, and see me
-- while this is on (in OpenMap's own message, to the guild only). If it starts to error it unticks itself. Shared: the original lives in ForeverLazy\, tools\sync_compass.ps1 copies it into TrueNorth\.
local ADDON, ns = ...
local addon = ns.addon

local PREFIX = "FLGM"
local OPENMAP, OM_STALE = "OpenMapLoc", 150          -- OpenMap sends once a minute when standing still
local EVERY, HEARTBEAT, STALE = 4, 45, 90           -- seconds: a look at where I am, a send even when still, then forgotten
local OM_EVERY = 15                                  -- OpenMap expects far fewer
local DOT = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

local G = {}
addon.GuildMap = G
local members = {}                                   -- name -> { map, x, y, class, at }
local worldRef, miniRef, worldPins, miniPins = {}, {}, {}, {}
local lastSent, lastAt, sharing = nil, 0, false
local omAt = -OM_EVERY
-- my own messages come back to me from the guild channel, and the name on them is not always the one UnitName gives
-- (a surname, for one). So a message that is word for word one I sent tells me which name is mine.
local said, mine = {}, {}

local function Lib(name) return LibStub and LibStub(name, true) end
local function Short(name) return (tostring(name or ""):match("^([^%-]+)")) end

-- "P:map:x:y:CLASS" (x and y from 0 to 1), "X" I stopped, "?" who is out there. Anything else is thrown away
function G.Parse(msg)
    msg = tostring(msg or "")
    if msg == "X" or msg == "?" then return msg end
    local map, x, y, class = msg:match("^P:(%d+):([%d%.]+):([%d%.]+):(%u+)$")
    map, x, y = tonumber(map), tonumber(x), tonumber(y)
    if not (map and x and y) or x > 1 or y > 1 or #class > 12 then return nil end
    return "P", map, x, y, class
end
function G.Compose(map, x, y, class) return string.format("P:%d:%.4f:%.4f:%s", map, x, y, class) end

-- OpenMap's "L1 map x y class level" (tab-separated) and "L0" (stopped). Its hellos and the rest are not for us
function G.ParseOpenMap(msg)
    msg = tostring(msg or "")
    if msg == "L0" then return "X" end
    local map, x, y, class = msg:match("^L1\t(%d+)\t([%d%.]+)\t([%d%.]+)\t(%u*)")
    map, x, y = tonumber(map), tonumber(x), tonumber(y)
    if not (map and x and y) or x > 1 or y > 1 or #class > 12 then return nil end
    return "P", map, x, y, class ~= "" and class or "PRIEST"
end

-- only one of the three addons does this, whichever has it switched on first (BoxerUI loads first, so it wins)
local function Mine()
    local db = addon.GetDB()
    if not (db and db.guildMap) then return false end
    if _G.ForeverGuildMapOwner == nil then _G.ForeverGuildMapOwner = ADDON end
    return _G.ForeverGuildMapOwner == ADDON
end

local function Send(msg, prefix)
    if not (IsInGuild and IsInGuild()) then return end
    if C_ChatInfo and C_ChatInfo.SendAddonMessage then pcall(C_ChatInfo.SendAddonMessage, prefix or PREFIX, msg, "GUILD") end
end
local function Stop() Send("X"); Send("L0", OPENMAP) end

local function Here()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return nil end
    local ok, map, x, y = pcall(function()
        local m = C_Map.GetBestMapForUnit("player")
        local p = m and C_Map.GetPlayerMapPosition(m, "player")
        if not p then return nil end
        local px, py = p:GetXY()
        if px == 0 and py == 0 then return nil end
        return m, px, py
    end)
    if ok then return map, x, y end
end

function G.Tell(now, force)
    if not Mine() then return end
    local map, x, y = Here()
    if not map then
        if lastSent and lastSent ~= "X" then Stop(); lastSent = "X" end
        return
    end
    local _, class = UnitClass("player")
    local msg = G.Compose(map, x, y, class or "PRIEST")
    if force or msg ~= lastSent or now - lastAt >= HEARTBEAT then
        said[#said + 1] = msg; if #said > 8 then table.remove(said, 1) end
        Send(msg); lastSent, lastAt = msg, now
        if not force and now - omAt < OM_EVERY then return end
        omAt = now
        local level = UnitLevel and tonumber((UnitLevel("player"))) or 0
        Send(string.format("L1\t%d\t%.4f\t%.4f\t%s\t%d", map, x, y, class or "PRIEST", level), OPENMAP)
    end
end

local function Tooltip(self)
    local m = members[self.who]
    if not (m and GameTooltip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[m.class]
    GameTooltip:AddLine(self.who, c and c.r or 1, c and c.g or 1, c and c.b or 1)
    local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(m.map)
    if info and info.name then GameTooltip:AddLine(info.name, 1, 1, 1) end
    GameTooltip:AddLine(m.om and "Guild member (OpenMap)" or "Guild member", 0.25, 1, 0.25)
    GameTooltip:Show()
end

local function Pin(pool, who, size)
    local f = pool[who]
    if not f then
        f = CreateFrame("Frame", nil, UIParent)
        f:SetSize(size, size)
        f.ring = f:CreateTexture(nil, "BORDER")
        f.ring:SetPoint("TOPLEFT", -2, 2); f.ring:SetPoint("BOTTOMRIGHT", 2, -2)
        f.ring:SetTexture(DOT); f.ring:SetVertexColor(0.25, 1, 0.25, 1)          -- green ring: guild
        f.dot = f:CreateTexture(nil, "ARTWORK")
        f.dot:SetAllPoints(); f.dot:SetTexture(DOT)
        f:EnableMouse(true)
        f:SetScript("OnEnter", Tooltip)
        f:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        pool[who] = f
    end
    f.who = who
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[members[who].class]
    f.dot:SetVertexColor(c and c.r or 1, c and c.g or 1, c and c.b or 1, 1)
    return f
end

function G.Draw()
    local hbd, pins = Lib("HereBeDragons-2.0"), Lib("HereBeDragons-Pins-2.0")
    if not (hbd and pins) then return end
    pcall(pins.RemoveAllWorldMapIcons, pins, worldRef)
    pcall(pins.RemoveAllMinimapIcons, pins, miniRef)
    if not Mine() then return end
    -- OpenMap, when I run it too, already puts its own people on the world map
    local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    local ownMap = loaded and loaded("OpenMap")
    for who, m in pairs(members) do
        local ok, x, y, inst = pcall(hbd.GetWorldCoordinatesFromZone, hbd, m.x, m.y, m.map)
        if not ok then
            G.Fail(x)
            if not Mine() then return end
        elseif x then
            if not (m.om and ownMap) then
                local done, err = pcall(pins.AddWorldMapIconWorld, pins, worldRef, Pin(worldPins, who, 10), inst, x, y, _G.HBD_PINS_WORLDMAP_SHOW_CONTINENT or 2)
                if not done then G.Fail(err) end
            end
            local done, err = pcall(pins.AddMinimapIconWorld, pins, miniRef, Pin(miniPins, who, 8), inst, x, y, true, false)
            if not done then G.Fail(err) end
            if not Mine() then return end
        end
    end
end

function G.Members() return members end

function G.Prune(now)
    local gone = false
    for who, m in pairs(members) do
        if now - m.at > (m.om and OM_STALE or STALE) then members[who] = nil; gone = true end
    end
    return gone
end

function G.Heard(msg, sender, now)
    if not Mine() then return end
    local who = Short(sender)
    if not who or who == UnitName("player") or mine[who] then return end
    for _, own in ipairs(said) do
        if msg == own then
            mine[who] = true
            if members[who] then members[who] = nil; G.Draw() end
            return
        end
    end
    local kind, map, x, y, class = G.Parse(msg)
    if kind == "?" then
        -- someone just arrived: tell them where I am, a little later so a big guild does not answer all at once
        if C_Timer then C_Timer.After(1 + math.random() * 5, function() G.Tell(GetTime(), true) end) end
    elseif kind == "X" then
        members[who] = nil; G.Draw()
    elseif kind == "P" then
        members[who] = { map = map, x = x, y = y, class = class, at = now }
        G.Draw()
    end
end

function G.HeardOpenMap(msg, sender, now)
    if not Mine() then return end
    local who = Short(sender)
    if not who or who == UnitName("player") or mine[who] then return end
    local kind, map, x, y, class = G.ParseOpenMap(msg)
    local had = members[who]
    if had and not had.om and now - had.at <= STALE then return end     -- ours is fresher, leave it
    if kind == "X" then
        if had then members[who] = nil; G.Draw() end
    elseif kind == "P" then
        members[who] = { map = map, x = x, y = y, class = class, at = now, om = true }
        G.Draw()
    end
end

-- the switch was flipped (or the game just started)
function G.Refresh()
    local on = Mine()
    if on and not sharing then
        sharing = true
        Send("?"); G.Tell(GetTime(), true)
    elseif not on and sharing then
        sharing = false
        Stop(); lastSent = nil
        if _G.ForeverGuildMapOwner == ADDON then _G.ForeverGuildMapOwner = nil end
        for who in pairs(members) do members[who] = nil end
    end
    G.Draw()
end

-- if it starts to error, it switches itself off: better no dots than a screen of errors
local MAX_ERRORS, errors = 3, 0
function G.Fail(err)
    G.lastError = tostring(err)
    errors = errors + 1
    if errors < MAX_ERRORS then return end
    errors = 0
    local db = addon.GetDB()
    if db then db.guildMap = false end
    sharing, lastSent = false, nil
    pcall(Stop)
    if _G.ForeverGuildMapOwner == ADDON then _G.ForeverGuildMapOwner = nil end
    for who in pairs(members) do members[who] = nil end
    pcall(function()
        local pins = Lib("HereBeDragons-Pins-2.0")
        pins:RemoveAllWorldMapIcons(worldRef)
        pins:RemoveAllMinimapIcons(miniRef)
    end)
    if addon.Print then pcall(addon.Print, "guild members on the map kept erroring, so it is switched off. Tick it again to retry.") end
    if addon.RefreshOptions then pcall(addon.RefreshOptions) end
end
local function Guard(fn)
    return function(...)
        local ok, err = pcall(fn, ...)
        if not ok then G.Fail(err) end
    end
end
for _, name in ipairs({ "Tell", "Draw", "Heard", "HeardOpenMap", "Refresh" }) do G[name] = Guard(G[name]) end

if CreateFrame then
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX)
        pcall(C_ChatInfo.RegisterAddonMessagePrefix, OPENMAP) end
    local f = CreateFrame("Frame")
    for _, e in ipairs({ "CHAT_MSG_ADDON", "PLAYER_ENTERING_WORLD" }) do pcall(f.RegisterEvent, f, e) end
    f:SetScript("OnEvent", function(_, event, prefix, msg, channel, sender)
        if event == "CHAT_MSG_ADDON" then
            if channel ~= "GUILD" then return end          -- the guild only, whoever sends it
            if prefix == PREFIX then G.Heard(msg, sender, GetTime())
            elseif prefix == OPENMAP then G.HeardOpenMap(msg, sender, GetTime()) end
        elseif C_Timer then
            C_Timer.After(10, function() if addon.GetDB() then G.Refresh() end end)
        end
    end)
    local acc, tick = 0, 0
    f:SetScript("OnUpdate", function(_, dt)
        acc, tick = acc + (dt or 0), tick + (dt or 0)
        if tick < 1 then return end
        tick = 0
        if not addon.GetDB() then return end
        if Mine() ~= sharing then G.Refresh() end          -- the switch was flipped somewhere
        if acc < EVERY then return end
        acc = 0
        if not sharing then return end
        G.Tell(GetTime())
        if G.Prune(GetTime()) then G.Draw() end
    end)
end
