-- Made from BoxerUI\Bars.lua by tools/sync_boxerui.ps1: change it there, not here.
BoxerUIAccent = BoxerUIAccent or { 0.31, 0.82, 0.77, hex = "4fd1c4" }; BoxerUITint = BoxerUITint or { 1, 1, 1 }
-- Forever Lazy's action bars (experimental, off to start with).
--
-- Why this is built the way it is. The action bar errors we had before ("cooldown, flyout and pet bar errors" that a /reload
-- cleared) came from our own code reaching into the game's buttons and bars, which left the game's code tainted. So:
--   1. The buttons are made by LibActionButton (libs\LibActionButton-1.0, BSD licence, kept whole with its notice). It builds
--      its own secure buttons and never shares the game's button code. We do not draw, update or click a button ourselves.
--   2. The game's own bars are only parked: moved under a hidden frame and their events switched off, once, out of combat,
--      and never touched again. Nothing of ours calls a function on a game button.
--   3. Paging (the bar changing when you shift form or stealth) is done by the game's own secure state driver and a secure
--      snippet on the bar, not by our Lua.
--   4. Everything that changes a bar (place, size, show, bindings, which spell sits where) waits for the end of combat when
--      the fight has started: B.Safe() queues it. The game refuses those changes in combat, and doing them anyway is what
--      leaves a trail of errors.
--   5. TaintLess (libs\TaintLess, unmodified) patches the game's few known taint bugs for every addon.
-- Off to start with: turn it on in /boxer, then /reload. A bar you did not ask for is never made.
local ADDON, ns = ...
local B = ns.FLB

-- the bars: where their spells live (the first slot of page 1) and the key bindings that go with them
B.BARS = {
    { id = 1, name = "Bar 1", first = 1,  bind = "ACTIONBUTTON",         paged = true, at = { "BOTTOM", 0, 14 } },
    { id = 2, name = "Bar 2", first = 61, bind = "MULTIACTIONBAR1BUTTON", at = { "BOTTOM", 0, 58 } },
    { id = 3, name = "Bar 3", first = 49, bind = "MULTIACTIONBAR2BUTTON", at = { "BOTTOM", 0, 102 } },
    { id = 4, name = "Bar 4", first = 25, bind = "MULTIACTIONBAR3BUTTON", at = { "RIGHT", -12, 0 }, column = true },
    { id = 5, name = "Bar 5", first = 37, bind = "MULTIACTIONBAR4BUTTON", at = { "RIGHT", -60, 0 }, column = true },
    { id = 6, name = "Bar 6", first = 145, bind = "MULTIACTIONBAR5BUTTON", at = { "BOTTOM", 0, 146 } },
    { id = 7, name = "Bar 7", first = 157, bind = "MULTIACTIONBAR6BUTTON", at = { "BOTTOM", 0, 190 } },
    { id = 8, name = "Bar 8", first = 169, bind = "MULTIACTIONBAR7BUTTON", at = { "BOTTOM", 0, 234 } },
}

-- the bars of the game's own that these replace (only these: the stance, pet, vehicle and micro bars are left alone)
local GAME_BARS = { "MainMenuBar", "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarLeft", "MultiBarRight",
    "MultiBar5", "MultiBar6", "MultiBar7" }

-- which action page the bar shows: the game's stance, form and stealth pages, else page 1 (the macro conditions are read by
-- the game, not by us). "possess" (a vehicle or a taken-over pet) is left to the game's own bar, which stays unparked for it.
local PAGE = "[bonusbar:1] 7; [bonusbar:2] 8; [bonusbar:3] 9; [bonusbar:4] 10; [bar:2] 2; [bar:3] 3; [bar:4] 4; [bar:5] 5; [bar:6] 6; 1"
local PAGES = 10
local SIZE, GAP = 36, 4

local function LAB() return LibStub and LibStub("LibActionButton-1.0-ElvUI", true) end

function B.BarsDB()
    local db = B.DB()
    db.bars = db.bars or { on = true }
    return db.bars
