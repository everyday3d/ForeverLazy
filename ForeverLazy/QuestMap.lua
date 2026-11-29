-- The quest map: where my quests' mobs, items and objects are, drawn on the world map and the minimap, like Questie does.
--   shaded area        where to kill or collect, with a bright edge: one big one for each quest, each quest in its own
--                      colour, like the game's own quest areas (Questie's "Blizzard" look)
--   green dot          click this on the ground
--   yellow !           a quest I can pick up here (this zone)                     yellow ?   a finished quest to hand in
-- Mobs get no pins of their own. Hover a pin, or anywhere in an area, for the quest and what is left. Finished objectives
-- are not drawn. Own pins, separate from the route and arrow pins.
--   /lazy questmap on|off   everything      /lazy questmap objectives|areas|givers on|off
local ADDON, ns = ...
local L = ns.L
local addon = ns.addon
local api = ns.api
local data = ns.data
local DS = ns.dataset
local Print = addon.Print

local hbdp = LibStub and LibStub("HereBeDragons-Pins-2.0", true)
local hbd = api and api.hbd
local OWNER = { name = "ForeverLazyQuestMap" }          -- its own owner, so the route pins refreshing never wipe these

local function DB() return addon.GetDB() end
local function Wants(kind)
    local db = DB()
    if not db or db.questMap == false then return false end
    if kind == "objectives" then return db.questMapObjectives ~= false end
    if kind == "givers" then return db.questMapGivers ~= false end
    if kind == "areas" then return db.questMapAreas ~= false end
    return true
end

local TEX = {
    give = "Interface\\GossipFrame\\AvailableQuestIcon",
    turnin = "Interface\\GossipFrame\\ActiveQuestIcon",
}
local MAX_WORLD, MAX_MINI = 600, 70
local MAX_AREAS = 40                                     -- the most outlines drawn at once
-- the most spots taken for one objective in one zone. Mob spots only shape an outline, so they all count; things on the
-- ground are each a place to click
local PER_ZONE, PER_ZONE_OBJECT = 600, 150
-- pin sizes (times the "Pin size" slider): small, so they do not cover the map
local SIZE_WORLD = { give = 14, turnin = 14, object = 7, other = 10 }
local SIZE_MINI = { object = 6, other = 9 }
local DOT = "Interface\\CharacterFrame\\TempPortraitAlphaMask"       -- a white disc
local CELL = 70                                          -- spots closer than 1/70 of a zone map share one pin
local CELL_OBJECT = 160                                  -- ground objects are kept apart more finely
--------------------------------------------------------------------------------
-- Click a pin or an outline: the arrow points there (for an outline, at a mob spot near its middle)
--------------------------------------------------------------------------------
local function PointArrowAt(f)
    local c = f.cell
    if not (c and c.uiMapId and addon.AddWaypointZone) then return end
    local db = DB()
    -- a spot set by an earlier click goes away, so clicks do not pile up
    for i = #db.waypoints, 1, -1 do
        if db.waypoints[i].questMapPin then table.remove(db.waypoints, i) end
    end
    local title = c.info and c.info[1] or "Quest spot"
    -- the waypoint made here carries its area so the arrow can name it
    local area = c.area
    addon:AddWaypointZone(c.uiMapId, c.zx, c.zy, title)
    if db.waypoints[1] then db.waypoints[1].questMapPin = true; db.waypoints[1].area = area end
    if addon.RefreshOptions then addon.RefreshOptions() end
end

local function OnEnterPin(self)
    if not self.info then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    for n, line in ipairs(self.info) do
        if n == 1 then GameTooltip:AddLine(line, 1, 0.82, 0) else GameTooltip:AddLine(line, 1, 1, 1, true) end
    end
    local area = self.cell and self.cell.area
    if area and not (DB() and DB().showAreas == false) then GameTooltip:AddLine(area, 0.7, 0.85, 1) end
    GameTooltip:AddLine(L("Click: point the arrow here"), 0.5, 1, 0.5)
    GameTooltip:AddLine(L("Forever Lazy"), 0.5, 0.5, 0.5)
    GameTooltip:Show()
end

--------------------------------------------------------------------------------
-- Pins (frames are reused)
--------------------------------------------------------------------------------
local worldFrames, miniFrames = {}, {}
local function Frame(pool, i, size)
    local f = pool[i]
    if f then return f end
    f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(size, size)
    f.tex = f:CreateTexture(nil, "OVERLAY")
    f.tex:SetAllPoints()
    f:EnableMouse(true)
    f:SetScript("OnEnter", OnEnterPin)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f:SetScript("OnMouseUp", function(self, button) if button == "LeftButton" then pcall(PointArrowAt, self) end end)
    f:Hide()
    pool[i] = f
    return f
end

-- how a pin looks: a ground object is a small green dot with a dark edge, everything else is an icon. Frames are reused, so
-- everything one look sets is set again by the other
local function Style(f, kind)
    f.tex:ClearAllPoints()
    if kind == "object" then
        if not f.ring then
            f.ring = f:CreateTexture(nil, "ARTWORK")
            f.ring:SetAllPoints()
            f.ring:SetTexture(DOT)
            f.ring:SetVertexColor(0, 0, 0, 0.9)
        end
        f.ring:Show()
        f.tex:SetPoint("TOPLEFT", 1.2, -1.2); f.tex:SetPoint("BOTTOMRIGHT", -1.2, 1.2)
        f.tex:SetTexture(DOT)
        f.tex:SetVertexColor(0.3, 1, 0.45, 1)
    else
        if f.ring then f.ring:Hide() end
        f.tex:SetAllPoints()
        f.tex:SetTexture(TEX[kind])
        f.tex:SetVertexColor(1, 1, 1, 1)
    end
    f.tex:SetAlpha(1)
end

-- the outlines on the world map. Each corner is its own small frame placed by the map, and a line runs from each corner to
-- the next, so the outline stays right however the map is zoomed or stitched. Hovering a corner or near it shows the quest
local cornerFrames = {}
local function CornerFrame(i)
    local f = cornerFrames[i]
    if f then return f end
    f = CreateFrame("Frame", nil, UIParent)
    f:SetSize(18, 18)
    f.shadow = f:CreateLine(nil, "ARTWORK")
    f.shadow:SetThickness(5)
    f.line = f:CreateLine(nil, "OVERLAY")
    f.line:SetThickness(2.5)
    f:EnableMouse(true)
    f:SetScript("OnEnter", OnEnterPin)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f:SetScript("OnMouseUp", function(self, button) if button == "LeftButton" then pcall(PointArrowAt, self) end end)
    f:Hide()
    cornerFrames[i] = f
    return f
end

-- The shading. WoW has no way to fill a shape, but a texture's four corners can be moved, which makes it a triangle, and
-- triangles from the middle of an area to each of its sides fill it
-- colours that are easy to tell apart, blue first
local PALETTE = {
    { 0.20, 0.55, 1.00 },    -- blue
    { 1.00, 0.55, 0.10 },    -- orange
    { 0.85, 0.30, 1.00 },    -- purple
    { 0.25, 0.90, 0.30 },    -- green
    { 1.00, 0.25, 0.25 },    -- red
    { 0.10, 0.95, 0.90 },    -- teal
    { 1.00, 0.92, 0.15 },    -- yellow
    { 1.00, 0.45, 0.72 },    -- pink
    { 0.68, 1.00, 0.10 },    -- lime
    { 0.58, 0.56, 1.00 },    -- lavender
    { 0.85, 0.60, 0.35 },    -- tan
    { 0.92, 0.94, 1.00 },    -- white
}
-- how strong: the see-through inside, the bright edge, the soft band behind it, the inside on the minimap
local FILL_ALPHA, EDGE_ALPHA, GLOW_ALPHA, MINI_FILL = 0.24, 0.95, 0.4, 0.2

