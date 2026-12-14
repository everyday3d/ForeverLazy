-- Made from PillboxUF\Swing.lua by tools/sync_pillbox.ps1: change it there, not here.
-- A swing timer for melee: a bar that fills between auto attacks, and one for the off hand. Off until ticked in the options
-- (or /pillbox swing). The game announces every swing itself (PLAYER_SWING: how long until the next one, and which hand).
local ADDON, host = ...
host.Pillbox = host.Pillbox or { embedded = true, host = host }
local ns = host.Pillbox
local F = ns.F

local Swing = {}
F.Swing = Swing

local WIDE, TALL, GAP = 200, 12, 2
local holder, bars = nil, {}
local previewUntil = 0

local function Now() return GetTime and GetTime() or 0 end

local function Bar(parent, row, label, r, g, b)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetSize(WIDE, TALL)
    bar:SetPoint("TOPLEFT", 0, -(row - 1) * (TALL + GAP))
    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    bar:SetStatusBarColor(r, g, b)
    local back = bar:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0, 0, 0, 0.7)
    bar.label = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bar.label:SetPoint("LEFT", 4, 0)
    bar.label:SetText(label)
    bar.time = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    bar.time:SetPoint("RIGHT", -4, 0)
    bar:Hide()
    return bar
end

local function Tick()
    local now, any = Now(), false
    for _, bar in pairs(bars) do
        if bar.ends then
            local left = bar.ends - now
            if left > -0.6 then                -- a moment full, so the next swing does not make it blink
                any = true
                bar:SetValue(bar.length - math.max(0, left))
                bar.time:SetText(string.format("%.1f", math.max(0, left)))
            else
                bar.ends = nil
                bar:Hide()
            end
        end
    end
    if now < previewUntil then
        any = true
        bars.main:Show()
        if not bars.main.ends then bars.main:SetMinMaxValues(0, 1); bars.main:SetValue(0.6); bars.main.time:SetText("drag me") end
    elseif not bars.main.ends then
        bars.main:Hide()
    end
    if not any then holder:Hide() end
end

local function Build()
    if holder then return holder end
    local db = F.DB()
    holder = CreateFrame("Frame", "PillboxUF_Swing", UIParent)
    holder:SetSize(WIDE, TALL * 2 + GAP)
    holder:SetPoint("TOPLEFT", UIParent, "CENTER", db.swingX, db.swingY)
    holder:SetClampedToScreen(true)
    holder:EnableMouse(true)
    bars.main = Bar(holder, 1, "Main hand", 0.95, 0.75, 0.25)
    bars.off = Bar(holder, 2, "Off hand", 0.25, 0.8, 0.75)
    F.Draggable(holder, holder, "swingX", "swingY")
    holder:SetScript("OnUpdate", Tick)
    holder:Hide()
    return holder
end

local function Hand(kind)
    local types = Enum and Enum.PlayerSwingType
    if not types then return nil end
    if kind == types.MainHand then return "main" end
    if kind == types.OffHand then return "off" end      -- (bows and wands are not melee: no bar)
end

function Swing.Heard(duration, kind)
    if not F.DB().swing or F.Hidden(duration) or type(duration) ~= "number" or duration <= 0 then return end
    local hand = Hand(kind)
    if not hand then return end
    Build()
    local bar = bars[hand]
    bar.length, bar.ends = duration, Now() + duration
    bar:SetMinMaxValues(0, duration)
    bar:SetValue(0)
    bar:Show()
    holder:Show()
end

-- just ticked: show it for a little so it can be put where it is wanted
function Swing.Preview()
    if not F.DB().swing then
        if holder then holder:Hide() end
        return
    end
    Build()
    previewUntil = Now() + 10
    holder:Show()
    Tick()
    F.Print("swing timer on: drag the bar where you want it. It shows while you are swinging.")
end

F.On("PLAYER_SWING", function(_, duration, kind) Swing.Heard(duration, kind) end)
do local h = select(2, ...); if h and h.addon then h.addon.loaded = h.addon.loaded or {}; h.addon.loaded["Pillbox\\Swing.lua"] = true end end