end
function B.BarDB(id)
    local d = B.BarsDB()
    -- a new set of bars: only the first is on, the rest are switched on one by one (BoxerUI > Action bars)
    d[id] = d[id] or { show = id == 1, perRow = 12 }
    return d[id]
end

-- changes that the game refuses in combat wait for the end of it
local waiting = {}
local watcher
function B.Safe(fn)
    if InCombatLockdown and InCombatLockdown() then
        waiting[#waiting + 1] = fn
        if not watcher then
            watcher = CreateFrame("Frame")
            watcher:SetScript("OnEvent", function(self)
                self:UnregisterEvent("PLAYER_REGEN_ENABLED")
                local list = waiting
                waiting = {}
                for _, f in ipairs(list) do pcall(f) end
            end)
        end
        watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
        return false
    end
    fn()
    return true
end

-- A field an addon has touched stays "tainted", and the game then refuses to move its own bars in a fight (and to cast from the
-- spellbook, which reads them). Clearing the field and making the table tidy itself hands it back clean.
local function Purge(t, key)
    if not issecurevariable then return end
    t[key] = nil
    local n = 42
    repeat
        if t[n] == nil then t[n] = nil end
        n = n + 1
    until issecurevariable(t, key) or n > 2000
end

-- park the game's bars: under a hidden frame, events off. Once, out of combat; never called on again.
local parked
function B.ParkGameBars()
    if parked then return end
    parked = true
    local hider = CreateFrame("Frame", "ForeverLazyBoxHidden", UIParent)
    hider:Hide()
    for _, name in ipairs(GAME_BARS) do
        local f = _G[name]
        if f and f.SetParent and not (f.IsForbidden and f:IsForbidden()) then
            f:SetParent(hider)
            if f.UnregisterAllEvents then f:UnregisterAllEvents() end
            if f.system then Purge(f, "isShownExternal") end
            -- HideBase: the plain hide, without the Edit Mode steps that would run as ours
            pcall(f.HideBase or f.Hide, f)
            -- invisible even if something (Edit Mode, a layout change) gives it back: the picture is kept at nothing
            pcall(f.SetAlpha, f, 0)
            if hooksecurefunc then pcall(hooksecurefunc, f, "SetAlpha", function(self, a) if a ~= 0 then self:SetAlpha(0) end end) end
        end
    end
    -- the game hands its bars back to the screen when Edit Mode or a layout change runs: put them away again, out of combat
    local acc = 0
    local watch = CreateFrame("Frame")
    watch:SetScript("OnUpdate", function(_, dt)
        acc = acc + dt
        if acc < 1 then return end
        acc = 0
        if InCombatLockdown and InCombatLockdown() then return end
        for _, name in ipairs(GAME_BARS) do
            local f = _G[name]
            if f and f.GetParent and f:GetParent() ~= hider and not (f.IsForbidden and f:IsForbidden()) then
                pcall(f.SetParent, f, hider)
                pcall(f.SetAlpha, f, 0)
            end
        end
    end)
end

-- the glass look for a button
local function Glass(button)
    local icon = button.icon or button.Icon
    if icon and icon.SetTexCoord then icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    if button.NormalTexture then button.NormalTexture:SetAlpha(0) end
    if button.SlotBackground then button.SlotBackground:Hide() end
    local back = CreateFrame("Frame", nil, button, "BackdropTemplate")
    back:SetPoint("TOPLEFT", -2, 2)
    back:SetPoint("BOTTOMRIGHT", 2, -2)
    back:SetFrameLevel(math.max(0, button:GetFrameLevel() - 1))
    back:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    back:SetBackdropColor(0.04 * BoxerUITint[1], 0.04 * BoxerUITint[2], 0.06 * BoxerUITint[3], 0.9)
    back:SetBackdropBorderColor(BoxerUIAccent[1], BoxerUIAccent[2], BoxerUIAccent[3], 0.55)
    button.glass = back
end

local bars = {}
B.barFrames = bars

local function BindKeys(bar, spec)
    if ClearOverrideBindings then ClearOverrideBindings(bar) end
    for i, button in ipairs(bar.buttons) do
        local command = spec.bind .. i
        local k1, k2 = GetBindingKey(command)
        for _, key in ipairs({ k1 or false, k2 or false }) do
            if key then SetOverrideBindingClick(bar, false, key, button:GetName(), "LeftButton") end
        end
    end
end

-- how many buttons to a row: what was chosen (or brought in from Dominos), else a side bar is a column
function B.BarPerRow(spec)
    local d = B.BarDB(spec.id)
    if spec.column and not d.imported and not d.perSet then return 1 end
    return math.max(1, math.min(12, d.perRow or 12))
end

-- the bars along the bottom that have not been dragged anywhere stack with no gaps: how many sit under this one
function B.BarsUnder(id)
    local n = 0
    for _, spec in ipairs(B.BARS) do
        if spec.id == id then break end
        local d = B.BarDB(spec.id)
        if not spec.column and d.show and not d.pos then n = n + 1 end
    end
    return n
end

-- a bar's size: 1 is the usual one
function B.BarScale(id) return B.BarDB(id).scale or 1 end

-- the height on screen of the unmoved bottom bars under this one, each at its own size
function B.BarsStack(id)
    local h = 0
    for _, spec in ipairs(B.BARS) do
        if spec.id == id then break end
        local d = B.BarDB(spec.id)
        if not spec.column and d.show and not d.pos then h = h + 44 * B.BarScale(spec.id) end
    end
    return h
end

-- how far in from the right edge an unmoved side bar stands: clear of the side bars before it, whatever their size
local function SideIn(id)
    local w = 12
    for _, spec in ipairs(B.BARS) do
        if spec.id == id then break end
        if spec.column then w = w + 48 * B.BarScale(spec.id) end
    end
    return w
end

local function Place(bar, spec)
    local d = B.BarDB(spec.id)
    local count = math.max(1, math.min(12, d.count or 12))
    local per = math.min(count, B.BarPerRow(spec))
    local vertical = per == 1 and count > 1
    for i, button in ipairs(bar.buttons) do
        button:ClearAllPoints()
        local row, col
        if vertical then row, col = i - 1, 0 else row, col = math.floor((i - 1) / per), (i - 1) % per end
        button:SetPoint("TOPLEFT", bar, "TOPLEFT", col * (SIZE + GAP), -row * (SIZE + GAP))
        button:SetShown(i <= count)
    end
    local cols = vertical and 1 or math.min(per, count)
    local rows = vertical and count or math.ceil(count / per)
    bar:SetSize(cols * (SIZE + GAP) - GAP, rows * (SIZE + GAP) - GAP)
    bar:SetScale(d.scale or 1)
    bar:SetAlpha(d.alpha or 1)
    bar:ClearAllPoints()
    if d.pos then bar:SetPoint(d.pos[1], UIParent, d.pos[4] or d.pos[1], d.pos[2], d.pos[3])
    elseif spec.column then bar:SetPoint(spec.at[1], UIParent, spec.at[1], -SideIn(spec.id) / (d.scale or 1), spec.at[3])
    else bar:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, ((B.BarsDB().low and 2 or 14) + B.BarsStack(spec.id)) / (d.scale or 1)) end
    bar:SetShown(d.show and not B.padHides and true or false)      -- the controller layout tucks them away (keys still work)