-- a colour for each quest on the map, no two alike while there are colours left. A quest keeps its colour as others come
-- and go
local colourOf = {}
local function GiveColours(titles)
    local now, taken, new = {}, {}, {}
    for _, title in ipairs(titles) do
        if not now[title] then
            local i = colourOf[title]
            if i and not taken[i] then now[title] = i; taken[i] = true
            else now[title] = false; new[#new + 1] = title end
        end
    end
    table.sort(new)
    for _, title in ipairs(new) do
        local pick
        for i = 1, #PALETTE do
            if not taken[i] then pick = i; break end
        end
        if not pick then                                    -- more quests than colours: share them out by name
            local h = 0
            for k = 1, #title do h = (h * 33 + title:byte(k)) % 100003 end
            pick = h % #PALETTE + 1
        end
        now[title] = pick; taken[pick] = true
    end
    colourOf = now
    local out = {}
    for title, i in pairs(now) do out[title] = PALETTE[i] end
    return out
end
-- a lighter shade for the edge, a darker one for the band behind it
local function Light(c) return c[1] + (1 - c[1]) * 0.28, c[2] + (1 - c[2]) * 0.28, c[3] + (1 - c[3]) * 0.28 end
local function Dark(c) return c[1] * 0.35, c[2] * 0.35, c[3] * 0.35 end

local function Triangle(t, parent, point, cx, cy, ax, ay, bx, by)
    t:ClearAllPoints()
    t:SetSize(1, 1)
    t:SetPoint("TOPLEFT", parent, point, cx, cy)
    -- each offset is from where that corner of the 1 by 1 texture would be: top left, bottom left, top right, bottom right
    t:SetVertexOffset(1, 0, 0)
    t:SetVertexOffset(2, ax - cx, ay - cy + 1)
    t:SetVertexOffset(3, bx - cx - 1, by - cy)
    t:SetVertexOffset(4, bx - cx - 1, by - cy + 1)
    t:Show()
end

-- textures for triangles, reused. nil where the game cannot move a texture's corners (then there is only the edge)
local function FillTexture(pool, i, parent, colour, alpha)
    local t = pool[i]
    if not t then
        t = parent:CreateTexture(nil, "BACKGROUND")
        if not (t and t.SetVertexOffset) then return nil end
        pool[i] = t
    end
    t:SetColorTexture(colour[1], colour[2], colour[3], alpha)
    return t
end

local worldShapes, worldFill, fillFrame = {}, {}, nil

-- shade the areas on the world map. The shading lies on the map's own canvas, so it zooms and pans with it; the places come
-- from where the map has put the corner frames
local function FillWorld()
    local used = 0
    local canvas = WorldMapFrame and WorldMapFrame.GetCanvas and WorldMapFrame:GetCanvas()
    if canvas and canvas.GetLeft and #worldShapes > 0 then
        local left, top, scale = canvas:GetLeft(), canvas:GetTop(), canvas:GetEffectiveScale()
        if left and top and scale and scale > 0 then
            if not fillFrame then
                fillFrame = CreateFrame("Frame", nil, canvas)
                fillFrame:SetAllPoints(canvas)
            end
            local lowest
            for _, corners in ipairs(worldShapes) do
                local at, mx, my = {}, 0, 0
                corners.poly = nil
                for i, f in ipairs(corners) do
                    local x, y
                    if f:IsShown() and f.GetCenter then x, y = f:GetCenter() end
                    if not x then at = nil; break end
                    local k = f:GetEffectiveScale() / scale
                    at[i] = { x * k - left, y * k - top }
                    mx, my = mx + at[i][1], my + at[i][2]
                    local level = f:GetFrameLevel()
                    lowest = lowest and math.min(lowest, level) or level
                end
                if at and #at >= 3 then
                    corners.poly = at
                    mx, my = mx / #at, my / #at
                    for i = 1, #at do
                        local a, b = at[i], at[i % #at + 1]
                        local t = FillTexture(worldFill, used + 1, fillFrame, corners.colour, FILL_ALPHA)
                        if not t then break end
                        used = used + 1
                        Triangle(t, fillFrame, "TOPLEFT", mx, my, a[1], a[2], b[1], b[2])
                    end
                end
            end
            -- just under the edges, and over the map's art
            if lowest and fillFrame.SetFrameLevel then fillFrame:SetFrameLevel(math.max(0, lowest - 1)) end
        end
    end
    for i = used + 1, #worldFill do worldFill[i]:Hide() end
end

-- a line is only shown when the map has placed both of its ends; the shading follows
local function ShowOutlines()
    for _, f in ipairs(cornerFrames) do
        local to = f.to
        local both = to ~= nil and f:IsShown() and to:IsShown() and true or false
        if f.line then f.line:SetShown(both) end
        if f.shadow then f.shadow:SetShown(both) end
    end
    pcall(FillWorld)
end
--------------------------------------------------------------------------------
-- The shape of an outline
--------------------------------------------------------------------------------
local ASPECT = 1.5          -- a zone map is half as wide again as it is tall: distances are measured in map heights
local JOIN = 0.07           -- the grid used to decide what belongs together: spots up to two squares apart are one area
local PAD = 0.025           -- room between the outermost mobs and the line
local STEP = 0.05           -- a long side gets more corners, so it can be hovered along its length

-- spots in one zone, put into groups that are close together. Generous on purpose: one big area, not many small ones
local function Groups(points)
    local squares, order = {}, {}
    for _, p in ipairs(points) do
        local gx, gy = math.floor(p.zx * ASPECT / JOIN), math.floor(p.zy / JOIN)
        local key = gx .. ":" .. gy
        local sq = squares[key]
        if not sq then sq = { gx = gx, gy = gy }; squares[key] = sq; order[#order + 1] = sq end
        sq[#sq + 1] = p
    end
    local groups = {}
    for _, first in ipairs(order) do
        if not first.done then
            first.done = true
            local group, todo = {}, { first }
            while #todo > 0 do
                local sq = table.remove(todo)
                for _, p in ipairs(sq) do group[#group + 1] = p end
                for dx = -2, 2 do
                    for dy = -2, 2 do
                        local near = squares[(sq.gx + dx) .. ":" .. (sq.gy + dy)]
                        if near and not near.done then near.done = true; todo[#todo + 1] = near end
                    end
                end
            end
            groups[#groups + 1] = group
        end
    end
    table.sort(groups, function(a, b) return #a > #b end)
    -- a few strays far from where most of them are do not get an outline of their own
    local biggest = groups[1] and #groups[1] or 0
    if biggest >= 8 then
        local least = math.max(3, biggest * 0.1)
        for i = #groups, 2, -1 do if #groups[i] < least then table.remove(groups, i) end end
    end
    return groups
end

local function Cross(o, a, b) return (a[1] - o[1]) * (b[2] - o[2]) - (a[2] - o[2]) * (b[1] - o[1]) end

-- the shape a rubber band takes round the points ({ x, y })
local function Hull(pts)
    table.sort(pts, function(a, b) if a[1] == b[1] then return a[2] < b[2] end return a[1] < b[1] end)
    if #pts < 3 then return pts end
    local out = {}
    for i = 1, #pts do
        while #out >= 2 and Cross(out[#out - 1], out[#out], pts[i]) <= 0 do out[#out] = nil end
        out[#out + 1] = pts[i]
    end
    local lower = #out
    for i = #pts - 1, 1, -1 do
        while #out > lower and Cross(out[#out - 1], out[#out], pts[i]) <= 0 do out[#out] = nil end
        out[#out + 1] = pts[i]
    end
    out[#out] = nil
    return out
end

-- the corners of the outline round a group, in zone coordinates
local function Outline(group)
    local raw = {}
    for _, p in ipairs(group) do raw[#raw + 1] = { p.zx * ASPECT, p.zy } end
    local wide = {}
    for _, p in ipairs(Hull(raw)) do
        for k = 0, 11 do
            local a = k * math.pi / 6
            wide[#wide + 1] = { p[1] + math.cos(a) * PAD, p[2] + math.sin(a) * PAD }
        end
    end
    local round = Hull(wide)
    local out = {}
    local function Add(x, y)
        out[#out + 1] = { math.max(0.002, math.min(0.998, x / ASPECT)), math.max(0.002, math.min(0.998, y)) }
    end
    for i = 1, #round do
        local a, b = round[i], round[i % #round + 1]
        local n = math.max(1, math.ceil(math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2) / STEP))
        for j = 0, n - 1 do Add(a[1] + (b[1] - a[1]) * j / n, a[2] + (b[2] - a[2]) * j / n) end
    end
    return out
end

-- the real spot nearest the middle of a group: where a click sends the arrow
local function Middle(group)
    local x, y = 0, 0
    for _, p in ipairs(group) do x, y = x + p.zx, y + p.zy end
    x, y = x / #group, y / #group
    local best, bd
    for _, p in ipairs(group) do
        local d = ((p.zx - x) * ASPECT) ^ 2 + (p.zy - y) ^ 2
        if not bd or d < bd then best, bd = p, d end
    end
    return best
end
addon.QuestMapShapes = { Groups = Groups, Outline = Outline, Middle = Middle }          -- for the offline tests

-- the outlines on the minimap, kept as places in the world and drawn again as I move
local miniAreas, miniLines, miniFill = {}, {}, {}
local function HideMiniOutlines(fromLine, fromFill)
    for i = fromLine or 1, #miniLines do miniLines[i]:Hide() end
    for i = fromFill or 1, #miniFill do miniFill[i]:Hide() end
end
local function Clear()
    if not hbdp then return end
    pcall(hbdp.RemoveAllWorldMapIcons, hbdp, OWNER)
    pcall(hbdp.RemoveAllMinimapIcons, hbdp, OWNER)
    for _, f in ipairs(worldFrames) do f:Hide() end
    for _, f in ipairs(cornerFrames) do f:Hide(); f.to = nil end
    worldShapes = {}
    ShowOutlines()
    for _, f in ipairs(miniFrames) do f:Hide() end
    miniAreas = {}
    HideMiniOutlines()
end

--------------------------------------------------------------------------------
-- What each objective of a quest points at, in the order Questie lists them (creatures, objects, items, kill credit)
--------------------------------------------------------------------------------
local function Refs(qid)
    local out = {}
    local o = data.Field("quests", qid, "objectives")
    if type(o) ~= "table" then return out end
    for _, e in ipairs(o[1] or {}) do if e[1] then out[#out + 1] = { kind = "kill", store = "npcs", ids = { e[1] } } end end
    for _, e in ipairs(o[2] or {}) do if e[1] then out[#out + 1] = { kind = "object", store = "objects", ids = { e[1] } } end end
    for _, e in ipairs(o[3] or {}) do if e[1] then out[#out + 1] = { kind = "collect", store = "items", ids = { e[1] } } end end
    for _, e in ipairs(o[5] or {}) do
        local ids = type(e[1]) == "table" and e[1] or (e[1] and { e[1] })
        if ids then out[#out + 1] = { kind = "kill", store = "npcs", ids = ids } end
    end
    return out
end

local function RefName(ref)
    local id = ref.ids[1]
    return id and data.Field(ref.store, id, "name") or nil
end

-- the level range of the creatures behind an objective (the mobs to kill, or the mobs that drop the item)
local function MobLevelText(ref)
    local npcs = {}
    if ref.store == "npcs" then npcs = ref.ids
    elseif ref.store == "items" then
        for _, id in ipairs(ref.ids) do
            local d = data.Field("items", id, "npcDrops")
            if type(d) == "table" then for _, n in pairs(d) do npcs[#npcs + 1] = n end end
        end
    else return nil end
    local lo, hi
    for i, id in ipairs(npcs) do
        if i > 40 then break end
        local a, b = data.Field("npcs", id, "minLevel"), data.Field("npcs", id, "maxLevel")
        a, b = tonumber(a), tonumber(b or a)
        if a and a > 0 then
            lo = lo and math.min(lo, a) or a
            hi = hi and math.max(hi, b or a) or (b or a)
        end
    end
    if not lo then return nil end
    return lo == hi and ("Mob level " .. lo) or ("Mob levels " .. lo .. "-" .. hi)
end

-- what an objective asks, in plain words: "Kill Young Wolf: 3/10", "Collect Red Burlap Bandana: 1/12" and who drops it
local function ObjectiveLines(ref, o)
    local text = o.text or ""
    local out = {}
    local have, need = tonumber(o.numFulfilled), tonumber(o.numRequired)
    local name = #ref.ids == 1 and RefName(ref) or nil
    local verb = ref.kind == "kill" and "Kill " or ref.kind == "collect" and "Collect " or nil
    -- the game's own words are kept when they are about something else than the thing itself (a kill that counts as another)
    if verb and name and need and need > 0 and text:lower():find(name:lower(), 1, true) then
        out[1] = verb .. name .. ": " .. (have or 0) .. "/" .. need
    else
        out[1] = text
    end
    if ref.store == "items" then
        local from, seen = {}, {}
        local looked = 0
        for _, id in ipairs(ref.ids) do
            local drops = data.Field("items", id, "npcDrops")
            for _, npc in pairs(type(drops) == "table" and drops or {}) do
                looked = looked + 1
                if #from >= 3 or looked > 12 then break end
                local who = data.Field("npcs", npc, "name")
                if who and not seen[who] then seen[who] = true; from[#from + 1] = who end
            end
        end
        if #from > 0 then out[#out + 1] = "  Drops from: " .. table.concat(from, ", ") end
    end
    return out
end

-- spots on the ground (object = true: a thing to click) and spots where mobs are. An item can come from both, and they are
-- gathered apart so a long list of mobs never pushes the objects off the map
local function GatherSpawns(ref)
    local list = {}
    local function Objects(ids)
        if type(ids) ~= "table" or not api.AddObjects then return end
        local got = {}
        pcall(api.AddObjects, got, ids)
        for _, s in ipairs(got) do s.object = true; list[#list + 1] = s end
    end
    if ref.store == "objects" then
        Objects(ref.ids)
    elseif ref.store == "npcs" then
        if api.AddNpcs then pcall(api.AddNpcs, list, ref.ids) end
    elseif ref.store == "items" then
        for _, id in ipairs(ref.ids) do
            Objects(data.Field("items", id, "objectDrops"))
            local npcs = data.Field("items", id, "npcDrops")
            if type(npcs) == "table" and api.AddNpcs then
                local some = {}
                for _, n in pairs(npcs) do
                    if #some >= 40 then break end
                    some[#some + 1] = n
                end
                local got = {}
                pcall(api.AddNpcs, got, some)
                for _, s in ipairs(got) do list[#list + 1] = s end
            end
        end
    end
    return list
end

-- the spots to draw: a limit for each zone (one for the whole list would drop the zone I am in), objects with their own, larger one
local function PickSpots(list)
    local out, count = {}, {}
    for _, s in ipairs(list) do
        local key = tostring(s.uiMapId) .. (s.object and "o" or "n")
        local n = count[key] or 0
        if n < (s.object and PER_ZONE_OBJECT or PER_ZONE) then
            count[key] = n + 1
            out[#out + 1] = s
        end
    end
    return out
end
addon.QuestMapSpots = { Gather = GatherSpawns, Pick = PickSpots }            -- for the offline tests

local spawnCache = {}
local function Spawns(ref)
    local key = ref.store .. ":" .. table.concat(ref.ids, ",")
    local c = spawnCache[key]
    if c then return c end
    local list = PickSpots(GatherSpawns(ref))
    spawnCache[key] = list
    return list
end

--------------------------------------------------------------------------------
-- Collect the pins
--------------------------------------------------------------------------------
local function InInstance()
    return IsInInstance and select(1, IsInInstance()) and true or false
end

local function MyQuests()
    local out = {}
    if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo) then return out end
    for i = 1, (C_QuestLog.GetNumQuestLogEntries() or 0) do
        local ok, info = pcall(C_QuestLog.GetInfo, i)
        if ok and type(info) == "table" and not info.isHeader and info.questID then out[#out + 1] = info end
    end
    return out
end

local function AddCell(cells, order, kind, s, title, lines)
    if not (s.uiMapId and s.zx and s.zy) then return end
    local cell = kind == "object" and CELL_OBJECT or CELL
    local key = kind .. ":" .. s.uiMapId .. ":" .. math.floor(s.zx * cell) .. ":" .. math.floor(s.zy * cell)
    local c = cells[key]
    if not c then
        c = { kind = kind, uiMapId = s.uiMapId, zx = s.zx, zy = s.zy, x = s.x, y = s.y, instance = s.instance, info = {}, titles = {}, title = title, area = s.area }
        cells[key] = c
        order[#order + 1] = c
    end
    if not c.titles[title] then
        c.titles[title] = true
        c.info[#c.info + 1] = title
        for _, l in ipairs(lines or {}) do c.info[#c.info + 1] = l end
    end
end

-- a mob spot shapes the outline of its quest in that zone
local function AddArea(areas, list, s, title, lines)
    if not (s.uiMapId and s.zx and s.zy) then return end
    local key = s.uiMapId .. "\1" .. title
    local a = areas[key]
    if not a then
        a = { uiMapId = s.uiMapId, title = title, points = {}, info = { title }, said = {} }
        areas[key] = a
        list[#list + 1] = a
    end
    a.points[#a.points + 1] = s
    if not a.said[lines] then
        a.said[lines] = true
        for _, l in ipairs(lines) do
            local had = false
            for _, x in ipairs(a.info) do if x == l then had = true; break end end
            if not had then a.info[#a.info + 1] = l end
        end
    end
end

local function Build()
    local cells, order = {}, {}
    local areas, areaList = {}, {}
    local db = DB()
    local mapNow = hbd and hbd:GetPlayerZone()
    local dungeonHere = InInstance()

    for _, q in ipairs(MyQuests()) do
        local done = C_QuestLog.IsComplete and select(2, pcall(C_QuestLog.IsComplete, q.questID))
        local dungeonQuest = api.IsDungeonQuest and api.IsDungeonQuest(q.questID, done and true or false)
        if dungeonQuest and not dungeonHere then
            -- dungeon quests only show inside a dungeon, like the tracker
        elseif done then
            -- a finished quest: a ? where it is handed in
            if Wants("givers") then
                local by = data.Field("quests", q.questID, "finishedBy")
                if type(by) == "table" then
                    local list = {}
                    if api.AddNpcs then pcall(api.AddNpcs, list, by[1]) end
                    if api.AddObjects then pcall(api.AddObjects, list, by[2]) end
                    for _, s in ipairs(list) do AddCell(cells, order, "turnin", s, "Turn in: " .. tostring(q.title), { "Ready to hand in" }) end
                end
            end
        elseif Wants("objectives") then
            local okO, objs = pcall(C_QuestLog.GetQuestObjectives, q.questID)
            local refs = Refs(q.questID)
            if okO and type(objs) == "table" and #refs > 0 then
                for i, o in ipairs(objs) do
                    if not o.finished then
                        -- which thing is this objective about: by name in the objective text, else by position
                        local ref
                        local text = (o.text or ""):lower()
                        for _, r in ipairs(refs) do
                            local nm = RefName(r)
                            if nm and text:find(nm:lower(), 1, true) then ref = r; break end
                        end
                        if not ref and #objs == #refs then ref = refs[i] end
                        if ref then
                            -- the tooltip words are the same for every spot, so they are worked out once, not spot by spot:
                            -- the mob levels alone can take dozens of lookups, and a hunting quest has hundreds of spots
                            local ql = tonumber(data.Field("quests", q.questID, "questLevel")) or tonumber(q.level)
                            local lines = {}
                            if ql and ql > 0 then lines[#lines + 1] = "Quest level " .. ql end
                            local ml = MobLevelText(ref)
                            if ml then lines[#lines + 1] = ml end
                            for _, l in ipairs(ObjectiveLines(ref, o)) do lines[#lines + 1] = l end
                            local ground = { unpack(lines) }
                            ground[#ground + 1] = "On the ground: click it"
                            for _, s in ipairs(Spawns(ref)) do
                                if s.object then AddCell(cells, order, "object", s, tostring(q.title), ground)
                                else AddArea(areas, areaList, s, tostring(q.title), lines) end
                            end
                        end
                    end
                end
            end
        end
    end

    -- quests I can pick up in this zone
    -- the zone I am in, and whatever the world map is showing now (a zone, or a continent with all its zones)
    local zones = {}
    if mapNow then zones[mapNow] = true end
    local viewed = WorldMapFrame and WorldMapFrame:IsShown() and WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
    if viewed then
        zones[viewed] = true
        if C_Map and C_Map.GetMapChildrenInfo then
            local okK, kids = pcall(C_Map.GetMapChildrenInfo, viewed, nil, true)
            if okK and type(kids) == "table" then for _, k in ipairs(kids) do if k.mapID then zones[k.mapID] = true end end end
        end
    end
    local giverCap = viewed and 400 or 120
    if Wants("givers") and next(zones) and data.Available then
        local avail = data.Available()
        local n = 0
        local QDB = api.GetQuestie and api.GetQuestie()
        local mine = {}
        for _, q in ipairs(MyQuests()) do mine[q.questID] = true end
        for id in pairs(avail or {}) do
            if n >= giverCap then break end
            if not mine[id] and not (api.IsDungeonQuest and api.IsDungeonQuest(id, false)) then
                local level = data.Field("quests", id, "questLevel")
                local grey = QDB and QDB.IsTrivial and level and level > 0 and QDB.IsTrivial(level)
                local skipped = db.planSkip and db.planSkip[id]
                -- map filter: hide quests far above my level (the slider; 10 = show everything)
                local above = tonumber(db.questMapGiverAbove) or 10
                local tooHigh = above < 10 and level and level > 0 and level > (UnitLevel("player") or 1) + above
                if tooHigh then skipped = true end
                if not grey and not skipped then
                    local by = data.Field("quests", id, "startedBy")
                    if type(by) == "table" then
                        local list = {}
                        if api.AddNpcs then pcall(api.AddNpcs, list, by[1]) end
                        if api.AddObjects then pcall(api.AddObjects, list, by[2]) end
                        for _, s in ipairs(list) do
                            if zones[s.uiMapId] then
                                n = n + 1
                                AddCell(cells, order, "give", s, string.format("[%s] %s", tostring(level or "?"), tostring(data.Field("quests", id, "name"))), { "Quest to pick up" })
                            end
                        end
                    end
                end
            end
        end
    end
    return order, areaList
end

--------------------------------------------------------------------------------
-- Draw
--------------------------------------------------------------------------------
-- Which pins go on the world map when there are more than it takes. Taking the nearest ones hid whole quests until I walked
-- up to them, so the room is shared: every quest (and every giver) gets one pin, then every one a second, and so on, each
-- its nearest first. Zones in "here" (mine and the one on the map) are served before the others.
-- entries: { { c = { kind, title, uiMapId } }, ... } nearest first. Returns the chosen entries, still nearest first.
local function Budget(entries, max, here)
    if #entries <= max then return entries end
    local chosen, total = {}, 0
    for _, wantHere in ipairs({ true, false }) do
        local queues, order = {}, {}
        for _, e in ipairs(entries) do
            if (here[e.c.uiMapId] == true) == wantHere then
                local key = tostring(e.c.kind) .. "\1" .. tostring(e.c.title)
                if not queues[key] then queues[key] = {}; order[#order + 1] = queues[key] end
                table.insert(queues[key], e)
            end
        end
        local round, more = 1, true
        while more and total < max do
            more = false
            for _, q in ipairs(order) do
                if q[round] and total < max then
                    chosen[q[round]] = true; total = total + 1; more = true
                end
            end
            round = round + 1
        end
    end
    local out = {}
    for _, e in ipairs(entries) do if chosen[e] then out[#out + 1] = e end end
    return out
end
addon.QuestMapBudget = Budget                                                -- for the offline tests

local lastSig = ""
local LiftAfterDraw
local drawnAt                   -- where I stood, and when, the last time the pins were drawn
local function Draw(force)
    if not hbdp then return end
    local db = DB() or {}
    local ok, order, areaList = pcall(Build)
    if not ok then order, areaList = {}, {} end
    if not Wants("areas") then areaList = {} end
    -- same pins as last time: leave them
    local sigParts = { #order }
    for i = 1, math.min(#order, 40) do sigParts[#sigParts + 1] = order[i].kind .. order[i].uiMapId .. math.floor(order[i].zx * 1000) end
    for _, a in ipairs(areaList) do sigParts[#sigParts + 1] = a.uiMapId .. ":" .. #a.points .. table.concat(a.info, "/") end
    local sig = table.concat(sigParts, ",")
    if sig == lastSig and not force then return end
    lastSig = sig

    Clear()
    local px, py, pinst; if hbd then px, py, pinst = hbd:GetPlayerWorldPosition() end
    drawnAt = { x = px, y = py, inst = pinst, time = GetTime and GetTime() or 0 }
    -- nearest first for the minimap
    local byDistance = {}
    for _, c in ipairs(order) do
        local d = (px and c.instance == pinst) and ((c.x - px) ^ 2 + (c.y - py) ^ 2) or 1e18
        byDistance[#byDistance + 1] = { c = c, d = d }
    end
    table.sort(byDistance, function(a, b) return a.d < b.d end)
    local here = {}
    local mine = hbd and hbd:GetPlayerZone()
    if mine then here[mine] = true end
    local viewed = WorldMapFrame and WorldMapFrame:IsShown() and WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
    if viewed then here[viewed] = true end
    local forWorld = Budget(byDistance, MAX_WORLD, here)

    -- the outlines first, so the pins sit on top. My zone and the one on the map are served first
    local shapes = {}
    for _, wantHere in ipairs({ true, false }) do
        for _, a in ipairs(areaList) do
            if (here[a.uiMapId] == true) == wantHere then
                for _, group in ipairs(Groups(a.points)) do
                    if #shapes >= MAX_AREAS then break end
                    local mid = Middle(group)
                    shapes[#shapes + 1] = { area = a, corners = Outline(group),
                        cell = { uiMapId = a.uiMapId, zx = mid.zx, zy = mid.zy, info = a.info, area = mid.area } }
                end
            end
        end
    end
    local titles = {}
    for _, shape in ipairs(shapes) do titles[#titles + 1] = shape.area.title end
    local colours = GiveColours(titles)
    local used = 0
    for _, shape in ipairs(shapes) do
        local a = shape.area
        local colour = colours[a.title]
        local frames, world, instance = {}, {}, nil
        for _, at in ipairs(shape.corners) do
            used = used + 1
            local f = CornerFrame(used)
            f.info, f.cell = a.info, shape.cell
            frames[#frames + 1] = f
            if hbd and hbd.GetWorldCoordinatesFromZone then
                local wx, wy, inst = hbd:GetWorldCoordinatesFromZone(at[1], at[2], a.uiMapId)
                if wx then world[#world + 1] = { wx, wy }; instance = inst end
            end
        end
        for i, f in ipairs(frames) do
            local to = frames[i % #frames + 1]
            f.to = to
            local r, g, b = Dark(colour)
            f.shadow:SetColorTexture(r, g, b, GLOW_ALPHA)
            f.shadow:SetStartPoint("CENTER", f, 0, 0); f.shadow:SetEndPoint("CENTER", to, 0, 0)
            r, g, b = Light(colour)
            f.line:SetColorTexture(r, g, b, EDGE_ALPHA)
            f.line:SetStartPoint("CENTER", f, 0, 0); f.line:SetEndPoint("CENTER", to, 0, 0)
        end
        for i, at in ipairs(shape.corners) do
            pcall(hbdp.AddWorldMapIconMap, hbdp, OWNER, frames[i], a.uiMapId, at[1], at[2])
        end
        frames.colour, frames.info = colour, a.info
        worldShapes[#worldShapes + 1] = frames
        if #world == #shape.corners then miniAreas[#miniAreas + 1] = { points = world, instance = instance, colour = colour, info = a.info } end
    end
    ShowOutlines()
    local scale = math.max(0.5, math.min(2, tonumber(db.questMapScale) or 1))
    for i, e in ipairs(forWorld) do
        local c = e.c
        local f = Frame(worldFrames, i, SIZE_WORLD.other)
        Style(f, c.kind); f.info = c.info; f.cell = c
        local sz = (SIZE_WORLD[c.kind] or SIZE_WORLD.other) * scale
        f:SetSize(sz, sz)
        pcall(hbdp.AddWorldMapIconMap, hbdp, OWNER, f, c.uiMapId, c.zx, c.zy, _G.HBD_PINS_WORLDMAP_SHOW_CONTINENT or 2)
    end
    -- the minimap shows what is around me, so there the nearest ones are the right ones
    for i = 1, math.min(#byDistance, MAX_MINI) do
        local e = byDistance[i]
        local c = e.c
        if e.d < 1e18 and e.d < 1500 ^ 2 then
            local f = Frame(miniFrames, i, SIZE_MINI.other)
            Style(f, c.kind); f.info = c.info; f.cell = c
            local msz = (SIZE_MINI[c.kind] or SIZE_MINI.other) * scale
            f:SetSize(msz, msz)
            pcall(hbdp.AddMinimapIconMap, hbdp, OWNER, f, c.uiMapId, c.zx, c.zy, false, false)
        end
    end
    if LiftAfterDraw then LiftAfterDraw() end
end

--------------------------------------------------------------------------------
-- Outlines on the minimap: the same shapes, as much of them as is within the minimap's reach
--------------------------------------------------------------------------------
local OUTDOOR_RADIUS = { [0] = 116.7, [1] = 100, [2] = 83.3, [3] = 66.7, [4] = 50, [5] = 33.3 }
local function ViewRadius(mm)
    if C_Minimap and C_Minimap.GetViewRadius then
        local ok, r = pcall(C_Minimap.GetViewRadius)
        if ok and type(r) == "number" and r > 0 then return r end
    end
    return OUTDOOR_RADIUS[mm:GetZoom() or 3] or 66.7
end

-- the part of the line A-B inside a circle of radius R round 0,0, or nothing
local function ClipToCircle(ax, ay, bx, by, R)
    local dx, dy = bx - ax, by - ay
    local a = dx * dx + dy * dy
    if a < 1e-6 then return nil end
    local b = 2 * (ax * dx + ay * dy)
    local c = ax * ax + ay * ay - R * R
    local disc = b * b - 4 * a * c
    if disc < 0 then return nil end
    local s = math.sqrt(disc)
    local lo, hi = math.max((-b - s) / (2 * a), 0), math.min((-b + s) / (2 * a), 1)
    if lo >= hi then return nil end
    return ax + dx * lo, ay + dy * lo, ax + dx * hi, ay + dy * hi
end

-- the part of a shape inside the round minimap (a circle taken as 24 straight sides, cut off one side at a time)
local function ClipShape(shape, R)
    local out = shape
    local reach = R * math.cos(math.pi / 24)
    for k = 0, 23 do
        local angle = (k + 0.5) * math.pi / 12
        local nx, ny = math.cos(angle), math.sin(angle)
        local kept = {}
        for i = 1, #out do
            local a, b = out[i], out[i % #out + 1]
            local da, db = a[1] * nx + a[2] * ny - reach, b[1] * nx + b[2] * ny - reach
            if da <= 0 then kept[#kept + 1] = a end
            if (da < 0 and db > 0) or (da > 0 and db < 0) then
                local f = da / (da - db)
                kept[#kept + 1] = { a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f }
            end
        end
        out = kept
        if #out < 3 then return nil end
    end
    return out
end
addon.QuestMapShapes.ClipShape = ClipShape
addon.QuestMapShapes.GiveColours = GiveColours

local miniHolder
local function DrawMiniOutlines()
    local mm = _G.Minimap
    if not (mm and hbd and mm.GetWidth) or #miniAreas == 0 or (api.ShouldHide and api.ShouldHide()) then return HideMiniOutlines() end
    local px, py, pinst = hbd:GetPlayerWorldPosition()
    if not px then return HideMiniOutlines() end
    local rotate = GetCVar and GetCVar("rotateMinimap") == "1"
    local facing = rotate and GetPlayerFacing and GetPlayerFacing()
    if rotate and not facing then return HideMiniOutlines() end
    local half = mm:GetWidth() / 2
    local R = half - 3
    local scale = half / ViewRadius(mm)
    local n, filled = 0, 0
    local function Holder()
        if not miniHolder then
            miniHolder = CreateFrame("Frame", nil, mm)
            miniHolder:SetAllPoints(mm)
            miniHolder:SetFrameLevel(mm:GetFrameLevel() + 1)
        end
        return miniHolder
    end
    for _, area in ipairs(miniAreas) do
        area.poly = nil
        if area.instance == pinst then
            local at = {}
            for i, p in ipairs(area.points) do
                local angle, dist = hbd:GetWorldVector(pinst, px, py, p[1], p[2])
                if not angle then at = nil; break end
                local theta = rotate and (angle - facing) or angle
                local r = (dist or 0) * scale
                at[i] = { -math.sin(theta) * r, math.cos(theta) * r }
            end
            local inside = at and #at >= 3 and ClipShape(at, R)
            area.poly = inside
            if inside then
                local mx, my = 0, 0
                for _, p in ipairs(inside) do mx, my = mx + p[1], my + p[2] end
                mx, my = mx / #inside, my / #inside
                for i = 1, #inside do
                    local a, b = inside[i], inside[i % #inside + 1]
                    local f = FillTexture(miniFill, filled + 1, Holder(), area.colour, MINI_FILL)
                    if not f then break end
                    filled = filled + 1
                    Triangle(f, mm, "CENTER", mx, my, a[1], a[2], b[1], b[2])
                end
            end
            for i = 1, at and #at or 0 do
                local a, b = at[i], at[i % #at + 1]
                local x1, y1, x2, y2 = ClipToCircle(a[1], a[2], b[1], b[2], R)
                if x1 then
                    n = n + 1
                    local l = miniLines[n]
                    if not l then
                        l = Holder():CreateLine(nil, "ARTWORK")
                        l:SetThickness(2)
                        miniLines[n] = l
                    end
                    local r, g, b = Light(area.colour)
                    l:SetColorTexture(r, g, b, 0.9)
                    l:SetStartPoint("CENTER", mm, x1, y1)
                    l:SetEndPoint("CENTER", mm, x2, y2)
                    l:Show()
                end
            end
        end
    end
    HideMiniOutlines(n + 1, filled + 1)
end
do
    local mini, since = CreateFrame("Frame"), 0
    mini:SetScript("OnUpdate", function(_, dt)
        since = since + (dt or 0)
        if since < 0.1 then return end
        since = 0
        pcall(DrawMiniOutlines)
    end)
end

--------------------------------------------------------------------------------
-- Hovering inside an area: what to do there. Every quest whose area is under the mouse is listed. This looks at where the
-- mouse is and takes no clicks, so the map works as before
--------------------------------------------------------------------------------
local function InShape(shape, x, y)
    local inside = false
    for i = 1, #shape do
        local a, b = shape[i], shape[i % #shape + 1]
        if (a[2] > y) ~= (b[2] > y) and x < a[1] + (b[1] - a[1]) * (y - a[2]) / (b[2] - a[2]) then inside = not inside end
    end
    return inside
end

-- the quests whose areas hold the point, each once
local function QuestsAt(list, x, y)
    local out, seen = {}, {}
    for _, shape in ipairs(list) do
        local info = shape.info
        if info and shape.poly and not seen[info] and InShape(shape.poly, x, y) then
            seen[info] = true
            out[#out + 1] = { info = info, colour = shape.colour }
        end
    end
    return out
end
addon.QuestMapShapes.QuestsAt = QuestsAt

local MAX_LISTED = 5
local hoverOwner, hoverShown
local function HoverOff(where)
    if hoverOwner and (not where or hoverShown and hoverShown.where == where) then
        if GameTooltip.GetOwner and GameTooltip:GetOwner() == hoverOwner then GameTooltip:Hide() end
        hoverShown = nil
    end
end

local function HoverOn(where, found)
    if #found == 0 then return HoverOff(where) end
    hoverOwner = hoverOwner or CreateFrame("Frame", nil, UIParent)
    -- a pin or anything else showing its own words keeps the tooltip
    local ours = GameTooltip.GetOwner and GameTooltip:GetOwner() == hoverOwner
    if GameTooltip:IsShown() and not ours then hoverShown = nil; return end
    local key = {}
    for _, q in ipairs(found) do key[#key + 1] = table.concat(q.info, "/") end
    key = table.concat(key, "|")
    if ours and GameTooltip:IsShown() and hoverShown and hoverShown.key == key and hoverShown.where == where then return end
    GameTooltip:SetOwner(hoverOwner, "ANCHOR_CURSOR")
    for n = 1, math.min(#found, MAX_LISTED) do
        local q = found[n]
        if n > 1 then GameTooltip:AddLine(" ") end
        local r, g, b = Light(q.colour)
        GameTooltip:AddLine(q.info[1], r, g, b)                     -- the quest, in its area's colour
        for i = 2, #q.info do GameTooltip:AddLine(q.info[i], 1, 1, 1, true) end
    end
    if #found > MAX_LISTED then GameTooltip:AddLine("+" .. (#found - MAX_LISTED) .. " more", 0.7, 0.7, 0.7) end
    GameTooltip:AddLine(L("Forever Lazy"), 0.5, 0.5, 0.5)
    GameTooltip:Show()
    hoverShown = { key = key, where = where }
end

-- the mouse, in a frame's own units
local function Cursor(frame)
    if not (GetCursorPosition and frame.GetEffectiveScale) then return nil end
    local x, y = GetCursorPosition()
    local s = frame:GetEffectiveScale()
    if not (x and s and s > 0) then return nil end
    return x / s, y / s
end

local function HoverWorld()
    local view = WorldMapFrame and (WorldMapFrame.ScrollContainer or WorldMapFrame)
    local canvas = WorldMapFrame and WorldMapFrame.GetCanvas and WorldMapFrame:GetCanvas()
    if not (canvas and canvas.GetLeft and WorldMapFrame:IsShown() and view.IsMouseOver and view:IsMouseOver()) then return HoverOff("world") end
    local x, y = Cursor(canvas)
    local left, top = canvas:GetLeft(), canvas:GetTop()
    if not (x and left and top) then return HoverOff("world") end
    HoverOn("world", QuestsAt(worldShapes, x - left, y - top))
end

local function HoverMini()
    local mm = _G.Minimap
    if not (mm and mm.IsMouseOver and mm.GetCenter and mm:IsVisible() and mm:IsMouseOver()) then return HoverOff("mini") end
    local x, y = Cursor(mm)
    local cx, cy = mm:GetCenter()
    if not (x and cx) then return HoverOff("mini") end
    HoverOn("mini", QuestsAt(miniAreas, x - cx, y - cy))
end

do
    local hover, since = CreateFrame("Frame"), 0
    hover:SetScript("OnUpdate", function(_, dt)
        since = since + (dt or 0)
        if since < 0.08 then return end
        since = 0
        pcall(HoverWorld)
        pcall(HoverMini)
    end)
end

local pending
local function Later(delay, force)
    if pending or not C_Timer then return end
    pending = true
    C_Timer.After(delay or 2, function() pending = false; pcall(Draw, force) end)
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD", "PLAYER_LEVEL_UP" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_ENTERING_WORLD" then Later(6, true) else Later(2) end
end)
-- the minimap shows the pins nearest to me: refresh them now and then as I move. Drawing everything again is the heaviest
-- thing here, so standing about or fighting in one place does not do it (only once a minute, to be safe)
local MOVED, STALE = 75, 60             -- yards, seconds
local function NeedsRedraw()
    if not drawnAt or (GetTime and GetTime() or 0) - drawnAt.time >= STALE then return true end
    if not hbd then return true end
    local x, y, inst = hbd:GetPlayerWorldPosition()
    if not (x and drawnAt.x) or inst ~= drawnAt.inst then return true end
    return (x - drawnAt.x) ^ 2 + (y - drawnAt.y) ^ 2 >= MOVED ^ 2
end
local acc = 0
ev:SetScript("OnUpdate", function(_, dt)
    acc = acc + dt
    if acc < 15 then return end
    acc = 0
    if hbdp and DB() and DB().questMap ~= false and NeedsRedraw() then Later(0, true) end
end)

-- Who sits on top: outlines lowest, then ground dots, and the ! and ? above everything of ours, our route and waypoint
-- markers too, so they are never covered. OpenMap also draws its map art over the canvas and lifts only the pins it knows
-- by name, so everything of ours goes above that art
local ON_TOP, ABOVE_LINES = 60, 30
local function LiftAll()
    if InCombatLockdown and InCombatLockdown() then return end
    local om = _G.OpenMapAPI
    local art = om and om.IsStitched and om.IsStitched() and om.ArtTopLevel and om.ArtTopLevel()
    art = type(art) == "number" and art or 0
    local function Up(f, above)
        if not (f and f.SetFrameLevel and f.GetFrameLevel and f.GetParent) then return end
        local parent = f:GetParent()
        local base = parent and parent.GetFrameLevel and parent:GetFrameLevel() or 0
        local level = math.min(9999, math.max(base, art) + above)
        if f:GetFrameLevel() ~= level then pcall(f.SetFrameLevel, f, level) end
    end
    for _, f in ipairs(cornerFrames) do Up(f, 2) end              -- the shading goes between: just under these
    for _, f in ipairs(worldFrames) do
        local k = f.cell and f.cell.kind
        Up(f, (k == "give" or k == "turnin") and ON_TOP or ABOVE_LINES)
    end
    for _, f in ipairs(miniFrames) do
        local k = f.cell and f.cell.kind
        Up(f, (k == "give" or k == "turnin") and 9 or 4)
    end
end
-- the map zoomed or changed what it shows: lift our frames again and see which outline ends are on it
local function Refit()
    pcall(LiftAll)
    pcall(ShowOutlines)
end
-- the map moves to another zone or continent while it is open: show that place's quest givers too
if WorldMapFrame and hooksecurefunc and WorldMapFrame.OnMapChanged then
    pcall(hooksecurefunc, WorldMapFrame, "OnMapChanged", function() if WorldMapFrame:IsShown() then lastSig = ""; Later(0.4, true) end end)
end

LiftAfterDraw = function()
    -- once now, and again a moment later: the map places the pins just after they are handed to it
    Refit()
    if C_Timer and C_Timer.After then C_Timer.After(0.5, Refit) end
end
if WorldMapFrame and WorldMapFrame.HookScript then
    pcall(WorldMapFrame.HookScript, WorldMapFrame, "OnShow", function() lastSig = ""; Later(0.2, true); Refit(); if C_Timer then C_Timer.After(0.3, Refit) end end)
end
-- the map places its pins again as it zooms and pans, which puts our levels back: settle them again while it is open
if WorldMapFrame and WorldMapFrame.HookScript then
    local since = 0
    pcall(WorldMapFrame.HookScript, WorldMapFrame, "OnUpdate", function(_, dt)
        since = since + (dt or 0)
        if since < 0.5 then return end
        since = 0
        Refit()
    end)
end
-- OpenMap: the stitched map changes what a zone is on the canvas as you zoom, so the outlines follow
do
    local om = _G.OpenMapAPI
    if om and om.RegisterCallback then
        local owner = {}
        pcall(om.RegisterCallback, owner, "OpenMap_StitchedChanged", function() Refit() end)
        pcall(om.RegisterCallback, owner, "OpenMap_ViewChanged", function() Refit() end)
    end
end

-- Clicking a quest on the game's own map (or in its quest list) tracks it: point the arrow at that quest too
do
    local lastId, lastT = nil, 0
    local function OnTrack(id)
        id = tonumber(id)
        if not id or id <= 0 or not Wants("objectives") then return end
        if not (WorldMapFrame and WorldMapFrame:IsShown()) then return end          -- only clicks made on the map, not the game tracking by itself
        local now = GetTime and GetTime() or 0
        if id == lastId and now - lastT < 2 then return end
        lastId, lastT = id, now
        if not (addon.QuestInLog and addon.QuestInLog(id) and addon.QuestPointAt) then return end
        local name = C_QuestLog and C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(id) or ("quest " .. id)
        if C_Timer and C_Timer.After then C_Timer.After(0.1, function() pcall(addon.QuestPointAt, id, name) end) end
    end
    if C_SuperTrack and C_SuperTrack.SetSuperTrackedQuestID and hooksecurefunc then
        pcall(hooksecurefunc, C_SuperTrack, "SetSuperTrackedQuestID", OnTrack)
    end
    if hooksecurefunc and _G.SetSuperTrackedQuestID then pcall(hooksecurefunc, "SetSuperTrackedQuestID", OnTrack) end
end

function addon.QuestMapRefresh() lastSig = ""; spawnCache = {}; Later(0, true) end

--------------------------------------------------------------------------------
-- /lazy questmap
--------------------------------------------------------------------------------
-- a small window with text you can select and copy (Ctrl-A, Ctrl-C)
function addon.ShowTextPopup(title, text)
    local f = addon.textPopup
    if not f then
        f = CreateFrame("Frame", "ForeverLazyTextPopup", UIParent, "BackdropTemplate")
        f:SetSize(560, 300)
        f:SetPoint("CENTER", 0, 60)
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
                        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
        f:SetBackdropColor(0.04, 0.04, 0.06, 0.97)
        f:SetBackdropBorderColor(0.6, 0.6, 0.7, 1)
        f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f.title:SetPoint("TOPLEFT", 12, -10)
        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", 2, 2)
        local sf = CreateFrame("ScrollFrame", "ForeverLazyTextPopupScroll", f, "UIPanelScrollFrameTemplate")
        sf:SetPoint("TOPLEFT", 12, -32)
        sf:SetPoint("BOTTOMRIGHT", -30, 12)
        local eb = CreateFrame("EditBox", nil, sf)
        eb:SetMultiLine(true)
        eb:SetAutoFocus(false)
        eb:SetFontObject(ChatFontNormal or GameFontHighlight)
        eb:SetWidth(510)
        eb:SetScript("OnEscapePressed", function(self) self:ClearFocus(); f:Hide() end)
        sf:SetScrollChild(eb)
        f.edit = eb
        if UISpecialFrames then table.insert(UISpecialFrames, "ForeverLazyTextPopup") end
        addon.textPopup = f
    end
    f.title:SetText(title or "Forever Lazy")
    f.edit:SetText(text or "")
    f:Show()
    f.edit:SetFocus()
    f.edit:HighlightText()
end
local prev = addon.HandleExtraCommand
function addon:HandleExtraCommand(cmd, rest)
    if (cmd or ""):lower() == "questmap" then
        local a, b = (rest or ""):lower():match("^%s*(%S*)%s*(%S*)")
        local db = DB()
        if a == "debug" then
            -- what the map pins look like with the map OPEN (closed, the map lets go of them): opens it, looks 2 seconds later
            local function Dump()
            local lines = {}
            local function Say(s) lines[#lines + 1] = s end
            local om = _G.OpenMapAPI
            local okB, order = pcall(Build)
            local counts = {}
            if okB then for _, c in ipairs(order) do counts[c.kind] = (counts[c.kind] or 0) + 1 end end
            local drawn, onMini = 0, #miniAreas
            for _, f in ipairs(cornerFrames) do if f.to and f.line and f.line:IsShown() then drawn = drawn + 1 end end
            Say("  outline sides showing: " .. drawn .. ", outlines known to the minimap: " .. onMini)
            local parts = {}
            for k, v in pairs(counts) do parts[#parts + 1] = k .. "=" .. v end
            Say("quest map debug: pins wanted: " .. (#parts > 0 and table.concat(parts, " ") or "none") .. (okB and "" or (" (build error: " .. tostring(order) .. ")")))
            Say(string.format("  OpenMap %s, stitched %s, art level %s, map shown %s, map id %s, my zone %s", om and "yes" or "no",
                tostring(om and om.IsStitched and om.IsStitched()), tostring(om and om.ArtTopLevel and om.ArtTopLevel()),
                tostring(WorldMapFrame and WorldMapFrame:IsShown()), tostring(WorldMapFrame and WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()),
                tostring(hbd and hbd:GetPlayerZone())))
            local seen = {}
            for _, f in ipairs(worldFrames) do
                local k = f.cell and f.cell.kind
                if k and not seen[k] and f.cell then
                    seen[k] = true
                    local p = f:GetParent()
                    local cx, cy = f:GetCenter()
                    Say(string.format("  %s: shown %s visible %s level %s strata %s alpha %.2f size %.0f scale %.2f parent %s points %d center %s",
                        k, tostring(f:IsShown()), tostring(f:IsVisible()), tostring(f:GetFrameLevel()), tostring(f:GetFrameStrata()), f:GetAlpha(),
                        f:GetWidth(), f:GetEffectiveScale(), tostring(p and (p:GetName() or p:GetObjectType())), f:GetNumPoints(), cx and string.format("%.0f,%.0f", cx, cy) or "none"))
                end
            end
            if not next(seen) then Say("  no pin frames have been made yet") end
            addon.ShowTextPopup(L("Quest map pins"), table.concat(lines, "\n"))
            end
            if WorldMapFrame and not WorldMapFrame:IsShown() and ToggleWorldMap and not InCombatLockdown() then
                pcall(ToggleWorldMap)
                if C_Timer then C_Timer.After(2, function() pcall(Dump) end) else pcall(Dump) end
            else
                Dump()
            end
            return true
        end
        local on = (b == "on" or a == "on")
        local off = (b == "off" or a == "off")
        local function Set(key) if on then db[key] = nil elseif off then db[key] = false end end
        if a == "objectives" then Set("questMapObjectives")
        elseif a == "areas" then Set("questMapAreas")
        elseif a == "givers" then Set("questMapGivers")
        elseif a == "on" or a == "off" then Set("questMap") end
        if db.questMap == false then Clear() else addon.QuestMapRefresh() end
        Print(string.format(L("quest map: %s (objectives %s, areas %s, quest givers and turn-ins %s)"), db.questMap == false and "OFF" or "on",
            db.questMapObjectives == false and "off" or "on", db.questMapAreas == false and "off" or "on", db.questMapGivers == false and "off" or "on"))
        return true
    end
    if prev then return prev(self, cmd, rest) end
end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["QuestMap.lua"] = true end end
