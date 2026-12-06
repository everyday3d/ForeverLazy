-- LazyBars: movable action bars, plus the pet, stance, experience, bag and menu bars, in place of the game's. They use the game's own action
-- slots and key bindings, so your spells and keys are already on them. Off until switched on.
--   /lazy bars on|off          use them (then /reload)
--   /lazy bars move            move, size and shape the bars (again to lock them)
--   /lazy bars skin <name>     classic, capsule, royal, dragon, tavern, frost, arcane
--   /lazy bars copy            use the places noted from Dominos or Bartender4 (also picked up by itself)
--   /lazy bars <n> on|off|buttons N|columns N|spacing N|size N
--   /lazy bars reset           back to the starting layout
local ADDON, ns = ...
local L = ns.L
local addon = ns.addon
local function LookSkin(b) return addon.Look and addon.Look.Skin(b) or b end
local Print = addon.Print

local function DB() return addon.GetDB() end

-- Calls on the game's own frames go through securecallfunction: its layout code runs inside them (hiding a bar makes the
-- game re-lay its other bars), and run as plain calls everything it wrote was marked as mine, which broke its action buttons
local function Sec(obj, name, ...)
    local fn = obj[name]
    if not fn then return end
    if securecallfunction then return securecallfunction(fn, obj, ...) end
    return fn(obj, ...)
end
addon.BarsSec = Sec

-- the game's own "statehidden" flag, set the way Dominos does: with no attribute handlers run (they would run as my code)
local function StateHidden(b)
    if b.SetAttributeNoHandler then Sec(b, "SetAttributeNoHandler", "statehidden", true) else Sec(b, "SetAttribute", "statehidden", true) end
end

local NUM_BARS = 14
local PER_BAR = 12
-- which of the game's action pages each bar shows. Bar 2 is the game's "Action Bar 2" and so on, and the numbering
-- matches Dominos, so a copied layout lands on the same spells
local PAGE = { 1, 6, 5, 3, 4, 13, 14, 15, 2, 7, 8, 9, 10, 11 }
-- the key binding the game has for a page's twelve slots
local COMMAND = {
    [1] = "ACTIONBUTTON", [3] = "MULTIACTIONBAR3BUTTON", [4] = "MULTIACTIONBAR4BUTTON", [5] = "MULTIACTIONBAR2BUTTON",
    [6] = "MULTIACTIONBAR1BUTTON", [13] = "MULTIACTIONBAR5BUTTON", [14] = "MULTIACTIONBAR6BUTTON", [15] = "MULTIACTIONBAR7BUTTON",
}
local SIZE = 45           -- the game's action button
local SMALL = 30          -- pet and stance buttons
local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\media\\"

function addon.BarsSlot(bar, i) return (PAGE[bar] - 1) * PER_BAR + i end

function addon.BarsCommand(slot)
    local page = math.floor((slot - 1) / PER_BAR) + 1
    return COMMAND[page] and (COMMAND[page] .. ((slot - 1) % PER_BAR + 1)) or nil
end

function addon.BarsShortKey(key)
    if not key or key == "" then return "" end
    key = key:upper()
    key = key:gsub("SHIFT%-", "s"):gsub("CTRL%-", "c"):gsub("ALT%-", "a")
    key = key:gsub("MOUSEWHEELUP", "WU"):gsub("MOUSEWHEELDOWN", "WD"):gsub("MIDDLEMOUSE", "M3"):gsub("BUTTON", "M")
    key = key:gsub("NUMPAD", "N"):gsub("PAGEUP", "PU"):gsub("PAGEDOWN", "PD"):gsub("SPACE", "Sp"):gsub("INSERT", "Ins")
    key = key:gsub("DELETE", "Del"):gsub("HOME", "Hm"):gsub("CAPSLOCK", "Cap"):gsub("BACKSPACE", "Bks")
    return key
end

-- the size of a bar's box, and where button i sits in it (from the top left)
function addon.BarsShape(n, cols, spacing, pad, size)
    cols = math.max(1, math.min(cols or n, n))
    local rows = math.ceil(n / cols)
    local w = cols * size + (cols - 1) * spacing + pad * 2
    local h = rows * size + (rows - 1) * spacing + pad * 2
    return w, h, cols, rows
end

local function Spot(i, cols, spacing, pad, size)
    local row, col = math.floor((i - 1) / cols), (i - 1) % cols
    return pad + col * (size + spacing), -(pad + row * (size + spacing))
end

--------------------------------------------------------------------------------
-- Settings: each character has its own layout
--------------------------------------------------------------------------------
local function CharKey()
    return (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "?")
end

-- the bars the game itself was showing stay shown
local function DefaultLayout()
    local bl, br, r1, r2
    if GetActionBarToggles then bl, br, r1, r2 = GetActionBarToggles() end
    local layout = { bars = {} }
    local function bar(n, on, point, x, y, cols)
        layout.bars[n] = { on = on, n = PER_BAR, cols = cols or PER_BAR, spacing = 2, pad = 2, scale = 1, point = point, x = x, y = y }
    end
    bar(1, true, "BOTTOM", 0, 42)
    bar(2, bl and true or false, "BOTTOM", 0, 91)
    bar(3, br and true or false, "BOTTOM", 0, 140)
    bar(4, r1 and true or false, "RIGHT", -4, 0, 1)
    bar(5, r2 and true or false, "RIGHT", -53, 0, 1)
    for n = 6, NUM_BARS do bar(n, false, "CENTER", 0, (n - 10) * 49) end
    layout.pet = { on = true, spacing = 6, pad = 2, scale = 1, point = "BOTTOM", x = 0, y = 196 }
    layout.stance = { on = true, spacing = 2, pad = 2, scale = 1, point = "BOTTOM", x = -330, y = 196 }
    for key, c in pairs(addon.ExtraDefaults and addon.ExtraDefaults() or {}) do layout[key] = c end
    return layout
end
addon.BarsDefaultLayout = DefaultLayout

local function Layout()
    local db = DB()
    db.barsLayouts = db.barsLayouts or {}
    local key = CharKey()
    local layout = db.barsLayouts[key]
    if not layout then
        layout = DefaultLayout()
        db.barsLayouts[key] = layout
    end
    -- layouts saved before there were experience, bag and menu bars
    for extra, c in pairs(addon.ExtraDefaults and addon.ExtraDefaults() or {}) do layout[extra] = layout[extra] or c end
    return layout
end
addon.BarsLayout = Layout

local function Config(which)
    local layout = Layout()
    if type(which) == "number" then return layout.bars[which] end
    return layout[which]
end