end
-- the page a bar was left on is kept, so it comes back after a reload. A page with nothing on it is never kept: one stray
-- wheel notch must not leave a bar blank for good.
function B.KeepPage(spec, page)
    if not page then return end
    local d = B.BarDB(spec.id)
    if page == math.floor((spec.first - 1) / 12) + 1 then d.home = nil; return end
    for i = 1, 12 do
        if HasAction and HasAction((page - 1) * 12 + i) then d.home = page; return end
    end
end

local function Build(spec)
    local lab = LAB()
    local bar = CreateFrame("Frame", "ForeverLazyBoxBar" .. spec.id, UIParent, "SecureHandlerStateTemplate, SecureHandlerMouseWheelTemplate")
    bar:SetFrameStrata("LOW")
    bar:SetMovable(true)
    bar.buttons = {}
    for i = 1, 12 do
        local button = lab:CreateButton(i, "ForeverLazyBoxBar" .. spec.id .. "Button" .. i, bar, {
            outOfRangeColoring = "button", tooltip = "enabled", showGrid = true, clickOnDown = false,
            hideElements = { macro = false, hotkey = false, equipped = false },
        })
        button:SetSize(SIZE, SIZE)
        -- right click casts on yourself, with or without Shift and friends (the game's secure code reads this; keys are left clicks)
        button:SetAttribute("*unit2", "player")
        -- with no target, a helpful spell is aimed at you by name (the game once sent one to the last person targeted)
        button:SetAttribute("_childupdate-aim", [[
            local slot = self:GetAttribute("action")
            local mine = message and slot and self:GetParent():GetAttribute("help" .. slot)
            self:SetAttribute("*unit1", mine and "player" or nil)
        ]])
        Glass(button)
        -- every bar can show any of the six pages (slots 1-72, like the game's page arrows) and the form pages (7-10, bar 1 only)
        for page = 1, PAGES do button:SetState(page, "action", (page - 1) * 12 + i) end
        -- bars 6 to 8 live past those pages
        local native = math.floor((spec.first - 1) / 12) + 1
        if native > PAGES then button:SetState(native, "action", (native - 1) * 12 + i) end
        bar.buttons[i] = button
    end
    -- the page a bar starts on: the one that holds its own slots
    bar:SetAttribute("nativepage", math.floor((spec.first - 1) / 12) + 1)
    if spec.paged then
        -- the game's own secure code moves the buttons to the page the conditions pick (forms and stealth); with none of those,
        -- the page you scrolled to stays
        bar:SetAttribute("_onstate-page", [[
            self:SetAttribute("driven", newstate)
            local s = newstate
            if newstate == 1 and self:GetAttribute("manualpage") then s = self:GetAttribute("manualpage") end
            self:SetAttribute("state", s)
            control:ChildUpdate("state", s)
            control:ChildUpdate("aim", self:GetAttribute("state-notarget") == 1)
        ]])
        RegisterStateDriver(bar, "page", PAGE)
    end
    -- Shift + mouse wheel over a bar turns its pages (up = the next one); the wheel alone never does. In the game's secure code, so it works in combat too.
    bar:EnableMouseWheel(true)
    bar:SetAttribute("_onmousewheel", [[
        if not IsShiftKeyDown() or (self:GetAttribute("driven") or 1) ~= 1 or (self:GetAttribute("nativepage") or 1) > 6 then return end
        local cur = self:GetAttribute("manualpage") or self:GetAttribute("nativepage") or 1
        if delta > 0 then cur = cur + 1 else cur = cur - 1 end
        if cur > 6 then cur = 1 elseif cur < 1 then cur = 6 end
        self:SetAttribute("manualpage", cur)
        self:SetAttribute("state", cur)
        control:ChildUpdate("state", cur)
        control:ChildUpdate("aim", self:GetAttribute("state-notarget") == 1)
    ]])
    bar:SetAttribute("_onstate-notarget", [[ control:ChildUpdate("aim", newstate == 1) ]])
    RegisterStateDriver(bar, "notarget", "[@target,noexists] 1; 0")
    -- what page it is on, said for a moment
    bar.pageText = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    bar.pageText:SetPoint("BOTTOM", bar, "TOP", 0, 4)
    bar.pageText:SetAlpha(0)
    bar:HookScript("OnMouseWheel", function(self)
        if not IsShiftKeyDown() then return end
        local page = self:GetAttribute("manualpage") or self:GetAttribute("nativepage")
        if page then
            B.KeepPage(spec, page)
            self.pageText:SetText("Page " .. page); self.pageText:SetAlpha(1); self.pageShown = GetTime()
        end
    end)
    bar:HookScript("OnUpdate", function(self)
        if self.pageShown and self.pageText then
            local left = 1.4 - (GetTime() - self.pageShown)
            if left <= 0 then self.pageText:SetAlpha(0); self.pageShown = nil else self.pageText:SetAlpha(math.min(1, left * 2)) end
        end
    end)
    -- a see-through handle over the bar, for layout mode: drag it to move the bar
    local mover = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
    mover:SetAllPoints(bar)
    mover:SetFrameStrata("DIALOG")
    mover:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
    mover:SetBackdropColor(BoxerUIAccent[1], BoxerUIAccent[2], BoxerUIAccent[3], 0.35)
    mover:EnableMouse(true)
    mover:RegisterForDrag("LeftButton")
    mover:SetScript("OnDragStart", function() B.Safe(function() bar:StartMoving() end) end)
    mover:SetScript("OnDragStop", function()
        bar:StopMovingOrSizing()
        local point, _, _, x, y = bar:GetPoint(1)
        if point then B.BarDB(spec.id).pos = { point, math.floor(x + 0.5), math.floor(y + 0.5) } end
    end)
    local label = mover:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    label:SetPoint("CENTER")
    label:SetText(spec.name)
    -- the wheel over the handle sizes the bar
    mover:EnableMouseWheel(true)
    mover:SetScript("OnMouseWheel", function(_, delta)
        B.SetBar(spec.id, "scale", B.BarScale(spec.id) + (delta > 0 and 0.1 or -0.1))
        if B.FeaturesRefresh then B.FeaturesRefresh() end
    end)
    mover:Hide()
    bar.mover = mover
    return bar
end

function B.BarsOn() return B.BarsDB().on == true end
function B.SetBars(on)
    B.BarsDB().on = on and true or false
    B.Print(on and "bars on: type /reload to make them" or "bars off: type /reload to get the game's bars back")
    if B.Refresh then B.Refresh() end
end

-- which action slots hold a helpful spell. The game only lets the buttons be told this out of combat; the aiming itself
-- follows your target and the bar's page in a fight too
local function Helpful(slot)
    if not GetActionInfo then return false end
    local kind, id = GetActionInfo(slot)
    if kind ~= "spell" or not id then return false end
    local ask = (C_Spell and C_Spell.IsSpellHelpful) or IsHelpfulSpell
    if not ask then return false end
    local ok, yes = pcall(ask, id)
    return ok and yes == true
end
function B.AimBars()
    if InCombatLockdown and InCombatLockdown() then return end
    local helps = {}
    for slot = 1, 120 do helps[slot] = Helpful(slot) end
    for _, bar in pairs(bars) do
        for slot = 1, 120 do bar:SetAttribute("help" .. slot, helps[slot] or nil) end
        if SecureHandlerExecute then
            pcall(SecureHandlerExecute, bar, "control:ChildUpdate(\"aim\", self:GetAttribute(\"state-notarget\") == 1)")
        end
    end
end

-- (re)place and bind every bar, out of combat
function B.UpdateBars()
    B.Safe(function()
        for _, spec in ipairs(B.BARS) do
            local bar = bars[spec.id]
            if bar then
                Place(bar, spec); BindKeys(bar, spec)
                -- the page turned to since login (else its own): set through the bar's secure code. Older versions saved it,
                -- and one stray wheel notch left a bar showing empty slots for good, so what they saved is thrown away
                B.BarDB(spec.id).page = nil
                local page = bar:GetAttribute("manualpage") or bar:GetAttribute("nativepage") or 1
                if SecureHandlerExecute then
                    pcall(SecureHandlerExecute, bar, "if (self:GetAttribute(\"driven\") or 1) == 1 then self:SetAttribute(\"state\", " .. page .. "); control:ChildUpdate(\"state\", " .. page .. ") end")
                end
            end
        end
    end)
end

-- Bring in where Dominos had its bars: place, how many buttons, how many to a row, size, and which bars were hidden. What is ON the
-- buttons needs no copying: Dominos and these bars both show the game's own action slots. Dominos' bar N shows slots (N-1)*12+1 on;
-- ours are the same slots under other numbers (our bar 2 is Dominos'' bar 6, bar 3 is 5, bar 4 is 3, bar 5 is 4).
-- Dominos' settings are only there while Dominos is switched on for this character, so: switch it on, /reload, run this, switch
-- it off, /reload.
function B.ImportDominos()
    local db = _G.DominosDB
    if not (type(db) == "table" and type(db.profiles) == "table") then
        B.Print("Dominos' settings are not loaded: switch Dominos on for this character (character screen, AddOns), /reload, run /lazy bars new import, then switch it off and /reload again")
        return false
    end
    local name = UnitName and UnitName("player")
    local realm = GetRealmName and GetRealmName()
    local key = db.profileKeys and (db.profileKeys[tostring(name) .. " - " .. tostring(realm)] or db.profileKeys[tostring(name)])
    local prof = key and db.profiles[key]
    if not (prof and type(prof.frames) == "table") then B.Print("Dominos has no layout saved for this character"); return false end
    local done = {}
    for _, spec in ipairs(B.BARS) do
        local id = math.floor((spec.first - 1) / 12) + 1
        local f = prof.frames[id] or prof.frames[tostring(id)]
        if type(f) == "table" then
            local d = B.BarDB(spec.id)
            d.show = not f.hidden
            d.count = tonumber(f.numButtons) or 12
            d.perRow = tonumber(f.columns) or d.count
            d.scale = tonumber(f.scale)
            d.alpha = tonumber(f.alpha)
            local point = f.point or "CENTER"
            d.pos = { point, math.floor((tonumber(f.x) or 0) + 0.5), math.floor((tonumber(f.y) or 0) + 0.5), f.relPoint or point }
            d.imported = true
            done[#done + 1] = spec.name .. " from Dominos bar " .. id .. (d.show and "" or " (hidden)")
        end
    end
    B.Print(#done > 0 and ("brought in " .. table.concat(done, "; ") .. ". Switch Dominos off and /reload to use them.") or "nothing to bring in")
    if B.UpdateBars then B.UpdateBars() end
    return #done > 0
end
-- the unit frames sit above the bottom bars: when a row of bars comes or goes, they move down or up with it
local function MoveFrames(dy)
    if dy == 0 then return end
    for _, name in ipairs({ "ForeverLazyPillboxDB", "PillboxUFDB" }) do
        local db = _G[name]
        if type(db) == "table" then
            for _, key in ipairs({ "playerY", "targetY", "totY", "petY", "swingY" }) do
                if type(db[key]) == "number" then db[key] = db[key] + dy end
            end
        end
    end
    for _, name in ipairs({ "PillboxUF_playerFrame", "PillboxUF_targetFrame", "PillboxUF_targettargetFrame", "PillboxUF_petFrame" }) do
        local f = _G[name]
        if f and f.GetPoint then
            local point, rel, relPoint, x, y = f:GetPoint(1)
            if point and y then f:ClearAllPoints(); f:SetPoint(point, rel or UIParent, relPoint or point, x, y + dy) end
        end
    end
end

local function Rows() return B.BarsUnder(0) end      -- there is no bar 0, so every bottom bar is counted

-- with no experience bar along the bottom, the bars (and the frames above them) drop into its room, and come back up with it
function B.SetBarsLow(low)
    low = low and true or false
    if not B.BarsOn() or (B.BarsDB().low or false) == low then return end
    B.Safe(function()
        if (B.BarsDB().low or false) == low then return end
        B.BarsDB().low = low
        if Rows() > 0 then MoveFrames(low and -12 or 12) end      -- only frames that sit on bars left at the bottom
        B.UpdateBars()
        if B.BuildStance then pcall(B.BuildStance) end
    end)
end
-- one setting of one bar, from the window: "show", "count", "perRow" or "scale"
function B.SetBar(id, key, value)
    if InCombatLockdown and InCombatLockdown() then B.Print("the bars can be changed after the fight"); return false end
    local d = B.BarDB(id)
    local before = B.BarsStack(0)
    if key == "show" then d.show = value and true or false
    elseif key == "count" then d.count = math.max(1, math.min(12, value))
    elseif key == "perRow" then d.perRow = math.max(1, math.min(12, value)); d.perSet = true
    elseif key == "scale" then
        local old, new = d.scale or 1, math.floor(math.max(0.6, math.min(1.6, value)) * 10 + 0.5) / 10
        -- a bar that has been dragged stays where it was put
        if d.pos then d.pos[2], d.pos[3] = d.pos[2] * old / new, d.pos[3] * old / new end
        d.scale = new
    end
    if (key == "show" or key == "scale") and B.BarsOn() then MoveFrames(B.BarsStack(0) - before) end
    B.UpdateBars()
    if B.BuildStance then pcall(B.BuildStance) end
    return true
end

-- as the bars load, each goes to the page it was left on (else its own); a form or stealth page still wins
function B.BarsHome()
    B.Safe(function()
        if not SecureHandlerExecute then return end
        for _, spec in ipairs(B.BARS) do
            local bar, home = bars[spec.id], B.BarDB(spec.id).home
            if bar then
                pcall(SecureHandlerExecute, bar, "self:SetAttribute(\"manualpage\", " .. (tonumber(home) or "nil") .. ")\n" .. [[
                    if (self:GetAttribute("driven") or 1) == 1 then
                        local page = self:GetAttribute("manualpage") or self:GetAttribute("nativepage") or 1
                        self:SetAttribute("state", page); control:ChildUpdate("state", page)
                    end
                ]])
            end
        end
    end)
end

-- layout mode: the handles show over the bars (only out of combat)
function B.BarsLayout(on)
    B.Safe(function() for _, bar in pairs(bars) do bar.mover:SetShown(on and bar:IsShown()) end end)
end

function B.StartBars()
    if not B.BarsOn() then return false end
    -- another bar addon is in charge of the bars: two of them would fight over the same buttons
    local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if isLoaded then
        for _, other in ipairs({ "Dominos", "Bartender4", "ElvUI", "LazyBars" }) do
            if isLoaded(other) then B.Print(other .. " is running your action bars, so Forever Lazy's bars stay off (turn " .. other .. " off to use them)"); return false end
        end
    end
    local lab = LAB()
    if not lab then B.Print("the bars need LibActionButton, which did not load: bars stay off"); return false end
    B.Safe(function()
        B.ParkGameBars()
        for _, spec in ipairs(B.BARS) do bars[spec.id] = Build(spec) end
        B.UpdateBars()
        B.BarsHome()          -- at once, so a bar is never seen on the wrong page
        B.AimBars()
    end)
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("UPDATE_BINDINGS")
    ev:RegisterEvent("PLAYER_ENTERING_WORLD")
    ev:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
    ev:RegisterEvent("SPELLS_CHANGED")
    ev:RegisterEvent("PLAYER_REGEN_ENABLED")
    ev:SetScript("OnEvent", function(_, event, login, reload)
        if event == "ACTIONBAR_SLOT_CHANGED" or event == "SPELLS_CHANGED" or event == "PLAYER_REGEN_ENABLED" then
            B.AimBars()
            return
        end
        B.UpdateBars()
        B.AimBars()
        if event == "PLAYER_ENTERING_WORLD" and (login or reload) then
            B.BarsHome()
            if C_Timer and C_Timer.After then C_Timer.After(3, B.BarsHome) end      -- in case the slots were not ready yet
        end
    end)
    return true
end
