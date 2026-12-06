-- Service markers on the map: flight masters, innkeepers, repair vendors, mailboxes, bankers, auctioneers, trainers and stable
-- masters, on the world map (the zone I am in and the one I am looking at) and on the minimap. Every kind is off until I tick it
-- (options, Quests and map, Services on the map). Click a marker to point the arrow there. The lists are the ones the
-- /lazy inn, /lazy repair ... commands use (Services.lua). Pointing at the nearest one is still those commands' job.
local ADDON, ns = ...
local L = ns.L
local addon = ns.addon
local api = ns.api

local MAX_WORLD, MAX_MINI, MINI_RANGE = 250, 40, 450          -- the most markers, and how far (yards) the minimap's reach
local SIZE_WORLD, SIZE_MINI = 14, 12
local TRACK = "Interface\\Minimap\\Tracking\\"

local KINDS = {
    { key = "flight",       label = "Flight masters",      icon = "FlightMaster" },
    { key = "inn",          label = "Innkeepers",          icon = "Innkeeper" },
    { key = "repair",       label = "Repair vendors",      icon = "Repair" },
    { key = "mailbox",      label = "Mailboxes",           icon = "Mailbox" },
    { key = "bank",         label = "Bankers",             icon = "Banker" },
    { key = "ah",           label = "Auctioneers",         icon = "Auctioneer" },
    { key = "classtrainer", label = "My class trainer",    icon = "Class" },
    { key = "professions",  label = "Profession trainers", icon = "Profession" },
    { key = "stable",       label = "Stable masters",      icon = "StableMaster" },
}
addon.MapServiceKinds = KINDS

local function DB() return addon.GetDB() end
local function Wanted(key)
    local db = DB()
    return db and db.mapServices and db.mapServices[key] == true or false
end
local function AnyWanted()
    for _, k in ipairs(KINDS) do if Wanted(k.key) then return true end end
    return false
end
function addon.MapServiceOn(key) return Wanted(key) end
function addon.MapServiceSet(key, on)
    local db = DB()
    if not db then return end
    db.mapServices = db.mapServices or {}
    db.mapServices[key] = on and true or nil
    if addon.MapServicesRefresh then addon.MapServicesRefresh() end
end