--------------------------------------------------------------------------------
-- Copying a Dominos layout (its frames table: numbers are action bars, "pet" the pet bar, "class" the stance bar).
-- Dominos leaves a setting out when it is the usual one
--------------------------------------------------------------------------------
local function FromFrame(f, base, count)
    local c = {
        on = not f.hidden and f.alpha ~= 0,
        spacing = f.spacing or base.spacing, pad = f.padW or base.pad, scale = f.scale or 1,
        point = f.point or base.point, relPoint = f.relPoint, x = f.x or 0, y = f.y or 0,
    }
    if count then
        c.n = math.max(1, math.min(PER_BAR, f.numButtons or PER_BAR))
        c.cols = math.max(1, math.min(c.n, f.columns or c.n))
    end
    local a = f.anchor
    if type(a) == "table" and a.relFrame then
        local to = tonumber(a.relFrame) or (a.relFrame == "pet" and "pet") or (a.relFrame == "class" and "stance") or nil
        if to and not a.relFrameGroup then
            c.anchor = { to = to, point = a.point, relPoint = a.relPoint or a.point, x = a.x or 0, y = a.y or 0 }
        end
    end
    return c
end

function addon.BarsFromDominos(frames)
    local layout = DefaultLayout()
    for n = 1, NUM_BARS do
        local f = frames[n] or frames[tostring(n)]
        if f then
            layout.bars[n] = FromFrame(f, { spacing = 2, pad = 2, point = "BOTTOM" }, true)
        else
            layout.bars[n].on = false
        end
    end
    if frames.pet then layout.pet = FromFrame(frames.pet, { spacing = 6, pad = 2, point = "CENTER" }) end
    if frames.class then layout.stance = FromFrame(frames.class, { spacing = 2, pad = 2, point = "CENTER" }) end
    if addon.ExtraFromDominos then addon.ExtraFromDominos(frames, layout) end
    return layout
end

-- Dominos only has its settings in memory while it is on
local function DominosFrames()
    local D = _G.Dominos
    if D and D.db and D.db.profile and D.db.profile.frames then return D.db.profile.frames end
    local saved = _G.DominosDB
    if not (saved and saved.profiles) then return nil end
    local name, realm = UnitName("player"), GetRealmName and GetRealmName() or ""
    local keys = saved.profileKeys or {}
    local profile = keys[name .. " - " .. realm] or keys[name] or "Default"
    return saved.profiles[profile] and saved.profiles[profile].frames
end

--------------------------------------------------------------------------------
-- Picking up where another bar addon has its bars. Its settings can only be read while it is on, so they are noted
-- down then, for each character, and used once LazyBars takes over
--------------------------------------------------------------------------------
local function IsOn(name)
    return C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(name) and true or false
end

