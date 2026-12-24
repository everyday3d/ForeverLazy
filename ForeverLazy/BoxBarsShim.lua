-- What BoxerUI's action bars (BoxBars.lua, made from BoxerUI) stand on inside Forever Lazy, and their command.
local ADDON, ns = ...
local addon = ns.addon

local B = {}
ns.FLB = B

-- their own corner of the settings, off until asked for
function B.DB()
    local db = addon.GetDB()
    db.boxbars = db.boxbars or {}
    db.boxbars.bars = db.boxbars.bars or { on = false }
    return db.boxbars
end
function B.Print(msg) addon.Print(msg) end

-- on or off; only one kind of bars at a time
function addon.BoxBarsSet(on)
    B.SetBars(on)
    if on then addon.GetDB().bars = nil end
end

local function Usage()
    B.Print("action bars: /lazy bars new on|off, move, reset, import, or <1-8> on|off, buttons N, perrow N, size 60-160")
end

local moving
function addon.BoxBarsCommand(rest)
    local a, b, c = (rest or ""):lower():match("^%s*(%S*)%s*(%S*)%s*(%S*)")
    local id = tonumber(a)
    if a == "on" or a == "off" then addon.BoxBarsSet(a == "on")
    elseif a == "move" then moving = not moving; B.BarsLayout(moving)
    elseif a == "reset" then for _, spec in ipairs(B.BARS) do B.BarDB(spec.id).pos = nil end; B.UpdateBars()
    elseif a == "import" then B.ImportDominos()
    elseif id and id >= 1 and id <= #B.BARS then
        if b == "on" or b == "off" then B.SetBar(id, "show", b == "on")
        elseif b == "buttons" and tonumber(c) then B.SetBar(id, "count", tonumber(c))
        elseif b == "perrow" and tonumber(c) then B.SetBar(id, "perRow", tonumber(c))
        elseif b == "size" and tonumber(c) then B.SetBar(id, "scale", tonumber(c) / 100)
        else Usage() end
    else Usage() end
end

local prev = addon.HandleExtraCommand
function addon:HandleExtraCommand(cmd, rest)
    if (cmd or ""):lower() == "bars" then
        local sub, more = (rest or ""):match("^%s*(%S+)%s*(.*)$")
        if sub and sub:lower() == "new" then addon.BoxBarsCommand(more); return true end
    end
    if prev then return prev(self, cmd, rest) end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
    local function Go()
        if not addon.GetDB() then if C_Timer and C_Timer.After then C_Timer.After(0, Go) end; return end
        if addon.Boxer and addon.Boxer("bars") then return end          -- BoxerUI is drawing them
        if addon.GetDB().bars == true then return end                  -- LazyBars was asked for
        if B.StartBars then B.StartBars() end
    end
    Go()
end)