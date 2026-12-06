-- LazyPanel: a thin bar across the top or bottom of the screen with my numbers on it, and the data feeds of other addons
-- (LibDataBroker, the same feeds Titan Panel shows). Off until switched on.
--   /lazy infobar on|off        use it (then /reload to switch it off)
--   /lazy infobar top|bottom    where it sits
--   /lazy infobar choose        pick what shows, which side, and the order
--   /lazy infobar skin <name>   the same skins as LazyBars
local ADDON, ns = ...
local L = ns.L
local addon = ns.addon
local function LookClose(b) return addon.Look and addon.Look.SkinClose(b) or b end
local Print = addon.Print

local function DB() return addon.GetDB() end

local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\media\\"
local HEIGHT = 24
local GAP = 16
local SIDES = { "L", "C", "R" }
local SIDE_NAME = { L = "left", C = "middle", R = "right" }

local panel, chooser
local running = false
local items = {}            -- id -> item
local ids = {}              -- ids in the order they were added

--------------------------------------------------------------------------------
-- Small helpers
--------------------------------------------------------------------------------
function addon.PanelMoney(copper)
    copper = math.floor(math.abs(copper or 0))
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    if g > 0 then return string.format("|cffffd700%dg|r |cffc7c7cf%ds|r |cffeda55f%dc|r", g, s, c) end
    if s > 0 then return string.format("|cffc7c7cf%ds|r |cffeda55f%dc|r", s, c) end
    return string.format("|cffeda55f%dc|r", c)
end

local function Shade(share)          -- red when low, yellow, then white
    if share < 0.2 then return "|cffff4040" elseif share < 0.5 then return "|cffffd100" end
    return "|cffffffff"
end

local function Duration(seconds)
    local mins = math.ceil(seconds / 60)
    if mins >= 60 then return string.format("%dh %02dm", math.floor(mins / 60), mins % 60) end
    return mins .. "m"
end

local function Now() return GetTime and GetTime() or 0 end

--------------------------------------------------------------------------------
-- What the numbers are made from
--------------------------------------------------------------------------------
local session = { start = nil, money = nil, xp = 0, lastXP = nil, lastMax = nil }

local function CharKey()
    return (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "?")
end

local function Track()
    session.start = session.start or Now()
    if GetMoney then
        local money = GetMoney()
        session.money = session.money or money
        local root = addon.GetRoot and addon.GetRoot()
        if root then
            root.panelGold = root.panelGold or {}
            root.panelGold[CharKey()] = money
        end
    end
    if UnitXP then
        local xp, max = UnitXP("player"), UnitXPMax("player")
        if session.lastXP then
            if max ~= session.lastMax then session.xp = session.xp + (session.lastMax - session.lastXP) + xp
            elseif xp > session.lastXP then session.xp = session.xp + (xp - session.lastXP) end
        end
        session.lastXP, session.lastMax = xp, max
    end
end