--------------------------------------------------------------------------------
-- Where they are (worked out once for each kind: the lists do not change while I play)
--------------------------------------------------------------------------------
local places = {}
local function PlacesOf(key)
    if places[key] then return places[key] end
    if not api.ServiceIds then return {} end
    local ids, object, QDB = api.ServiceIds(key)
    if not ids or #ids == 0 then return {} end                -- not loaded yet: ask again next time
    local out = {}
    for _, id in ipairs(ids) do
        local ok = true
        if not object then ok = QDB.IsFriendlyToPlayer(QDB.QueryNPCSingle(id, "friendlyToFaction")) end
        if ok then
            local spots = {}
            if object then api.AddObjects(spots, { id }) else api.AddNpcs(spots, { id }) end
            local name, sub
            if object then name = QDB.QueryObjectSingle(id, "name")
            else name, sub = QDB.QueryNPCSingle(id, "name"), QDB.QueryNPCSingle(id, "subName") end
            for _, s in ipairs(spots) do out[#out + 1] = { key = key, name = name or "?", sub = sub, spot = s } end
        end
    end
    places[key] = out
    return out
end

-- The markers to draw on the zones in "zones" ({ [uiMapId] = true }). People of one kind standing together share a marker.
-- list: { { key =, name =, sub =, spot = } }  ->  { { key =, spot =, lines = { "name, title", ... } } }
local function Gather(list, zones, into, seen)
    for _, p in ipairs(list) do
        local s = p.spot
        if zones[s.uiMapId] then
            local cell = p.key .. ":" .. s.uiMapId .. ":" .. math.floor(s.zx * 120) .. ":" .. math.floor(s.zy * 120)
            local m = seen[cell]
            if not m then
                m = { key = p.key, spot = s, lines = {}, said = {} }
                seen[cell] = m
                into[#into + 1] = m
            end
            local line = (p.sub and p.sub ~= "") and (p.name .. ", " .. p.sub) or p.name
            if not m.said[line] then m.said[line] = true; m.lines[#m.lines + 1] = line end
        end
    end
    return into
end
addon.MapServiceGather = Gather                                                 -- for the offline tests

--------------------------------------------------------------------------------
-- Drawing
--------------------------------------------------------------------------------
local hbdp = LibStub and LibStub("HereBeDragons-Pins-2.0", true)
local hbd = api.hbd
local OWNER = { name = "ForeverLazyServices" }
local worldFrames, miniFrames = {}, {}
local info = {}
for _, k in ipairs(KINDS) do info[k.key] = k end

local function Go(m)
    if not addon.AddWaypointZone then return end
    local wps = DB().waypoints
    for i = #wps, 1, -1 do if wps[i].service then table.remove(wps, i) end end
    local s = m.spot
    addon:AddWaypointZone(s.uiMapId, s.zx, s.zy, L(info[m.key].label) .. ": " .. m.lines[1])
    local w = DB().waypoints[1]
    if w then w.service = true; w.detail = m.lines[1] end
    if addon.RefreshOptions then addon.RefreshOptions() end
end

local function Frame(pool, i)
    local f = pool[i]
    if f then return f end
    f = CreateFrame("Frame", nil, UIParent)
    f.tex = f:CreateTexture(nil, "OVERLAY")
    f.tex:SetAllPoints()
    f:EnableMouse(true)
    f:SetScript("OnEnter", function(self)
        local m = self.marker
        if not m then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L(info[m.key].label), 1, 0.82, 0)
        for n = 1, math.min(6, #m.lines) do GameTooltip:AddLine(m.lines[n], 1, 1, 1) end
        if #m.lines > 6 then GameTooltip:AddLine("+" .. (#m.lines - 6) .. " more", 0.7, 0.7, 0.7) end
        GameTooltip:AddLine(L("Click: point the compass here"), 0.5, 1, 0.5)
        GameTooltip:AddLine(L("Forever Lazy"), 0.5, 0.5, 0.5)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f:SetScript("OnMouseUp", function(self, button) if button == "LeftButton" and self.marker then pcall(Go, self.marker) end end)
    f:Hide()
    pool[i] = f
    return f
end

local function Clear()
    if not hbdp then return end
    pcall(hbdp.RemoveAllWorldMapIcons, hbdp, OWNER)
    pcall(hbdp.RemoveAllMinimapIcons, hbdp, OWNER)
    for _, f in ipairs(worldFrames) do f:Hide() end
    for _, f in ipairs(miniFrames) do f:Hide() end
end

local function Zones()
    local zones = {}
    local mine = hbd and hbd:GetPlayerZone()
    if mine then zones[mine] = true end
    local viewed = WorldMapFrame and WorldMapFrame:IsShown() and WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
    if viewed then zones[viewed] = true end
    return zones, mine
end

local drawnAt
local function Draw()
    if not hbdp then return end
    Clear()
    if not AnyWanted() then return end
    if DB().mapMarksHidden then return end                     -- the button on the world map (QuestMap.lua)
    local zones = Zones()
    local markers, seen = {}, {}
    for _, k in ipairs(KINDS) do
        if Wanted(k.key) then Gather(PlacesOf(k.key), zones, markers, seen) end
    end
    local scale = math.max(0.5, math.min(2, tonumber(DB().questMapScale) or 1))
    local px, py, pinst
    if hbd then px, py, pinst = hbd:GetPlayerWorldPosition() end
    drawnAt = { x = px, y = py, inst = pinst }
    local near = {}
    for i, m in ipairs(markers) do
        if i > MAX_WORLD then break end
        local f = Frame(worldFrames, i)
        f.marker = m
        f.tex:SetTexture(TRACK .. info[m.key].icon)
        f:SetSize(SIZE_WORLD * scale, SIZE_WORLD * scale)
        pcall(hbdp.AddWorldMapIconMap, hbdp, OWNER, f, m.spot.uiMapId, m.spot.zx, m.spot.zy)
    end
    for _, m in ipairs(markers) do
        if px and m.spot.instance == pinst then
            local d = (m.spot.x - px) ^ 2 + (m.spot.y - py) ^ 2
            if d < MINI_RANGE ^ 2 then near[#near + 1] = { m = m, d = d } end
        end
    end
    table.sort(near, function(a, b) return a.d < b.d end)
    for i = 1, math.min(MAX_MINI, #near) do
        local m = near[i].m
        local f = Frame(miniFrames, i)
        f.marker = m
        f.tex:SetTexture(TRACK .. info[m.key].icon)
        f:SetSize(SIZE_MINI * scale, SIZE_MINI * scale)
        pcall(hbdp.AddMinimapIconMap, hbdp, OWNER, f, m.spot.uiMapId, m.spot.zx, m.spot.zy, false, false)
    end
end

local pending
local function Later(delay)
    if pending then return end
    if not (C_Timer and C_Timer.After) then pcall(Draw); return end
    pending = true
    C_Timer.After(delay or 1, function() pending = false; pcall(Draw) end)
end
function addon.MapServicesRefresh() Later(0.1) end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "SKILL_LINES_CHANGED" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function() if AnyWanted() then Later(6) end end)
-- the minimap's markers are the ones near me: look again once I have moved a fair way (or none could be drawn yet)
local since = 0
ev:SetScript("OnUpdate", function(_, dt)
    since = since + (dt or 0)
    if since < 15 then return end
    since = 0
    if not AnyWanted() then return end
    local x, y, inst
    if hbd then x, y, inst = hbd:GetPlayerWorldPosition() end
    if not drawnAt or not (x and drawnAt.x) or inst ~= drawnAt.inst or (x - drawnAt.x) ^ 2 + (y - drawnAt.y) ^ 2 > 100 ^ 2 then Later(0.1) end
end)
if WorldMapFrame and WorldMapFrame.HookScript then
    pcall(WorldMapFrame.HookScript, WorldMapFrame, "OnShow", function() if AnyWanted() then Later(0.2) end end)
end
if WorldMapFrame and hooksecurefunc and WorldMapFrame.OnMapChanged then
    pcall(hooksecurefunc, WorldMapFrame, "OnMapChanged", function() if WorldMapFrame:IsShown() and AnyWanted() then Later(0.4) end end)
end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["Townsfolk.lua"] = true end end
