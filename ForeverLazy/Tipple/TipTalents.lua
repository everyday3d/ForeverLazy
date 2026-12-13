-- A player's spec on the tooltip, and with Shift held the talents they took, out of lib-tippleTalent.
local ADDON, ns = ...
local addon = ns.tipple
local Lib = ns.LibTippleTalent

local function Want()
    if addon.Quiet() then return false, false end
    local spec = addon.IsOn("tipSpec")
    local list = addon.IsOn("tipTalents", true)
    return spec, list
end

-- the lines for what is known about a player; nil when there is nothing to say
function addon.TalentLines(info, shift)
    local spec, list = Want()
    if not (info and (spec or list)) then return nil end
    local out = {}
    if spec then
        out[#out + 1] = { "Spec: " .. (info.spec or (info.total == 0 and "no talents spent" or "not available")), r = 0.45, g = 0.8, b = 1 }
    end
    if list and info.total > 0 then
        if shift then
            for _, t in ipairs(info.trees) do
                if #t.talents > 0 then
                    local parts = {}
                    for _, talent in ipairs(t.talents) do
                        parts[#parts + 1] = talent.name .. (talent.max > 1 and (" " .. talent.rank) or "")
                    end
                    out[#out + 1] = { t.name .. " " .. t.points, r = 0.20, g = 0.84, b = 0.75 }
                    out[#out + 1] = { table.concat(parts, ", "), r = 0.85, g = 0.87, b = 0.92, wrap = true }
                end
            end
        else
            out[#out + 1] = { "Hold Shift while pointing for talents", r = 0.6, g = 0.63, b = 0.7 }
        end
    end
    return #out > 0 and out or nil
end

local waiting          -- { guid =, line = }: the "reading..." line on the tooltip

local function Add(tip, lines)
    for _, l in ipairs(lines) do tip:AddLine(l[1], l.r, l.g, l.b, l.wrap) end
    tip:Show()
end
local function Shift() return IsShiftKeyDown and IsShiftKeyDown() and true or false end

local function TipUnit()
    local unit
    if GameTooltip.GetUnit then
        local ok, _, u = pcall(GameTooltip.GetUnit, GameTooltip)
        if ok and not (_G.issecretvalue and _G.issecretvalue(u)) then unit = u end
    end
    unit = unit or "mouseover"
    if not UnitExists(unit) then return nil end
    local player = UnitIsPlayer(unit)
    if (_G.issecretvalue and _G.issecretvalue(player)) or not player then return nil end
    return unit
end

local function OnTooltip()
    waiting = nil
    local spec, list = Want()
    if not (spec or list) then return end
    local unit = TipUnit()
    if not unit then return end
    local level = UnitLevel(unit)
    if not (_G.issecretvalue and _G.issecretvalue(level)) and level and level > 0 and level < 10 then return end
    local info = Lib:Get(unit)
    if info then
        local lines = addon.TalentLines(info, Shift())
        if lines then Add(GameTooltip, lines) end
    elseif Lib:Request(unit) then
        GameTooltip:AddLine("Talents: reading...", 0.45, 0.8, 1)
        waiting = { guid = UnitGUID(unit), line = GameTooltip:NumLines() }
        GameTooltip:Show()
    end
end

Lib:Register("Tipple", function(guid, info)
    if not (waiting and waiting.guid == guid and GameTooltip:IsShown()) then return end
    local unit = TipUnit()
    if not unit or UnitGUID(unit) ~= guid then return end
    local fs = _G["GameTooltipTextLeft" .. waiting.line]
    waiting = nil
    local lines = addon.TalentLines(info, Shift())
    if not fs then return end
    if not lines then fs:SetText("Talents: not available"); GameTooltip:Show(); return end
    local first = table.remove(lines, 1)
    fs:SetText(first[1]); fs:SetTextColor(first.r, first.g, first.b)
    Add(GameTooltip, lines)
end)

local types = Enum and Enum.TooltipDataType
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and types then
    pcall(TooltipDataProcessor.AddTooltipPostCall, types.Unit, function(tip)
        if tip == GameTooltip then pcall(OnTooltip) end
    end)
elseif GameTooltip and GameTooltip.HookScript then
    pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetUnit", function() pcall(OnTooltip) end)
end

-- the game builds a tooltip once: build it again when Shift goes down or comes up, so the longer lines show at once
local keys = CreateFrame("Frame")
pcall(keys.RegisterEvent, keys, "MODIFIER_STATE_CHANGED")
keys:SetScript("OnEvent", function(_, _, key)
    if type(key) ~= "string" or not key:find("SHIFT") or addon.Quiet() or not GameTooltip:IsShown() then return end
    local unit = TipUnit()
    local item = GameTooltip.GetItem and select(2, GameTooltip:GetItem())
    if not (unit or item) then return end
    if GameTooltip.RefreshData then pcall(GameTooltip.RefreshData, GameTooltip)
    elseif unit then pcall(GameTooltip.SetUnit, GameTooltip, unit) end
end)

-- /lazy spec check: what the library can say about my target
local prev = addon.HandleExtraCommand
function addon:HandleExtraCommand(cmd, rest)
    if cmd == "spec" then
        if not (UnitExists("target") and UnitIsPlayer("target")) then addon.Print("spec check: target a player first"); return true end
        local info = Lib:Get("target")
        if info then addon.Print("spec check: " .. (info.spec or "no talents spent"))
        else
            local ok, why = Lib:Request("target")
            addon.Print(ok and "spec check: asked. Try again in a moment." or ("spec check: " .. tostring(why)))
        end
        return true
    end
    if prev then return prev(self, cmd, rest) end
end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["TipTalents.lua"] = true end end