local function BagSpace()
    local free, total = 0, 0
    local freeOf = (C_Container and C_Container.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
    local slotsOf = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
    if not (freeOf and slotsOf) then return nil end
    for bag = 0, 4 do
        local f, family = freeOf(bag)
        if not family or family == 0 then          -- quivers and soul bags do not count
            free, total = free + (f or 0), total + (slotsOf(bag) or 0)
        end
    end
    return free, total
end

local SLOT_NAMES = { [1] = "Head", [3] = "Shoulders", [5] = "Chest", [6] = "Waist", [7] = "Legs", [8] = "Feet", [9] = "Wrists",
    [10] = "Hands", [16] = "Main hand", [17] = "Off hand", [18] = "Ranged" }
local function Durability()
    local worst, list = nil, {}
    if not GetInventoryItemDurability then return nil, list end
    for slot = 1, 18 do
        local now, max = GetInventoryItemDurability(slot)
        if now and max and max > 0 then
            local share = now / max
            list[#list + 1] = { name = SLOT_NAMES[slot] or ("slot " .. slot), share = share }
            if not worst or share < worst then worst = share end
        end
    end
    return worst, list
end

local function Coords()
    local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local pos = map and C_Map.GetPlayerMapPosition(map, "player")
    if not pos then return nil end
    local x, y = pos:GetXY()
    return x * 100, y * 100
end

local function Friends()
    local n = 0
    if C_FriendList and C_FriendList.GetNumOnlineFriends then n = C_FriendList.GetNumOnlineFriends() or 0 end
    local guild
    if IsInGuild and IsInGuild() and GetNumGuildMembers then
        local _, online = GetNumGuildMembers()
        guild = online
    end
    return n, guild
end

--------------------------------------------------------------------------------
-- My own items: Text() is what shows on the bar, Tip fills the tooltip, Click handles a mouse button
--------------------------------------------------------------------------------
local BUILTIN = {
    { id = "where", name = "Location", side = "L", icon = "Interface\\Icons\\INV_Misc_Map_01",
      Text = function()
          local zone = GetMinimapZoneText and GetMinimapZoneText() or ""
          local x, y = Coords()
          return x and string.format("%s  %.1f, %.1f", zone, x, y) or zone
      end,
      Tip = function(tt) tt:AddLine(GetRealZoneText and GetRealZoneText() or ""); tt:AddLine(L("Click: open the map"), 0.6, 0.6, 0.6) end,
      Click = function() if ToggleWorldMap then ToggleWorldMap() end end },
    { id = "xp", name = "Experience", side = "L", icon = "Interface\\Icons\\INV_Misc_Book_09",
      Text = function()
          if not UnitXP then return "" end
          local xp, max = UnitXP("player"), UnitXPMax("player")
          if not max or max <= 0 then return L("Level ") .. UnitLevel("player") end
          local text = string.format("%s%d  %d%%", L("Level "), UnitLevel("player"), math.floor(xp / max * 100))
          local seconds = session.start and (Now() - session.start) or 0
          if session.xp > 0 and seconds >= 60 then
              local perHour = session.xp / seconds * 3600
              text = text .. string.format("  %.1fk/h  %s", perHour / 1000, Duration((max - xp) / perHour * 3600))
          end
          return text
      end,
      Tip = function(tt)
          if not UnitXP then return end
          local xp, max = UnitXP("player"), UnitXPMax("player")
          tt:AddDoubleLine(L("Experience"), xp .. " / " .. max)
          tt:AddDoubleLine(L("To go"), tostring(max - xp))
          tt:AddDoubleLine(L("Rested"), tostring(GetXPExhaustion and GetXPExhaustion() or 0))
          tt:AddDoubleLine(L("Gained since logging in"), tostring(session.xp))
      end },
    { id = "social", name = "Friends and guild", side = "R", icon = "Interface\\Icons\\INV_Misc_GroupLooking",
      Text = function()
          local n, guild = Friends()
          return guild and (L("Friends ") .. n .. "  " .. L("Guild ") .. guild) or (L("Friends ") .. n)
      end,
      Tip = function(tt) tt:AddLine(L("Friends and guild online")); tt:AddLine(L("Click: friends list"), 0.6, 0.6, 0.6) end,
      Click = function() if ToggleFriendsFrame then ToggleFriendsFrame() end end },
    { id = "dura", name = "Durability", side = "R", icon = "Interface\\Icons\\Trade_BlackSmithing",
      Text = function()
          local worst = Durability()
          if not worst then return "-" end
          return Shade(worst) .. math.floor(worst * 100) .. "%|r"
      end,
      Tip = function(tt)
          local _, list = Durability()
          tt:AddLine(L("Durability"))
          for _, e in ipairs(list) do tt:AddDoubleLine(e.name, Shade(e.share) .. math.floor(e.share * 100) .. "%|r") end
      end },
    { id = "bags", name = "Bag space", side = "R", icon = "Interface\\Icons\\INV_Misc_Bag_08",
      Text = function()
          local free, total = BagSpace()
          if not free then return "-" end
          return Shade(total > 0 and math.min(1, free / total * 3) or 1) .. free .. "/" .. total .. "|r"
      end,
      Tip = function(tt) tt:AddLine(L("Free bag slots")); tt:AddLine(L("Click: open your bags"), 0.6, 0.6, 0.6) end,
      Click = function() if ToggleAllBags then ToggleAllBags() end end },
    { id = "gold", name = "Gold", side = "R",
      Text = function() return GetMoney and addon.PanelMoney(GetMoney()) or "-" end,
      Tip = function(tt)
          tt:AddLine(L("Gold"))
          if GetMoney and session.money then
              local change = GetMoney() - session.money
              tt:AddDoubleLine(L("Since logging in"), (change < 0 and "-" or "+") .. addon.PanelMoney(change))
          end
          local root = addon.GetRoot and addon.GetRoot()
          local total, names = 0, {}
          for name in pairs(root and root.panelGold or {}) do names[#names + 1] = name end
          table.sort(names)
          for _, name in ipairs(names) do
              tt:AddDoubleLine((name:gsub("%-[^%-]*$", "")), addon.PanelMoney(root.panelGold[name]))
              total = total + root.panelGold[name]
          end
          if #names > 1 then tt:AddDoubleLine(L("All characters"), addon.PanelMoney(total)) end
      end },
    { id = "perf", name = "Speed", side = "R", icon = "Interface\\Icons\\INV_Gizmo_02",
      Text = function()
          local fps = GetFramerate and math.floor(GetFramerate() + 0.5) or 0
          local home, world = 0, 0
          if GetNetStats then home, world = select(3, GetNetStats()) end
          return fps .. " fps  " .. math.max(home or 0, world or 0) .. " ms"
      end,
      Tip = function(tt)
          if not GetNetStats then return end
          local _, _, home, world = GetNetStats()
          tt:AddDoubleLine(L("Home latency"), tostring(home) .. " ms")
          tt:AddDoubleLine(L("World latency"), tostring(world) .. " ms")
          if collectgarbage then tt:AddDoubleLine(L("Addon memory"), string.format("%.1f MB", collectgarbage("count") / 1024)) end
      end },
    { id = "clock", name = "Clock", side = "R",
      Text = function() return date and (date("%I:%M %p"):gsub("^0", "")):lower() or "" end,
      Tip = function(tt)
          if GetGameTime then local h, m = GetGameTime(); tt:AddDoubleLine(L("Realm time"), string.format("%02d:%02d", h, m)) end
          if session.start then tt:AddDoubleLine(L("Played since logging in"), Duration(Now() - session.start)) end
          tt:AddLine(L("Click: stopwatch and alarm"), 0.6, 0.6, 0.6)
      end,
      Click = function() if ToggleTimeManager then ToggleTimeManager() end end },
}

--------------------------------------------------------------------------------
-- Settings of each item: on or off, which side, and its place there
--------------------------------------------------------------------------------
local function Setting(id)
    local db = DB()
    db.panelItems = db.panelItems or {}
    local s = db.panelItems[id]
    if not s then
        s = {}
        db.panelItems[id] = s
    end
    return s
end

local function IsOn(item)
    local s = Setting(item.id)
    if s.on ~= nil then return s.on end
    if item.feed then
        if item.launcher then return DB().panelLaunchers == true end
        return DB().panelOthers ~= false
    end
    return true
end

local function SideOf(item) return Setting(item.id).side or item.side end
local function OrderOf(item) return Setting(item.id).order or item.index end

-- the ids shown on one side, in order
function addon.PanelSide(side)
    local list = {}
    for _, id in ipairs(ids) do
        local item = items[id]
        if IsOn(item) and SideOf(item) == side then list[#list + 1] = item end
    end
    table.sort(list, function(a, b)
        if OrderOf(a) ~= OrderOf(b) then return OrderOf(a) < OrderOf(b) end
        return a.index < b.index
    end)
    local out = {}
    for i, item in ipairs(list) do out[i] = item.id end
    return out
end

local function Add(item)
    if items[item.id] then return end
    item.index = #ids + 1
    items[item.id] = item
    ids[#ids + 1] = item.id
end

--------------------------------------------------------------------------------
-- Other addons' feeds (LibDataBroker data objects)
--------------------------------------------------------------------------------
local function FeedText(item)
    local o = item.feed
    if item.launcher then return "" end
    local text = o.text
    if type(text) ~= "string" or text == "" then
        text = o.value ~= nil and (tostring(o.value) .. " " .. tostring(o.suffix or "")) or (o.label or item.name)
    end
    if #text > 80 then text = text:sub(1, 77) .. "..." end
    return text
end

local function AddFeed(name, o)
    if type(o) ~= "table" then return end
    Add({ id = "feed:" .. name, name = tostring(o.label or name), feed = o, side = "L", launcher = o.type ~= "data source" })
end

--------------------------------------------------------------------------------
-- The bar
--------------------------------------------------------------------------------
local function Skin()
    local key = DB().panelSkin
    if not panel.pieces then
        panel.pieces = {}
        for i = 1, 9 do panel.pieces[i] = panel:CreateTexture(nil, "BACKGROUND") end
        panel.plain = panel:CreateTexture(nil, "BACKGROUND")
        panel.plain:SetAllPoints()
        panel.line = panel:CreateTexture(nil, "BORDER")
        panel.line:SetHeight(1)
    end
    local look
    for _, s in ipairs(addon.BARSKINS or {}) do if s.key == key and key ~= "classic" then look = s end end
    if not look then
        for _, p in ipairs(panel.pieces) do p:Hide() end
        panel.plain:SetColorTexture(0.04, 0.05, 0.08, 0.88)
        panel.plain:Show()
        panel.line:SetColorTexture(1, 0.82, 0, 0.5)
        panel.line:ClearAllPoints()
        local edge = DB().panelBottom and "TOP" or "BOTTOM"
        panel.line:SetPoint(edge .. "LEFT")
        panel.line:SetPoint(edge .. "RIGHT")
        panel.line:Show()
        return
    end
    panel.plain:Hide()
    panel.line:Hide()
    local k = look.slice or 0.375
    local d = look.slice and HEIGHT / 2 or 11
    local u = { 0, k, 1 - k, 1 }
    local width = panel:GetWidth()
    local xs = { 0, d, width - d, width }
    local ys = { 0, d, HEIGHT - d, HEIGHT }
    for row = 1, 3 do
        for col = 1, 3 do
            local p = panel.pieces[(row - 1) * 3 + col]
            local w, h = xs[col + 1] - xs[col], ys[row + 1] - ys[row]
            if w > 0.01 and h > 0.01 then
                p:SetTexture(MEDIA .. "bar_" .. look.key .. "_tray.tga")
                p:SetTexCoord(u[col], u[col + 1], u[row], u[row + 1])
                p:ClearAllPoints()
                p:SetPoint("TOPLEFT", panel, "TOPLEFT", xs[col], -ys[row])
                p:SetSize(w, h)
                p:Show()
            else
                p:Hide()
            end
        end
    end
end

local Relayout, ShowChooser

local function Tooltip(widget, item)
    if not GameTooltip then return end
    local o = item.feed
    if o and not o.OnTooltipShow and o.OnEnter then pcall(o.OnEnter, widget); return end
    GameTooltip:SetOwner(widget, DB().panelBottom and "ANCHOR_TOP" or "ANCHOR_BOTTOM")
    GameTooltip:ClearLines()
    if o then
        if o.OnTooltipShow then pcall(o.OnTooltipShow, GameTooltip) else GameTooltip:AddLine(item.name) end
    else
        item.Tip(GameTooltip)
    end
    GameTooltip:AddLine(L("Shift+right-click: hide from the panel"), 0.45, 0.45, 0.45)
    GameTooltip:Show()
end

local function Widget(item)
    if item.widget then return item.widget end
    local w = CreateFrame("Button", nil, panel)
    w:SetHeight(HEIGHT)
    w:RegisterForClicks("AnyUp")
    w.icon = w:CreateTexture(nil, "ARTWORK")
    w.icon:SetSize(14, 14)
    w.icon:SetPoint("LEFT")
    w.text = w:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    w:SetScript("OnClick", function(self, button)
        if button == "RightButton" and IsShiftKeyDown and IsShiftKeyDown() then
            Setting(item.id).on = false
            Relayout()
            Print(string.format(L("%s is off the panel. /lazy infobar choose brings it back."), item.name))
        elseif item.feed then
            if item.feed.OnClick then pcall(item.feed.OnClick, self, button) end
        elseif button == "RightButton" then
            ShowChooser()
        elseif item.Click then
            item.Click(button)
        end
    end)
    w:SetScript("OnEnter", function(self) Tooltip(self, item) end)
    w:SetScript("OnLeave", function(self)
        if item.feed and item.feed.OnLeave then pcall(item.feed.OnLeave, self) end
        if GameTooltip then GameTooltip:Hide() end
    end)
    item.widget = w
    return w
end

-- write an item's words and picture; true when its width changed
local function Fill(item)
    local w = Widget(item)
    local icon, text
    if item.feed then
        icon, text = item.feed.icon, FeedText(item)
    else
        icon = item.icon
        local ok, result = pcall(item.Text)
        text = ok and result or "-"
    end
    if icon then
        w.icon:SetTexture(icon)
        local c = item.feed and item.feed.iconCoords
        if c then w.icon:SetTexCoord(c[1], c[2], c[3], c[4]) else w.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
        w.icon:Show()
    else
        w.icon:Hide()
    end
    w.text:ClearAllPoints()
    w.text:SetPoint("LEFT", w, "LEFT", icon and 18 or 0, 0)
    w.text:SetText(text)
    local width = math.floor((icon and 14 or 0) + ((icon and text ~= "") and 4 or 0) + (text ~= "" and w.text:GetStringWidth() or 0) + 0.5)
    local changed = width ~= w.width
    w.width = width
    w:SetWidth(math.max(14, width))
    return changed
end

local function Place()
    local x = 12
    for _, id in ipairs(addon.PanelSide("L")) do
        local w = items[id].widget
        w:ClearAllPoints(); w:SetPoint("LEFT", panel, "LEFT", x, 0)
        x = x + math.max(14, w.width) + GAP
    end
    x = 12
    local right = addon.PanelSide("R")
    for i = #right, 1, -1 do
        local w = items[right[i]].widget
        w:ClearAllPoints(); w:SetPoint("RIGHT", panel, "RIGHT", -x, 0)
        x = x + math.max(14, w.width) + GAP
    end
    local middle = addon.PanelSide("C")
    local total = -GAP
    for _, id in ipairs(middle) do total = total + math.max(14, items[id].widget.width) + GAP end
    x = -total / 2
    for _, id in ipairs(middle) do
        local w = items[id].widget
        w:ClearAllPoints(); w:SetPoint("LEFT", panel, "CENTER", x, 0)
        x = x + math.max(14, w.width) + GAP
    end
end

function Relayout()
    if not running then return end
    for _, id in ipairs(ids) do
        local item = items[id]
        if IsOn(item) then
            Fill(item)
            item.widget:Show()
        elseif item.widget then
            item.widget:Hide()
        end
    end
    Place()
end

local function Update()
    local moved = false
    for _, id in ipairs(ids) do
        local item = items[id]
        if IsOn(item) and item.widget and Fill(item) then moved = true end
    end
    if moved then Place() end
end

local function Apply()
    if not running then return end
    panel:ClearAllPoints()
    local edge = DB().panelBottom and "BOTTOM" or "TOP"
    panel:SetPoint(edge .. "LEFT", UIParent, edge .. "LEFT", 0, 0)
    panel:SetPoint(edge .. "RIGHT", UIParent, edge .. "RIGHT", 0, 0)
    panel:SetHeight(HEIGHT)
    Skin()
    Relayout()
end
addon.PanelRefresh = Apply

--------------------------------------------------------------------------------
-- The chooser: every item in a list
--------------------------------------------------------------------------------
local function Sorted()
    local out = {}
    for _, side in ipairs(SIDES) do
        for _, id in ipairs(addon.PanelSide(side)) do out[#out + 1] = items[id] end
    end
    for _, id in ipairs(ids) do if not IsOn(items[id]) then out[#out + 1] = items[id] end end
    return out
end

function addon.PanelToggle(id)
    local item = items[id]
    if not item then return end
    Setting(id).on = not IsOn(item)
    Relayout()
end

function addon.PanelNextSide(id)
    local item = items[id]
    if not item then return end
    for i, side in ipairs(SIDES) do
        if side == SideOf(item) then Setting(id).side = SIDES[i % #SIDES + 1]; break end
    end
    Relayout()
end

-- move one place left (-1) or right (1) on its side
function addon.PanelShift(id, by)
    local item = items[id]
    if not (item and IsOn(item)) then return end
    local list = addon.PanelSide(SideOf(item))
    for i, other in ipairs(list) do
        if other == id then
            local to = math.max(1, math.min(#list, i + by))
            table.remove(list, i)
            table.insert(list, to, id)
            break
        end
    end
    for i, other in ipairs(list) do Setting(other).order = i end
    Relayout()
end

local function RefreshChooser()
    if not (chooser and chooser:IsShown()) then return end
    local list = Sorted()
    local perColumn = 18
    for i, item in ipairs(list) do
        local row = chooser.rows[i]
        if not row then
            row = CreateFrame("Button", nil, chooser)
            row:SetSize(230, 18)
            row:RegisterForClicks("AnyUp")
            row:EnableMouseWheel(true)
            row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            row.text:SetPoint("LEFT", 4, 0)
            row:SetScript("OnClick", function(self, button)
                if button == "RightButton" then addon.PanelNextSide(self.id) else addon.PanelToggle(self.id) end
                RefreshChooser()
            end)
            row:SetScript("OnMouseWheel", function(self, delta) addon.PanelShift(self.id, -delta); RefreshChooser() end)
            chooser.rows[i] = row
        end
        row.id = item.id
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", chooser, "TOPLEFT", 12 + math.floor((i - 1) / perColumn) * 236, -52 - ((i - 1) % perColumn) * 18)
        if IsOn(item) then
            row.text:SetText("|cff55ff55[on]|r  " .. item.name .. "  |cff888888" .. L(SIDE_NAME[SideOf(item)]) .. "|r")
        else
            row.text:SetText("|cff777777[off]  " .. item.name .. "|r")
        end
        row:Show()
    end
    for i = #list + 1, #chooser.rows do chooser.rows[i]:Hide() end
    local columns = math.max(1, math.ceil(#list / perColumn))
    chooser:SetSize(math.max(300, 24 + columns * 236), 66 + math.min(#list, perColumn) * 18)
end

function ShowChooser()
    if not running then
        Print(L("LazyPanel is not running: tick it in the options (or /lazy infobar on) and /reload."))
        return
    end
    if not chooser then
        chooser = CreateFrame("Frame", "ForeverLazyPanelChooser", UIParent, "BackdropTemplate")
        chooser:SetFrameStrata("DIALOG")
        chooser:SetPoint("CENTER")
        chooser:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 16, insets = { left = 4, right = 4, top = 4, bottom = 4 } })
        chooser:SetBackdropColor(0.05, 0.06, 0.09, 0.97)
        if addon.Look then addon.Look.Backdrop(chooser, 0.97) end
        chooser:EnableMouse(true)
        local title = chooser:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOPLEFT", 14, -12)
        title:SetText(L("LazyPanel: what shows"))
        local hint = chooser:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        hint:SetPoint("TOPLEFT", 14, -30)
        hint:SetText(L("Click: on or off. Right-click: side. Wheel: order."))
        local close = LookClose(CreateFrame("Button", nil, chooser, "UIPanelCloseButton"))
        close:SetPoint("TOPRIGHT", -2, -2)
        chooser.rows = {}
        chooser:Hide()
        if UISpecialFrames then do local n = "ForeverLazyPanelChooser"; local sc = securecallfunction or function(fn, ...) return fn(...) end; if _G[n] then sc(rawset, _G, n, _G[n]) end; sc(table.insert, UISpecialFrames, n) end end
    end
    chooser:SetShown(not chooser:IsShown())
    RefreshChooser()
end
addon.PanelChoose = ShowChooser

--------------------------------------------------------------------------------
-- Starting
--------------------------------------------------------------------------------
local function Start()
    local db = DB()
    if not db then if C_Timer and C_Timer.After then C_Timer.After(0, Start) end; return end
    if running or db.panel ~= true then return end
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded
    if loaded and (loaded("Titan") or loaded("TitanClassic")) then
        Print(L("LazyPanel is staying out of the way while Titan Panel is on."))
        return
    end
    running = true
    Track()
    panel = CreateFrame("Button", "ForeverLazyPanel", UIParent)
    panel:SetFrameStrata("LOW")
    panel:RegisterForClicks("RightButtonUp")
    panel:SetScript("OnClick", function() ShowChooser() end)
    panel:SetScript("OnSizeChanged", function() Skin() end)
    for _, item in ipairs(BUILTIN) do Add(item) end
    local LDB = LibStub and LibStub("LibDataBroker-1.1", true)
    if LDB then
        local names = {}
        for name, o in LDB:DataObjectIterator() do names[#names + 1] = { name, o } end
        table.sort(names, function(a, b) return a[1] < b[1] end)
        for _, e in ipairs(names) do AddFeed(e[1], e[2]) end
        local listener = {}
        LDB.RegisterCallback(listener, "LibDataBroker_DataObjectCreated", function(_, name, o)
            AddFeed(name, o)
            Relayout()
        end)
        LDB.RegisterCallback(listener, "LibDataBroker_AttributeChanged", function(_, name)
            local item = items["feed:" .. name]
            if item and item.widget and IsOn(item) and Fill(item) then Place() end
        end)
    end
    Apply()
    local since = 0
    panel:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since >= 1 then since = 0; Update() end
    end)
end
addon.PanelStart = Start
function addon.PanelRunning() return running end

-- on or off, and the settings changed from the options
function addon.PanelEnable(on)
    DB().panel = on and true or nil
    if on then
        Start()
    else
        Print(L("type /reload to take the panel away"))
    end
end

local events = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_MONEY", "PLAYER_XP_UPDATE", "BAG_UPDATE_DELAYED",
    "UPDATE_INVENTORY_DURABILITY", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" }) do
    pcall(events.RegisterEvent, events, e)
end
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        -- a moment later, so other addons have made their feeds
        if C_Timer and C_Timer.After then C_Timer.After(1, Start) else Start() end
        return
    end
    if not running then return end
    if event == "PLAYER_MONEY" or event == "PLAYER_XP_UPDATE" or event == "PLAYER_ENTERING_WORLD" then Track() end
    Update()
end)

local prev = addon.HandleExtraCommand
function addon:HandleExtraCommand(cmd, rest)
    if (cmd or ""):lower() == "infobar" then
        local a, b = (rest or ""):lower():match("^%s*(%S*)%s*(%S*)")
        local db = DB()
        if a == "on" or a == "off" then
            addon.PanelEnable(a == "on")
            Print(L("LazyPanel: ") .. a)
        elseif a == "top" or a == "bottom" then
            db.panelBottom = a == "bottom" or nil
            Apply()
            Print(L("LazyPanel is at the ") .. a)
        elseif a == "choose" then
            ShowChooser()
        elseif a == "skin" then
            local found
            for _, s in ipairs(addon.BARSKINS or {}) do if s.key == b then found = s end end
            if found then
                db.panelSkin = found.key ~= "classic" and found.key or nil
                Apply()
                Print(L("panel skin: ") .. found.name)
            else
                Print(L("/lazy infobar skin classic|capsule|royal|dragon|tavern|frost|arcane"))
            end
        else
            Print(L("/lazy infobar on|off|top|bottom|choose|skin <name>"))
        end
        return true
    end
    if prev then return prev(self, cmd, rest) end
end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["LazyPanel.lua"] = true end end
