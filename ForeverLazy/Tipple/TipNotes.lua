-- Two quick answers on a tooltip.
--   Keep or sell   "Keep: a quest and a recipe use it", or "Safe to sell" on a grey item nothing wants
--   My notes       /lazy note <text>                 on whoever I have targeted (a player or a creature)
--                  /lazy note [item link] <text>     on an item (shift-click it into the chat line)
--                  /lazy note clear                  takes the note off (with a target or a link)
--                  /lazy notes                       lists them all
local ADDON, ns = ...
local addon = ns.tipple
local Lib = ns.LibTipple

local function Secret(v) return _G.issecretvalue and _G.issecretvalue(v) or false end

--------------------------------------------------------------------------------
-- Keep or sell
--------------------------------------------------------------------------------
local function Quality(id)
    if C_Item and C_Item.GetItemQualityByID then return C_Item.GetItemQualityByID(id) end
    if GetItemInfo then return (select(3, GetItemInfo(id))) end
end

-- the verdict for an item, or nil when there is nothing sure to say
function addon.KeepOrSell(id)
    if addon.Quiet() or not addon.IsOn("keepSell", true) then return nil end
    local item = Lib:Item(id)
    local why = {}
    if item then
        if #item.quests > 0 then why[#why + 1] = "a quest" end
        for _, r in ipairs(item.usedIn) do
            if addon.IsOn("craftAlts") or Lib:Knows(r) then why[#why + 1] = "a recipe"; break end
        end
    end
    if #why > 0 then
        return { "Keep: " .. table.concat(why, " and ") .. (#why > 1 and " use it" or " uses it"), r = 0.35, g = 0.95, b = 0.45 }
    end
    -- only grey items are called safe: for anything better there may be a use I have not heard of
    if Quality(id) ~= 0 then return nil end
    local price = GetItemInfo and select(11, GetItemInfo(id))
    if not price or Secret(price) or price <= 0 then return nil end
    return { "Safe to sell", r = 1, g = 0.82, b = 0.25 }
end

--------------------------------------------------------------------------------
-- My notes, kept for the whole account
--------------------------------------------------------------------------------
local function Notes()
    return addon.NoteStore()
end

-- the key and the name for a unit: players by name, creatures by what they are
local function UnitKey(unit)
    if not (unit and UnitExists(unit)) then return nil end
    local name = UnitName(unit)
    if not name or Secret(name) then return nil end
    local player = UnitIsPlayer(unit)
    if Secret(player) then return nil end
    if player then
        local first, second = name, nil
        if UnitFullName then first, second = UnitFullName(unit) end
        if not first or Secret(first) or (second and Secret(second)) then return nil end
        local full = (second and second ~= "") and (first .. "-" .. second) or first
        return "player:" .. full, full
    end
    local guid = UnitGUID(unit)
    if not guid or Secret(guid) then return nil end
    local npc = guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
    if not npc then return nil end
    return "npc:" .. npc, name
end
addon.NoteUnitKey = UnitKey

function addon.NoteLine(key)
    if addon.Quiet() or not key then return nil end
    local note = Notes()[key]
    return note and { "Note: " .. note.text, r = 1, g = 0.9, b = 0.55, wrap = true } or nil
end

-- the message after "note": whose it is, and what it says
local function Write(rest)
    local id = rest:match("|Hitem:(%d+)")
    local key, name, text
    if id then
        key = "item:" .. id
        name = rest:match("|h%[(.-)%]|h") or ("item " .. id)
        text = rest:gsub("|c[^|]*|Hitem:.-|h.-|h|r", ""):gsub("|Hitem:.-|h.-|h", "")
    else
        key, name = UnitKey("target")
        text = rest
    end
    if not key then addon.Print("Target someone first, or shift-click an item into the line: /lazy note <your note>"); return end
    text = text:gsub("^%s+", ""):gsub("%s+$", "")
    local notes = Notes()
    if text == "" then
        addon.Print(notes[key] and (name .. ": " .. notes[key].text) or ("No note on " .. name .. " yet."))
    elseif text:lower() == "clear" then
        notes[key] = nil
        addon.Print("Note on " .. name .. " removed.")
    else
        -- a lone | would break the tooltip's text
        notes[key] = { name = name, text = (text:gsub("|", "||")) }
        addon.Print("Noted on " .. name .. ".")
    end
end

local function List()
    local all = {}
    for _, note in pairs(Notes()) do all[#all + 1] = note end
    table.sort(all, function(a, b) return a.name < b.name end)
    for _, note in ipairs(all) do addon.Print(note.name .. ": " .. note.text) end
    if #all == 0 then addon.Print("No notes yet. Target someone and type /lazy note <your note>.") end
end

local prev = addon.HandleExtraCommand
function addon:HandleExtraCommand(cmd, rest)
    if cmd == "note" then Write(rest or ""); return true end
    if cmd == "notes" then List(); return true end
    if prev then return prev(self, cmd, rest) end
end

--------------------------------------------------------------------------------
-- On the tooltips
--------------------------------------------------------------------------------
Lib:AddItemLines("Tipple notes", function(id)
    local out = {}
    out[#out + 1] = addon.KeepOrSell(id)
    out[#out + 1] = addon.NoteLine("item:" .. id)
    return out
end)

local function OnUnit(tip)
    local unit
    if tip.GetUnit then
        local _, u = tip:GetUnit()
        if not Secret(u) then unit = u end
    end
    local line = addon.NoteLine(UnitKey(unit or "mouseover"))
    if line then
        tip:AddLine(line[1], line.r, line.g, line.b, true)
        tip:Show()
    end
end

local types = Enum and Enum.TooltipDataType
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and types then
    pcall(TooltipDataProcessor.AddTooltipPostCall, types.Unit, function(tip)
        if tip == GameTooltip then pcall(OnUnit, tip) end
    end)
elseif GameTooltip and GameTooltip.HookScript then
    pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetUnit", function(tip) pcall(OnUnit, tip) end)
end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["TipNotes.lua"] = true end end