-- a bar as it stands on the screen: how many buttons, how they are laid out, how big and where
function addon.BarsMeasure(names, size)
    local list = {}
    for _, name in ipairs(names) do
        local b = _G[name]
        if b and b.IsVisible and b:IsVisible() then
            local x, y = b:GetCenter()
            local s = b:GetEffectiveScale() / UIParent:GetEffectiveScale()
            if x then list[#list + 1] = { x * s, y * s, b:GetWidth() * s } end
        end
    end
    if #list == 0 then return nil end
    local w, cols = list[1][3], 0
    local left, top = math.huge, -math.huge
    for _, p in ipairs(list) do
        left, top = math.min(left, p[1] - w / 2), math.max(top, p[2] + w / 2)
        if math.abs(p[2] - list[1][2]) < w / 2 then cols = cols + 1 end
    end
    local gap = 0
    if cols > 1 then gap = math.abs(list[2][1] - list[1][1]) - w
    elseif #list > 1 then gap = math.abs(list[2][2] - list[1][2]) - w end
    local scale = math.floor(math.max(0.4, math.min(2.5, w / size)) * 100 + 0.5) / 100
    local pad = 2
    return { on = true, n = #list, cols = cols, pad = pad, scale = scale,
        spacing = math.floor(math.max(-2, math.min(30, gap / scale)) + 0.5),
        point = "TOPLEFT", relPoint = "BOTTOMLEFT", x = left / scale - pad, y = top / scale + pad }
end

local function Numbered(prefix, from, count)
    local names = {}
    for i = 1, count do names[i] = prefix .. (from + i) end
    return names
end

-- Bartender4's buttons are numbered by action slot
local function FromBartender()
    local layout, found = DefaultLayout(), false
    for n = 1, NUM_BARS do
        local m = addon.BarsMeasure(Numbered("BT4Button", addon.BarsSlot(n, 1) - 1, PER_BAR), SIZE)
        if m then layout.bars[n], found = m, true else layout.bars[n].on = false end
    end
    if not found then return nil end
    layout.pet = addon.BarsMeasure(Numbered("BT4PetButton", 0, 10), SMALL) or layout.pet
    layout.stance = addon.BarsMeasure(Numbered("BT4StanceButton", 0, 10), SMALL) or layout.stance
    return layout
end

local function Copied(t)
    if type(t) ~= "table" then return t end
    local c = {}
    for k, v in pairs(t) do c[k] = Copied(v) end
    return c
end

-- note down the other addon's layout; says which addon, or nil when there is none to read
function addon.BarsPickUp()
    local db = DB()
    if not db then return nil end
    local from, layout
    local frames = DominosFrames()
    if frames then from, layout = "Dominos", addon.BarsFromDominos(frames)
    elseif IsOn("Bartender4") then from, layout = "Bartender4", FromBartender() end
    if not layout then return nil end
    db.barsPickup = db.barsPickup or {}
    local first = not db.barsPickup[CharKey()]
    db.barsPickup[CharKey()] = { from = from, layout = layout }
    if first and IsOn(from) and db.bars ~= false then
        Print(string.format(L("Noted where %s has your bars. LazyBars will use those places if you turn %s off and tick LazyBars."), from, from))
    end
    return from
end

-- put the noted layout to use; never over places I have set myself, unless asked to
local function UsePickUp(asked)
    local db = DB()
    local noted = db.barsPickup and db.barsPickup[CharKey()]
    if not noted then return nil end
    db.barsLayouts = db.barsLayouts or {}
    local current = db.barsLayouts[CharKey()]
    if current and current.mine and not asked then return nil end
    db.barsLayouts[CharKey()] = Copied(noted.layout)
    return noted.from
end

function addon.BarsCopy()
    addon.BarsPickUp()
    local from = UsePickUp(true)
    if not from then
        Print(L("No bar places noted for this character yet. Log in once with your other bar addon on, then press this again."))
        return false
    end
    local shown = 0
    for n = 1, NUM_BARS do if DB().barsLayouts[CharKey()].bars[n].on then shown = shown + 1 end end
    Print(string.format(L("Using your %s bar places: %d action bars."), from, shown))
    if IsOn(from) then
        Print(string.format(L("Now turn %s off in the AddOns list, tick LazyBars, and /reload."), from))
    elseif addon.BarsRefresh then
        addon.BarsRefresh()
    end
    return true
end
--------------------------------------------------------------------------------
-- Frames
--------------------------------------------------------------------------------
local bars = {}                    -- [1..14], .pet, .stance
local running = false
local pending = false              -- something changed in combat
local moving = false
local gridUp = false
local hidden, wrapper

local function OtherBarsAddon()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded
    if not loaded then return nil end
    for _, name in ipairs({ "Dominos", "Bartender4" }) do
        if loaded(name) then return name end
    end
    return nil
end

function addon.BarsRunning() return running end

local function NewBar(key)
    local f = CreateFrame("Frame", "ForeverLazyBar" .. key, UIParent, "SecureHandlerStateTemplate")
    f:SetFrameStrata("LOW")
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f.key = key
    f.buttons = {}
    return f
end

local function SetKeyText(button)
    local hot = button.HotKey
    if not hot then return end
    local text = ""
    if DB().barsKeys ~= false then text = addon.BarsShortKey(button.lazyKey) end
    hot:SetText(text)
    hot:SetShown(text ~= "")
end

-- an empty slot is see-through (alpha may change in combat), unless a spell is being dragged
local function Fade(button)
    local slot = button:GetAttribute("action")
    local filled = slot and HasAction and HasAction(slot)
    button:SetAlpha((filled or gridUp or moving or DB().barsEmpty == true) and 1 or 0)
end

local function FadeAll()
    for n = 1, NUM_BARS do
        local f = bars[n]
        if f then for _, b in ipairs(f.buttons) do Fade(b) end end
    end
end

-- every key bound to any of these commands (a command can have more than two)
local function KeysFor(...)
    local keys = {}
    if not GetBindingKey then return keys end
    for i = 1, select("#", ...) do
        local command = select(i, ...)
        if command then
            for _, key in ipairs({ GetBindingKey(command) }) do keys[#keys + 1] = key end
        end
    end
    return keys
end

-- the keys of a slot: the game's binding, and any set on the same slot's button in Dominos or Bartender4.
-- Dominos numbers its buttons by slot, but skips the twelve totem slots: slot 145 is its button 133
local function Keys(slot)
    local dominos = slot <= 132 and slot or slot - 12
    return KeysFor(addon.BarsCommand(slot), "CLICK DominosActionButton" .. dominos .. ":HOTKEY",
        "CLICK BT4Button" .. slot .. ":Keybind", "CLICK BT4Button" .. slot .. ":LeftButton")
end

local function Bind(button)
    local bind = button.bind
    ClearOverrideBindings(bind)
    local keys = Keys(button.slot)
    for _, key in ipairs(keys) do SetOverrideBindingClick(bind, false, key, bind:GetName(), "HOTKEY") end
    button.lazyKey = keys[1]
    SetKeyText(button)
end

local function BindAll()
    if InCombatLockdown() then pending = true; return end
    for n = 1, NUM_BARS do
        local f = bars[n]
        if f then for _, b in ipairs(f.buttons) do Bind(b) end end
    end
end

-- a hidden second button takes the key presses, so spells cast on the way down if the game is set that way
local function AddKeyButton(button)
    local bind = CreateFrame("Button", "$parentKey", button, "SecureActionButtonTemplate")
    bind:SetAttribute("type", "action")
    bind:SetAttribute("typerelease", "actionrelease")
    for _, a in ipairs({ "action", "checkfocuscast", "checkmouseovercast", "checkselfcast", "flyoutDirection", "pressAndHoldAction", "unit" }) do
        bind:SetAttribute("useparent-" .. a, true)
    end
    bind:SetAttribute("clickbutton", button)
    bind:EnableMouseWheel(true)
    bind:RegisterForClicks("AnyUp", "AnyDown")
    bind:SetScript("PreClick", function(self, _, down)
        local owner = self:GetParent()
        if down then owner:SetButtonState("PUSHED") else owner:SetButtonState("NORMAL") end
    end)
    SecureHandlerWrapScript(bind, "OnClick", wrapper, [[
        if button == "HOTKEY" then
            if GetActionInfo(self:GetEffectiveAttribute("action")) == "flyout" then
                self:SetAttribute("type", "click")
                return "LeftButton", "flyout"
            end
            return "LeftButton"
        end
    ]], [[
        if message == "flyout" then self:SetAttribute("type", "action") end
    ]])
    button.bind = bind
end

-- Cooldowns, drawn by me. The game will not draw its own on a button an addon set up while the numbers are hidden from
-- addons, so each button gets a swipe of mine, fed with the game's "duration object", which an addon may hand straight on
local function Swipe(button)
    local mine = button.lazyCooldown
    local slot = button:GetAttribute("action")
    if not mine or not slot then return end
    if not (HasAction and HasAction(slot)) then mine:Clear(); return end
    if mine.SetCooldownFromDurationObject then
        local duration, via
        if C_ActionBar and C_ActionBar.GetActionCooldownDuration then
            local ok, d = pcall(C_ActionBar.GetActionCooldownDuration, slot)
            if ok then duration, via = d, "action" end
        end
        if type(duration) == "nil" and C_Spell and C_Spell.GetSpellCooldownDuration and GetActionInfo then
            local kind, id = GetActionInfo(slot)
            if (kind == "spell" or kind == "macro") and id then
                local ok, d = pcall(C_Spell.GetSpellCooldownDuration, id)
                if ok then duration, via = d, "spell" end
            end
        end
        if type(duration) ~= "nil" and pcall(mine.SetCooldownFromDurationObject, mine, duration, true) then
            DB().barsCooldownVia = via
            return
        end
    end
    -- items, and clients without duration objects
    local ok = pcall(function()
        local start, length = GetActionCooldown(slot)
        mine:SetCooldown(start, length)
    end)
    if not ok then mine:Clear() end
end

local function SwipeAll()
    for n = 1, NUM_BARS do
        local f = bars[n]
        if f then for _, b in ipairs(f.buttons) do Swipe(b) end end
    end
end

local function AddSwipe(button)
    local mine = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    mine:SetAllPoints(button.icon or button)
    local theirs = button.cooldown
    if theirs then
        mine:SetFrameLevel(theirs:GetFrameLevel())
        theirs:SetAlpha(0)
    end
    button.lazyCooldown = mine
end

--------------------------------------------------------------------------------
-- Drawing my action buttons. They are built from the game's button art plus its secure clicking, and deliberately not
-- from its ActionBarButtonTemplate: that one adds the button to the list the game walks to update its own bars, and one
-- button of an addon's in that list makes the rest of the walk fail with errors on hidden numbers. So I draw them.
--------------------------------------------------------------------------------
local function Secret(v) return issecretvalue and issecretvalue(v) end

-- a yes or no from the game, or nil when it is hidden from addons or the question cannot be asked
local function Ask(fn, ...)
    if not fn then return nil end
    local ok, a, b = pcall(fn, ...)
    if not ok or Secret(a) then return nil end
    if Secret(b) then b = nil end
    return a, b
end

local function Api(name) return (C_ActionBar and C_ActionBar[name]) or _G[name] end

local function SetCount(b, slot)
    local text = b.Count
    if not text then return end
    if C_ActionBar and C_ActionBar.GetActionDisplayCount then
        -- the game words it; the answer may be hidden, which a text may still be given
        if pcall(function() text:SetText(C_ActionBar.GetActionDisplayCount(slot)) end) then return end
    end
    if Ask(IsConsumableAction, slot) or Ask(IsStackableAction, slot) then
        pcall(function() text:SetText(GetActionCount(slot)) end)
    else
        text:SetText("")
    end
end

local function Glow(b, on)
    local tex, anim = b.SpellHighlightTexture, b.SpellHighlightAnim
    if not tex then return end
    tex:SetShown(on)
    if anim then
        if on then anim:Play() else anim:Stop() end
    end
end

local function Glowing(slot)
    if not GetActionInfo then return false end
    local kind, id, sub = GetActionInfo(slot)
    if Secret(id) or not (kind == "spell" or (kind == "macro" and sub == "spell")) then return false end
    local overlayed = (C_SpellActivationOverlay and C_SpellActivationOverlay.IsSpellOverlayed) or IsSpellOverlayed
    return Ask(overlayed, id) and true or false
end

-- what is in the slot: picture, count, macro name, worn-item rim, proc glow
local function Draw(b)
    local slot = b:GetAttribute("action")
    if not slot then return end
    local filled = HasAction and HasAction(slot)
    if b.icon then
        local texture
        if filled and GetActionTexture then texture = GetActionTexture(slot) end
        if type(texture) ~= "nil" then b.icon:SetTexture(texture); b.icon:Show() else b.icon:Hide() end
    end
    if filled then SetCount(b, slot) elseif b.Count then b.Count:SetText("") end
    if b.Name then
        local name
        if filled and GetActionText then name = GetActionText(slot) end
        if type(name) == "nil" then name = "" end
        b.Name:SetText(name)
    end
    if b.Border then
        local worn = filled and Ask(Api("IsEquippedAction"), slot)
        if worn then b.Border:SetVertexColor(0, 1, 0, 0.35) end
        b.Border:SetShown(worn and true or false)
    end
    Glow(b, filled and Glowing(slot) or false)
end

-- what changes from moment to moment: usable, in range, being cast
local function Shade(b)
    local slot = b:GetAttribute("action")
    if not slot or not (HasAction and HasAction(slot)) then
        if b.SetChecked then b:SetChecked(false) end
        return
    end
    local usable, noMana = Ask(Api("IsUsableAction"), slot)
    local far = Ask(Api("IsActionInRange"), slot) == false
    local r, g, bl, grey = 1, 1, 1, false
    local tinted = DB().rangeColor == true
    if far and tinted then r, g, bl, grey = 1, 0.3, 0.1, true
    elseif usable == false then
        if noMana then r, g, bl, grey = 0.4, 0.4, 1, tinted else r, g, bl = 0.4, 0.4, 0.4 end
    end
    if b.icon then
        b.icon:SetVertexColor(r, g, bl)
        if b.icon.SetDesaturated then b.icon:SetDesaturated(grey) end
    end
    if b.HotKey then
        if far then b.HotKey:SetVertexColor(1, 0.2, 0.2) else b.HotKey:SetVertexColor(0.8, 0.8, 0.8) end
    end
    if b.SetChecked then
        local on = Ask(Api("IsCurrentAction"), slot) or Ask(Api("IsAutoRepeatAction"), slot)
        b:SetChecked(on and true or false)
    end
end

local function EachButton(fn)
    for n = 1, NUM_BARS do
        local f = bars[n]
        if f then for _, b in ipairs(f.buttons) do fn(b) end end
    end
end

local function DrawAll() EachButton(function(b) Draw(b); Shade(b) end) end

local function Tooltip(self)
    local slot = self:GetAttribute("action")
    if not (GameTooltip and slot and HasAction and HasAction(slot)) then return end
    if GameTooltip_SetDefaultAnchor and GetCVar and GetCVar("UberTooltips") == "1" then
        GameTooltip_SetDefaultAnchor(GameTooltip, self)
    else
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    end
    GameTooltip:SetAction(slot)
    GameTooltip:Show()
end

-- picking up and putting down, out of combat only, as the game allows
local function PickUp(self)
    if InCombatLockdown() or not PickupAction then return end
    local locked = GetCVar and GetCVar("lockActionBars") == "1"
    if locked and not (IsModifiedClick and IsModifiedClick("PICKUPACTION")) then return end
    PickupAction(self:GetAttribute("action"))
    Draw(self)
end

local function PutDown(self)
    if InCombatLockdown() or not PlaceAction then return end
    PlaceAction(self:GetAttribute("action"))
    Draw(self)
end

local function Wire(b)
    b:SetAttribute("type", "action")
    b:SetAttribute("typerelease", "actionrelease")
    -- the mouse acts on letting go, so that dragging a spell off does not cast it; keys have their own button
    b:SetAttribute("useOnKeyDown", false)
    for _, a in ipairs({ "checkselfcast", "checkfocuscast", "checkmouseovercast" }) do b:SetAttribute(a, true) end
    b:RegisterForClicks("AnyUp")
    b:RegisterForDrag("LeftButton", "RightButton")
    b:HookScript("OnDragStart", PickUp)
    b:SetScript("OnReceiveDrag", PutDown)
    b:SetScript("PostClick", Shade)
    b:HookScript("OnEnter", Tooltip)
    b:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
end

local function MakeActionButton(f, bar, i)    local slot = addon.BarsSlot(bar, i)
    local b = CreateFrame("CheckButton", "ForeverLazyBarButton" .. slot, f, "ActionButtonTemplate, SecureActionButtonTemplate")
    b.slot = slot
    b:SetID(0)
    b:SetAttribute("showgrid", 1)          -- the game never hides it: empty ones are made see-through instead
    b:SetAttribute("index", i)
    b:SetAttribute("action", slot)
    b:EnableMouseWheel(true)
    Wire(b)
    if bar == 1 then
        b:SetAttribute("_childupdate-page", [[
            self:SetAttribute("action", (message - 1) * 12 + self:GetAttribute("index"))
        ]])
    end
    AddKeyButton(b)
    AddSwipe(b)
    b:HookScript("OnAttributeChanged", function(self, name) if name == "action" then Fade(self); Swipe(self); Draw(self); Shade(self) end end)
    if b.Name then b.Name:SetShown(DB().barsMacroNames ~= false) end
    b:Show()
    return b
end

-- bar 1 turns its page with forms, stances, stealth and the page keys, as the game's own main bar does
local PAGE_RULE = "[overridebar][possessbar][vehicleui][shapeshift]override;[bonusbar:5]11;[bar:2]2;[bar:3]3;[bar:4]4;[bar:5]5;[bar:6]6;"
    .. "[bonusbar:1]7;[bonusbar:2]8;[bonusbar:3]9;[bonusbar:4]10;1"

local function StartPaging(f)
    f:SetAttribute("_onstate-page", [[
        local page = tonumber(newstate)
        if not page then
            if HasVehicleActionBar and HasVehicleActionBar() then
                page = GetVehicleBarIndex()
            elseif HasOverrideActionBar and HasOverrideActionBar() then
                page = GetOverrideBarIndex()
            elseif HasTempShapeshiftActionBar and HasTempShapeshiftActionBar() then
                page = GetTempShapeshiftBarIndex()
            else
                page = 1
            end
        end
        control:ChildUpdate("page", page)
    ]])
    RegisterStateDriver(f, "page", PAGE_RULE)
end

local function ActionBar(n)
    local f = bars[n]
    if f then return f end
    f = NewBar(n)
    for _, a in ipairs({ "checkselfcast", "checkfocuscast", "checkmouseovercast" }) do f:SetAttribute(a, true) end
    for i = 1, PER_BAR do f.buttons[i] = MakeActionButton(f, n, i) end
    bars[n] = f
    if n == 1 then StartPaging(f) end
    return f
end

--------------------------------------------------------------------------------
-- Pet and stance bars
--------------------------------------------------------------------------------
local function PetButton(i)
    return (_G.PetActionBar and _G.PetActionBar.actionButtons and _G.PetActionBar.actionButtons[i]) or _G["PetActionButton" .. i]
end

local function PetBar()
    if bars.pet then return bars.pet end
    local f = NewBar("pet")
    for i = 1, (NUM_PET_ACTION_SLOTS or 10) do
        local b = PetButton(i)
        if b then
            b:SetParent(f)
            f.buttons[#f.buttons + 1] = b
        end
    end
    if _G.PetActionBar then _G.PetActionBar:SetParent(hidden) end
    bars.pet = f
    return f
end

local function NumForms() return GetNumShapeshiftForms and GetNumShapeshiftForms() or 0 end

local function UpdateStances()
    local f = bars.stance
    if not f then return end
    for i, b in ipairs(f.buttons) do
        local texture, active, castable = GetShapeshiftFormInfo(i)
        if type(texture) ~= "nil" then b.icon:SetTexture(texture) end
        if not Secret(castable) then
            local c = castable and 1 or 0.4
            b.icon:SetVertexColor(c, c, c)
        end
        if not Secret(active) then b:SetChecked(active and true or false) end
        if b.cooldown and GetShapeshiftFormCooldown then
            pcall(function()
                local start, duration = GetShapeshiftFormCooldown(i)
                b.cooldown:SetCooldown(start, duration)
            end)
        end
    end
end

local function StanceBar()
    local f = bars.stance
    if not f then
        f = NewBar("stance")
        bars.stance = f
        local old = _G.StanceBar
        if old then
            Sec(old, "UnregisterAllEvents")
            Sec(old, "Hide")
            Sec(old, "SetParent", hidden)
            for _, b in pairs(old.actionButtons or {}) do
                Sec(b, "UnregisterAllEvents")
                StateHidden(b)
                Sec(b, "Hide")
            end
        end
    end
    for i = #f.buttons + 1, NumForms() do
        local b = CreateFrame("CheckButton", "ForeverLazyStanceButton" .. i, f, "StanceButtonTemplate", i)
        b:SetID(i)
        b:SetScript("OnUpdate", nil)
        if b.SlotBackground then b.SlotBackground:Hide() end
        f.buttons[i] = b
    end
    return f
end

local function ClickKeys(button, keys)
    local name = button.GetName and button:GetName()
    if not name then return end
    ClearOverrideBindings(button)
    for _, key in ipairs(keys) do SetOverrideBindingClick(button, false, key, name, "LeftButton") end
end

-- the stance buttons are my own, so every key for them is pointed at them. The pet buttons are the game's, which its
-- own keys already press: only Bartender4's need pointing
local function StanceKeys()
    if InCombatLockdown() then pending = true; return end
    local stance = bars.stance
    if stance then
        for i, b in ipairs(stance.buttons) do
            local keys = KeysFor("SHAPESHIFTBUTTON" .. i, "CLICK BT4StanceButton" .. i .. ":LeftButton")
            ClickKeys(b, keys)
            b.lazyKey = keys[1]
            SetKeyText(b)
        end
    end
    local pet = bars.pet
    if pet then
        for i, b in ipairs(pet.buttons) do
            local theirs = KeysFor("CLICK BT4PetButton" .. i .. ":LeftButton")
            ClickKeys(b, theirs)
            b.lazyKey = KeysFor("BONUSACTIONBUTTON" .. i)[1] or theirs[1]
            SetKeyText(b)
        end
    end
end

--------------------------------------------------------------------------------
-- Putting the game's own bars away (back after a /reload with LazyBars off)
--------------------------------------------------------------------------------
local function HideGameBars()
    local function away(bar, keepEvents)
        if not bar then return end
        if not keepEvents then Sec(bar, "UnregisterAllEvents") end
        if bar.HideBase then Sec(bar, "HideBase") else Sec(bar, "Hide") end
        Sec(bar, "SetParent", hidden)
        for _, b in pairs(bar.actionButtons or {}) do
            Sec(b, "UnregisterAllEvents")
            StateHidden(b)
            Sec(b, "Hide")
        end
        -- the bars put away stop listing their buttons, so the game stops updating them (the main bar keeps its own)
        if bar ~= _G.MainActionBar and type(bar.actionButtons) == "table" and wipe then
            if securecallfunction then securecallfunction(wipe, bar.actionButtons) else wipe(bar.actionButtons) end
        end
    end
    away(_G.MainActionBar, true)
    for _, name in ipairs({ "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarLeft", "MultiBarRight", "MultiBar5", "MultiBar6", "MultiBar7" }) do
        away(_G[name])
    end
    -- an older style main bar: only its buttons go, since the menu and bags may live on the bar itself
    if not _G.MainActionBar then
        for i = 1, PER_BAR do
            local b = _G["ActionButton" .. i]
            if b then
                Sec(b, "UnregisterAllEvents")
                StateHidden(b)
                Sec(b, "SetParent", hidden)
                Sec(b, "Hide")
            end
        end
    end
end

--------------------------------------------------------------------------------
-- Placing
--------------------------------------------------------------------------------
local function Place(f, c)
    f:ClearAllPoints()
    local a = c.anchor
    local to = a and bars[a.to]
    if to and to ~= f and to.shownBar and a.point then
        f:SetPoint(a.point, to, a.relPoint or a.point, a.x or 0, a.y or 0)
    else
        f:SetPoint(c.point or "CENTER", UIParent, c.relPoint or c.point or "CENTER", c.x or 0, c.y or 0)
    end
end

local function Arrange(f, c, n, cols, size)
    local spacing, pad = c.spacing or 2, c.pad or 2
    local w, h, real, rows = addon.BarsShape(math.max(n, 1), cols, spacing, pad, size)
    f:SetScale(c.scale or 1)
    f:SetSize(w, h)
    for i, b in ipairs(f.buttons) do
        if i <= n then
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", f, "TOPLEFT", Spot(i, real, spacing, pad, size))
        end
    end
    f.cols, f.rows, f.count = real, rows, n
    if addon.BarSkinApply then addon.BarSkinApply(f) end
end

local function ApplyAction(n)
    local c = Config(n)
    local f = bars[n]
    local want = c.on or moving
    -- a hidden bar still answers its keys, so one with keys is made even while off
    local keyed = false
    if not (want or f) then
        for i = 1, PER_BAR do if Keys(addon.BarsSlot(n, i))[1] then keyed = true; break end end
    end
    if not (want or f or keyed) then return end
    f = ActionBar(n)
    if not want then f.shownBar = false; f:Hide(); return end
    local count = c.n or PER_BAR
    for i, b in ipairs(f.buttons) do
        if i <= count then b:Show() else b:Hide() end
        if b.Name then b.Name:SetShown(DB().barsMacroNames ~= false) end
    end
    f.shownBar = c.on and true or false
    Arrange(f, c, count, c.cols or count, SIZE)
    f:Show()
end

local function ApplySmall(key)
    local c = Config(key)
    -- the game's pet bar stays where the game puts it: taking its buttons and the bar itself made every action button
    -- run as tainted code (cooldown, flyout and pet bar errors)
    if key == "pet" then return end
    local f
    if key == "pet" then f = PetBar() else
        f = StanceBar()
        if NumForms() == 0 then f.shownBar = false; UnregisterStateDriver(f, "visibility"); f:Hide(); return end
    end
    local count = key == "pet" and #f.buttons or math.min(#f.buttons, NumForms())
    if key == "stance" then
        for i, b in ipairs(f.buttons) do if i <= count then b:Show() else b:Hide() end end
    end
    f.shownBar = c.on and true or false
    Arrange(f, c, count, c.cols or count, SMALL)
    UnregisterStateDriver(f, "visibility")
    if moving then
        f:Show()
    elseif not c.on then
        f:Hide()
    elseif key == "pet" then
        RegisterStateDriver(f, "visibility", "[@pet,exists,nopossessbar]show;hide")
    else
        f:Show()
    end
end

-- experience, bags and menu: BarExtras.lua fills them, here they are shown, hidden and placed like the rest
local function ApplyExtra(key)
    local c = Config(key)
    if not (c and addon.ExtraBuild) then return end
    local f = bars[key] or NewBar(key)
    f:SetScale(c.scale or 1)
    if not addon.ExtraBuild(key, f, c) then return end
    bars[key] = f
    f.shownBar = c.on and true or false
    if moving or c.on then f:Show() else f:Hide() end
end

local function Apply()
    if not running then return end
    if InCombatLockdown() then pending = true; return end
    pending = false
    for n = 1, NUM_BARS do ApplyAction(n) end
    ApplySmall("pet")
    ApplySmall("stance")
    for _, key in ipairs(addon.ExtraKeys or {}) do ApplyExtra(key) end
    -- anchored bars need the bar they hang from to exist first
    for n = 1, NUM_BARS do if bars[n] and (Config(n).on or moving) then Place(bars[n], Config(n)) end end
    if bars.pet then Place(bars.pet, Config("pet")) end
    if bars.stance then Place(bars.stance, Config("stance")) end
    for _, key in ipairs(addon.ExtraKeys or {}) do if bars[key] then Place(bars[key], Config(key)) end end
    UpdateStances()
    BindAll()
    StanceKeys()
    FadeAll()
    SwipeAll()
    DrawAll()
    if addon.BarsMoverRefresh then addon.BarsMoverRefresh(bars, moving) end
end
addon.BarsRefresh = Apply

--------------------------------------------------------------------------------
-- Moving: a coloured cover on each bar while unlocked
--------------------------------------------------------------------------------
local function BarName(key)
    if key == "pet" then return L("Pet bar") end
    if key == "stance" then return L("Stance bar") end
    if key == "xp" then return L("XP bar") end
    if key == "bags" then return L("Bag bar") end
    if key == "menu" then return L("Menu bar") end
    return string.format(L("Bar %d"), key)
end

local function IsExtra(key) return key == "xp" or key == "bags" or key == "menu" end

local function Wheel(key, delta)
    local c = Config(key)
    if key == "xp" and IsShiftKeyDown() then
        addon.BarsSet(key, "width", (c.width or 800) + delta * 20)
    elseif key == "xp" and IsControlKeyDown() then
        addon.BarsSet(key, "height", (c.height or 12) + delta)
    elseif IsExtra(key) then
        addon.BarsSet(key, "scale", (c.scale or 1) + delta * 0.05)
    elseif IsShiftKeyDown() then
        addon.BarsSet(key, "cols", (c.cols or c.n or 10) + delta)
    elseif IsControlKeyDown() then
        addon.BarsSet(key, "spacing", (c.spacing or 2) + delta)
    elseif IsAltKeyDown() then
        addon.BarsSet(key, "n", (c.n or PER_BAR) + delta)
    else
        addon.BarsSet(key, "scale", (c.scale or 1) + delta * 0.05)
    end
end

--------------------------------------------------------------------------------
-- Snapping: a bar dropped near another sits flush against it, or lines up with it
--------------------------------------------------------------------------------
local SNAP = 14

-- boxes are { l, r, b, t } on the screen; gives how far to nudge "me"
function addon.BarsSnapOffset(me, others, range)
    local dx, dy
    local function nearer(best, d) if math.abs(d) <= range and (not best or math.abs(d) < math.abs(best)) then return d end return best end
    for _, o in ipairs(others) do
        -- only bars that are really beside, above or below pull sideways or up and down
        if me.b <= o.t + range and me.t >= o.b - range then
            for _, d in ipairs({ o.r - me.l, o.l - me.r, o.l - me.l, o.r - me.r }) do dx = nearer(dx, d) end
        end
        if me.l <= o.r + range and me.r >= o.l - range then
            for _, d in ipairs({ o.t - me.b, o.b - me.t, o.t - me.t, o.b - me.b }) do dy = nearer(dy, d) end
            dx = nearer(dx, (o.l + o.r) / 2 - (me.l + me.r) / 2)
        end
    end
    return dx or 0, dy or 0
end

local function BoxOf(f)
    if not (f.GetLeft and f:GetLeft()) then return nil end
    local s = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local l, b = f:GetLeft() * s, f:GetBottom() * s
    return { l = l, b = b, r = l + f:GetWidth() * s, t = b + f:GetHeight() * s }, s
end

-- true when it moved the bar (and has remembered where)
local function Snap(f)
    if DB().barsSnap == false then return false end
    local me, s = BoxOf(f)
    if not me then return false end
    local others = {}
    for key, o in pairs(bars) do
        local c = Config(key)
        -- not itself, not hidden ones, and not one that hangs from this bar and moved with it
        if o ~= f and o.shownBar and not (c and c.anchor and c.anchor.to == f.key) then others[#others + 1] = BoxOf(o) end
    end
    local dx, dy = addon.BarsSnapOffset(me, others, SNAP)
    if dx == 0 and dy == 0 then return false end
    addon.BarsMoved(f.key, "BOTTOMLEFT", "BOTTOMLEFT", (me.l + dx) / s, (me.b + dy) / s)
    return true
end

local function Cover(f)
    if f.cover then return f.cover end
    local o = CreateFrame("Button", nil, f)
    o:SetAllPoints()
    o:SetFrameLevel(f:GetFrameLevel() + 20)
    o:RegisterForClicks("RightButtonUp")
    o:RegisterForDrag("LeftButton")
    o:EnableMouseWheel(true)
    o.bg = o:CreateTexture(nil, "BACKGROUND")
    o.bg:SetAllPoints()
    o.text = o:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    o.text:SetPoint("CENTER")
    o:SetScript("OnDragStart", function() if not InCombatLockdown() then f:StartMoving() end end)
    o:SetScript("OnDragStop", function()
        if InCombatLockdown() then return end
        f:StopMovingOrSizing()
        f:SetUserPlaced(false)          -- this addon remembers the place itself
        if Snap(f) then return end
        local point, _, relPoint, x, y = f:GetPoint()
        addon.BarsMoved(f.key, point, relPoint, x, y)
    end)
    o:SetScript("OnClick", function() addon.BarsSet(f.key, "on", not Config(f.key).on) end)
    o:SetScript("OnMouseWheel", function(_, delta) Wheel(f.key, delta) end)
    o:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(BarName(f.key), 1, 0.82, 0)
        GameTooltip:AddLine(L("Drag to move. Right-click: on or off."), 1, 1, 1)
        if f.key == "xp" then GameTooltip:AddLine(L("Wheel: size. Shift: width. Ctrl: height."), 1, 1, 1)
        elseif IsExtra(f.key) then GameTooltip:AddLine(L("Wheel: size."), 1, 1, 1)
        else GameTooltip:AddLine(L("Wheel: size. Shift: buttons per row. Ctrl: spacing. Alt: how many."), 1, 1, 1) end
        GameTooltip:Show()
    end)
    o:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    f.cover = o
    return o
end

-- on screen all the while the bars are unlocked: how to move them, and the way out
local panel
local function DonePanel()
    if panel then return panel end
    panel = CreateFrame("Frame", "ForeverLazyBarsDone", UIParent, "BackdropTemplate")
    panel:SetSize(430, 92)
    panel:SetPoint("TOP", UIParent, "TOP", 0, -140)
    panel:SetFrameStrata("FULLSCREEN_DIALOG")
    panel:SetClampedToScreen(true)
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
    panel:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    panel:SetBackdropColor(0.05, 0.06, 0.09, 0.96)
    if addon.Look then addon.Look.Backdrop(panel, 0.96) end
    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", 0, -10)
    title:SetText(L("Moving your bars"))
    local help = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    help:SetPoint("TOP", 0, -30)
    help:SetText(L("Drag to move. Mouse wheel: size. Right-click: bar on or off."))
    local done = LookSkin(CreateFrame("Button", "ForeverLazyBarsDoneButton", panel, "UIPanelButtonTemplate"))
    done:SetSize(150, 26)
    done:SetPoint("BOTTOM", 0, 10)
    done:SetText(L("Done - lock bars"))
    done:SetScript("OnClick", function() addon.BarsMove(false) end)
    -- Escape closes it, and closing it locks the bars
    panel:SetScript("OnHide", function() if moving then addon.BarsMove(false) end end)
    if UISpecialFrames then do local n = "ForeverLazyBarsDone"; local sc = securecallfunction or function(fn, ...) return fn(...) end; if _G[n] then sc(rawset, _G, n, _G[n]) end; sc(table.insert, UISpecialFrames, n) end end
    return panel
end

local function MoverRefresh()
    if moving then DonePanel():Show() elseif panel then panel:Hide() end
    local function one(f)
        if not f then return end
        if not moving then
            if f.cover then f.cover:Hide() end
            return
        end
        local o = Cover(f)
        if f.shownBar then
            o.bg:SetColorTexture(0.1, 0.5, 0.9, 0.45)
            o.text:SetText(BarName(f.key))
        else
            o.bg:SetColorTexture(0.2, 0.2, 0.2, 0.35)
            o.text:SetText(BarName(f.key) .. " " .. L("(off)"))
        end
        o:Show()
    end
    for n = 1, NUM_BARS do one(bars[n]) end
    one(bars.pet)
    one(bars.stance)
    one(bars.xp); one(bars.bags); one(bars.menu)
end
addon.BarsMoverRefresh = MoverRefresh

--------------------------------------------------------------------------------
-- Locking and changing
--------------------------------------------------------------------------------
function addon.BarsMove(on)
    if not running then
        Print(L("LazyBars is not running: tick it in the options (or /lazy bars on) and /reload."))
        return
    end
    if InCombatLockdown() then Print(L("Not in combat.")); return end
    if on == nil then on = not moving end
    moving = on and true or false
    Apply()
    if moving then
        Print(L("Bars unlocked. Press Done (or Escape) when you are finished."))
    else
        Print(L("Bars locked."))
    end
end

function addon.BarsMoving() return moving end
function addon.BarsConfig(key) return Config(key) end

-- changes from the mover and the commands
function addon.BarsSet(key, what, value)
    local c = Config(key)
    if not c then return end
    if what == "on" then
        c.on = value and true or false
    elseif what == "n" and type(key) == "number" then
        c.n = math.max(1, math.min(PER_BAR, value))
        c.cols = math.max(1, math.min(c.cols or c.n, c.n))
    elseif what == "cols" then
        c.cols = math.max(1, math.min(type(key) == "number" and (c.n or PER_BAR) or 10, value))
    elseif what == "width" then
        c.width = math.max(300, math.min(1600, value))
    elseif what == "height" then
        c.height = math.max(6, math.min(30, value))
    elseif what == "spacing" then
        c.spacing = math.max(-2, math.min(30, value))
    elseif what == "scale" then
        local old = c.scale or 1
        c.scale = math.floor(math.max(0.4, math.min(2.5, value)) * 100 + 0.5) / 100
        -- offsets are measured in the bar's own size: keep it where it is
        if not c.anchor then c.x, c.y = (c.x or 0) * old / c.scale, (c.y or 0) * old / c.scale end
    end
    Layout().mine = true
    Apply()
end

function addon.BarsMoved(key, point, relPoint, x, y)
    local c = Config(key)
    if not c then return end
    Layout().mine = true
    c.point, c.relPoint, c.x, c.y, c.anchor = point, relPoint, x, y, nil
    Apply()
end

--------------------------------------------------------------------------------
-- Starting
--------------------------------------------------------------------------------
local function Start()
    local db = DB()
    -- the settings are loaded by another PLAYER_LOGIN handler, which may not have run yet
    if not db then if C_Timer and C_Timer.After then C_Timer.After(0, Start) end; return end
    if running or db.bars ~= true then return end
    local other = OtherBarsAddon()
    if other then
        Print(string.format(L("LazyBars is staying out of the way while %s is on."), other))
        return
    end
    if InCombatLockdown() then pending = true; return end
    local noted = UsePickUp()
    -- Dominos is installed but was never on here with LazyBars watching: say so, instead of quietly using the usual places
    if not noted and not (db.barsPickup and db.barsPickup[CharKey()]) and C_AddOns and C_AddOns.GetAddOnInfo then
        local _, _, _, _, reason = C_AddOns.GetAddOnInfo("Dominos")
        if reason ~= "MISSING" then
            Print(L("These are the usual places, not your Dominos ones: they have not been read on this character. Turn Dominos on, log in once, then turn it off."))
        end
    end
    running = true
    -- the game's bars are put under this frame. A secure one: a protected bar under a plain frame cannot be laid out by the
    -- game while you fight (its edit-mode layout is blocked, and every action button after it runs as tainted code)
    hidden = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
    if hidden.SetAllPoints and UIParent then hidden:SetAllPoints(UIParent) end       -- as big as the screen, like Dominos' own
    hidden:Hide()
    addon.BarsHidden = hidden
    wrapper = CreateFrame("Frame", nil, nil, "SecureHandlerBaseTemplate")
    HideGameBars()
    Apply()
end

local events = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "UPDATE_BINDINGS",
    "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_SHOWGRID", "ACTIONBAR_HIDEGRID", "UPDATE_SHAPESHIFT_FORMS", "UPDATE_SHAPESHIFT_FORM",
    "UPDATE_SHAPESHIFT_USABLE", "UPDATE_SHAPESHIFT_COOLDOWN", "SPELLS_CHANGED", "PLAYER_LEAVING_WORLD",
    "ACTIONBAR_UPDATE_COOLDOWN", "SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_CHARGES", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR",
    "ACTIONBAR_UPDATE_STATE", "SPELL_UPDATE_ICON", "UPDATE_MACROS", "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED",
    "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" }) do
    pcall(events.RegisterEvent, events, e)
end
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        Start()
        -- once the other addon has set itself up
        if C_Timer and C_Timer.After then C_Timer.After(5, addon.BarsPickUp) else addon.BarsPickUp() end
        return
    end
    -- leaving or reloading: note any bars moved since logging in
    if event == "PLAYER_LEAVING_WORLD" then
        addon.BarsPickUp()
        return
    end
    if not running then
        if event == "PLAYER_REGEN_ENABLED" and pending then pending = false; Start() end
        return
    end
    if event == "PLAYER_REGEN_DISABLED" then
        -- lock up before the fight (this event arrives while changes are still allowed)
        if moving then moving = false; Apply() end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if pending then Apply() end
    elseif event == "UPDATE_BINDINGS" then
        -- the keys can arrive after the bars are made: a switched off bar that now has one is made too
        if InCombatLockdown() then pending = true else for n = 1, NUM_BARS do if not bars[n] then ApplyAction(n) end end end
        BindAll()
        StanceKeys()
    elseif event == "ACTIONBAR_SHOWGRID" then
        gridUp = true
        FadeAll()
    elseif event == "ACTIONBAR_HIDEGRID" then
        gridUp = false
        FadeAll()
    elseif event == "UPDATE_SHAPESHIFT_FORMS" then
        if InCombatLockdown() then pending = true else Apply() end
    elseif event:find("^UPDATE_SHAPESHIFT") then
        UpdateStances()
    elseif event == "ACTIONBAR_UPDATE_COOLDOWN" or event == "SPELL_UPDATE_COOLDOWN" or event == "SPELL_UPDATE_CHARGES" then
        SwipeAll()
        EachButton(Draw)        -- charges and counts move with these
    else
        FadeAll()
        SwipeAll()
        DrawAll()
        if event == "PLAYER_ENTERING_WORLD" then UpdateStances() end
    end
end)

-- range and the like come and go with no word from the game, so the buttons are looked over a few times a second
local since = 0
events:SetScript("OnUpdate", function(_, elapsed)
    since = since + (elapsed or 0)
    if since < 0.2 or not running then return end
    since = 0
    EachButton(function(b) if b:IsShown() then Shade(b) end end)
end)

--------------------------------------------------------------------------------
-- Commands
--------------------------------------------------------------------------------
local function Command(rest)
    local db = DB()
    local a, b, c = (rest or ""):lower():match("^%s*(%S*)%s*(%S*)%s*(%S*)")
    if a == "on" or a == "off" then
        db.bars = a == "on" or nil
        Print(L("type /reload to switch LazyBars ") .. a)
    elseif a == "move" then
        addon.BarsMove()
    elseif a == "unlock" or a == "lock" then
        addon.BarsMove(a == "unlock")
    elseif a == "copy" then
        addon.BarsCopy()
    elseif a == "reset" then
        Layout()
        db.barsLayouts[CharKey()] = DefaultLayout()
        db.barsLayouts[CharKey()].mine = true
        Apply()
        Print(L("Bars put back to the starting layout."))
    elseif a == "skin" then
        if addon.BarSkinPick and addon.BarSkinPick(b) then Apply() end
    elseif tonumber(a) or a == "pet" or a == "stance" then
        local key = tonumber(a) or a
        if not Config(key) then Print(L("There are bars 1 to 14, pet and stance.")); return end
        local what = ({ buttons = "n", columns = "cols", cols = "cols", spacing = "spacing", size = "scale" })[b]
        local n = tonumber(c)
        if b == "on" or b == "off" then
            addon.BarsSet(key, "on", b == "on")
            Print(string.format(L("bar %s: %s"), a, b))
        elseif what and n then
            if what == "scale" then n = n / 100 end
            addon.BarsSet(key, what, n)
        else
            Print(L("/lazy bars <bar> on|off|buttons N|columns N|spacing N|size 100"))
        end
    else
        Print(L("LazyBars is ") .. (db.bars == true and "on" or "OFF") .. L(". /lazy bars on|off|move|copy|reset|skin <name>|<bar> ..."))
    end
end
addon.BarsCommandLine = Command

local prev = addon.HandleExtraCommand
function addon:HandleExtraCommand(cmd, rest)
    if (cmd or ""):lower() == "bars" then
        Command(rest)
        return true
    end
    if prev then return prev(self, cmd, rest) end
end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["Bars.lua"] = true end end
