-- Making it easier to learn: a first-run tour, settings export and import, and a "what's new" window.
--   /lazy tour       the tour (it also starts by itself after the welcome window)
--   /lazy export     my settings as one line of text to share
--   /lazy import     paste a line of settings
--   /lazy new        what changed in this version
local ADDON, ns = ...
local L = ns.L
local addon = ns.addon
local function LookSkin(b) return addon.Look and addon.Look.Skin(b) or b end
local function LookPanel(f) if addon.Look then addon.Look.Panel(f) end end
local api = ns.api
local Print = addon.Print

local function DB() return addon.GetDB() end

local function Version()
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    return get and get(ADDON, "Version") or "?"
end

--------------------------------------------------------------------------------
-- The tour
--------------------------------------------------------------------------------
local ART = "Interface\\AddOns\\" .. tostring(ADDON) .. "\\media\\"
local ICONS = "Interface\\Icons\\"
local TEAL = { 0.50, 0.88, 0.83 }
local WIDTH, PAD = 480, 20

-- icon: a picture for the round badge; title: the shout; text: the plain facts; chips: the clicks and keys
local STEPS = {
    { icon = ART .. "kinison", title = "WELCOME, baby!!",
      text = "This is a quick tour of Forever Lazy. It shows where the buttons are, so you never need to type a command." },
    { icon = ICONS .. "INV_Misc_Gear_01", title = "THE minimap button!!",
      text = "This little button does the heavy lifting.",
      chips = { "Left-click: do the next best thing", "Right-click: the menu", "Shift-click: the options" },
      target = function() return _G.ForeverLazy_MinimapButton end },
    { icon = ICONS .. "INV_Misc_Book_09", title = "EVERYTHING's in here!!",
      text = "This is what the right-click opens: go somewhere, plan your route, boats, journey, crafting, group and settings. Pick anything to try it.",
      onShow = function() if addon.OpenMenu then addon:OpenMenu() end end,
      onHide = function() if _G.ForeverLazy_Menu then _G.ForeverLazy_Menu:Hide() end end },
    { icon = ICONS .. "INV_Misc_Spyglass_03", title = "FOLLOW the compass!!",
      text = "It sits at the top and shows your next stop: a finished quest you can hand in close by first, then the closest stop in your zone. Right-click a quest in the tracker or quest log to skip it or put it off.",
      chips = { "Set route 1 to 60: /lazy route" },
      target = function() local a = _G.ForeverLazy_Compass; return a and a:IsShown() and a or nil end },
    { icon = ICONS .. "INV_Misc_Map_01", title = "Go ANYWHERE!!",
      text = "In the top right of the world map there is a \"Go to...\" box and a Lazy button. Type a city, a dungeon or a flight point, press Enter, and the plan covers the whole trip.",
      chips = { "M: world map", "Enter: plan the trip" },
      target = function() local w = _G.WorldMapFrame; return w and w:IsShown() and w or nil end },
    { icon = ICONS .. "INV_Scroll_03", title = "Your quest log got SMART!!",
      text = "Under it: Plan my route, Do this next and Skip this. A skipped quest still gets its hand-in when it is close.",
      chips = { "L: quest log" },
      target = function() local q = _G.QuestLogFrame; return q and q:IsShown() and q or nil end },
    { icon = ICONS .. "Ability_Hunter_SniperShot", title = "Go HUNTING!!",
      text = "When your quests need certain mobs, a small panel lists them. Click one to target it and put a skull on it. Close it with the X; the options bring it back.",
      target = function() local p = _G.ForeverLazy_HuntPanel; return p and p:IsShown() and p or nil end },
    { icon = ICONS .. "INV_Misc_Bag_10", title = "There's MORE in the box!!",
      text = "The craft planner, our own bag window, the damage meter tab, range colours and quest item sparkles are off until you want them. Tick the ones you like in the options.",
      chips = { "/lazy commands", "/lazy report: bug report" } },
    { icon = ICONS .. "INV_Chest_Chain", title = "Is that an UPGRADE?!",
      text = "Hover any item you could wear and a green line says how much better it is for your class and spec. Upgrades in your bags get a green ^, and the optional gear bar equips one with a click.",
      chips = { "/lazy gear: what you are scored as", "/lazy gear bar on" },
      target = function() local b = _G.ForeverLazyGearBar; return b and b:IsShown() and b or nil end },
    { icon = ICONS .. "Trade_Engineering", title = "Make it YOURS!!",
      text = "Eight pages, with buttons at the top. Start here has Just point me, Leveler, Duo and Everything. The search box finds a setting on any page.",
      chips = { "/lazy: open the options" },
      onShow = function() if addon.OpenOptions then addon:OpenOptions() end end },
    { icon = ART .. "kinison", title = "NOW GO!! OHHH OHHHH!",
      text = "Lazy Mode is the one to remember. That's the whole tour.",
      chips = { "/lazy now: Lazy Mode", "/lazy tour: see this again", "/lazy check: is it all working?" } },
}

local tour, hl
local idx = 0
local ShowStep, Leave, Finish

local function FadeIn(f, seconds)
    if not f.CreateAnimationGroup then return end
    if not f.fadeIn then
        f.fadeIn = f:CreateAnimationGroup()
        local a = f.fadeIn:CreateAnimation("Alpha")
        a:SetFromAlpha(0); a:SetToAlpha(1); a:SetDuration(seconds)
    end
    f.fadeIn:Stop(); f.fadeIn:Play()
end

local function Text(parent, size, c, font)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    local path, _, flags = (font or GameFontNormal):GetFont()
    fs:SetFont(path, size, flags)
    fs:SetTextColor(c[1], c[2], c[3])
    fs:SetJustifyH("LEFT")
    return fs
end

local function Disc(parent, size, layer, sub, c, a, file)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(ART .. (file or "round"))
    t:SetSize(size, size)
    t:SetVertexColor(c[1], c[2], c[3], a)
    return t
end

-- a soft teal ring that breathes around the thing being talked about
local function Highlight(frame)
    if not hl then
        hl = CreateFrame("Frame", nil, UIParent)
        hl:SetFrameStrata("TOOLTIP")
        for _, ring in ipairs({ { 4, 1 }, { 8, 0.45 }, { 12, 0.18 } }) do
            local r = CreateFrame("Frame", nil, hl, BackdropTemplateMixin and "BackdropTemplate" or nil)
            r:SetPoint("TOPLEFT", -ring[1], ring[1]); r:SetPoint("BOTTOMRIGHT", ring[1], -ring[1])
            if r.SetBackdrop then
                r:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12 })
                r:SetBackdropBorderColor(TEAL[1], TEAL[2], TEAL[3], ring[2])
                if addon.Look then addon.Look.Round(r, 14) end
            end
        end
        if hl.CreateAnimationGroup then
            hl.pulse = hl:CreateAnimationGroup()
            hl.pulse:SetLooping("BOUNCE")
            local a = hl.pulse:CreateAnimation("Alpha")
            a:SetFromAlpha(1); a:SetToAlpha(0.35); a:SetDuration(0.8)
        end
    end
    if not frame then
        if hl.pulse then hl.pulse:Stop() end
        hl:Hide(); return
    end
    hl:ClearAllPoints()
    hl:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    hl:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    hl:Show()
    if hl.pulse then hl.pulse:Play() end
end

local function Chip(i)
    local c = tour.chips[i]
    if c then return c end
    c = CreateFrame("Frame", nil, tour, BackdropTemplateMixin and "BackdropTemplate" or nil)
    c:SetHeight(22)
    if c.SetBackdrop then
        c:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10 })
        c:SetBackdropColor(0.07, 0.15, 0.18, 1)
        c:SetBackdropBorderColor(TEAL[1], TEAL[2], TEAL[3], 0.55)
        if addon.Look then addon.Look.Round(c, 11) end
    end
    c.label = Text(c, 11, { 0.86, 0.97, 0.95 })
    c.label:SetPoint("CENTER")
    tour.chips[i] = c
    return c
end

-- chips in a row, on to the next row when one would not fit; answers how much room they took
local function Chips(list, top)
    local x, y, n = PAD, top, 0
    for i, words in ipairs(list or {}) do
        local c = Chip(i)
        c.label:SetText(L(words))
        local w = math.min(c.label:GetStringWidth() + 22, WIDTH - PAD * 2)
        c:SetWidth(w)
        if x + w > WIDTH - PAD then x, y = PAD, y + 28 end
        c:ClearAllPoints(); c:SetPoint("TOPLEFT", tour, "TOPLEFT", x, -y)
        c:Show()
        x, n = x + w + 6, i
    end
    for i = n + 1, #tour.chips do tour.chips[i]:Hide() end
    return n > 0 and (y - top + 22) or 0
end

local function Dots()
    for i, d in ipairs(tour.dots) do
        local here = i == idx
        d.tex:SetSize(here and 11 or 7, here and 11 or 7)
        if i <= idx then d.tex:SetVertexColor(TEAL[1], TEAL[2], TEAL[3], here and 1 or 0.7)
        else d.tex:SetVertexColor(0.55, 0.6, 0.7, 0.35) end
    end
end

local function Go(n)
    Leave(STEPS[idx])
    idx = n
    ShowStep()
end

function ShowStep()
    local step = STEPS[idx]
    if not step then return end
    tour.counter:SetText(string.format(L("STEP %d OF %d"), idx, #STEPS))
    tour.title:SetText(L(step.title))
    tour.icon:SetTexture(step.icon)
    tour.text:SetText(L(step.text))
    local y = 104 + tour.text:GetStringHeight()
    local took = Chips(step.chips, y + 12)
    if took > 0 then y = y + 12 + took end
    tour.rule:ClearAllPoints()
    tour.rule:SetPoint("TOPLEFT", PAD, -(y + 16)); tour.rule:SetPoint("TOPRIGHT", -PAD, -(y + 16))
    Dots()
    tour.back:SetShown(idx > 1)
    tour.next:SetLabel(idx == #STEPS and L("Done") or L("Next"))
    tour.skip:SetShown(idx < #STEPS)
    tour:SetHeight(y + 16 + 16 + 28 + 16)
    local target = step.target and step.target()
    Highlight(target)
    tour:ClearAllPoints()
    if target and target.GetCenter then
        local _, cy = target:GetCenter()
        if cy and cy > UIParent:GetHeight() / 2 then
            tour:SetPoint("TOP", target, "BOTTOM", 0, -22)
        else
            tour:SetPoint("BOTTOM", target, "TOP", 0, 22)
        end
    else
        tour:SetPoint("CENTER", UIParent, "CENTER", 0, 180)
    end
    tour:Show()
    FadeIn(tour, 0.22)
    if step.onShow then pcall(step.onShow) end
end

function Leave(step)
    if step and step.onHide then pcall(step.onHide) end
end

function Finish()
    Leave(STEPS[idx])
    if tour then tour:Hide() end
    Highlight(nil)
    local root = addon.GetRoot()
    if root then root.tourDone = true end
    idx = 0
end

local function BuildTour()
    local f = CreateFrame("Frame", "ForeverLazy_Tour", UIParent)
    f:SetSize(WIDTH, 220)
    f:SetFrameStrata("TOOLTIP")
    f:SetClampedToScreen(true)
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    LookPanel(f)
    if f.SetBackdropBorderColor then f:SetBackdropBorderColor(TEAL[1], TEAL[2], TEAL[3], 0.75) end

    -- the badge: a teal ring, a dark disc and the step's picture cut round
    local ring = Disc(f, 68, "ARTWORK", 1, TEAL, 1)
    ring:SetPoint("TOPLEFT", PAD - 2, -(PAD - 2))
    local dark = Disc(f, 64, "ARTWORK", 2, { 0.03, 0.05, 0.08 }, 1)
    dark:SetPoint("CENTER", ring)
    f.icon = f:CreateTexture(nil, "ARTWORK", nil, 3)
    f.icon:SetSize(58, 58); f.icon:SetPoint("CENTER", ring)
    if f.CreateMaskTexture then
        local mask = f:CreateMaskTexture()
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(f.icon)
        f.icon:AddMaskTexture(mask)
    end

    f.counter = Text(f, 11, TEAL)
    f.counter:SetPoint("TOPLEFT", PAD + 82, -(PAD + 8))
    f.title = Text(f, 22, { 1, 0.84, 0.42 }, QuestTitleFont)
    f.title:SetPoint("TOPLEFT", f.counter, "BOTTOMLEFT", 0, -6)
    f.title:SetWidth(WIDTH - PAD * 2 - 82)
    f.text = Text(f, 13, { 0.90, 0.92, 0.96 })
    f.text:SetPoint("TOPLEFT", PAD, -100); f.text:SetWidth(WIDTH - PAD * 2)
    f.text:SetJustifyV("TOP")
    f.text:SetSpacing(3)
    f.chips = {}

    f.rule = f:CreateTexture(nil, "ARTWORK")
    f.rule:SetColorTexture(TEAL[1], TEAL[2], TEAL[3], 0.25)
    f.rule:SetHeight(1)

    -- one dot for each step; click one to jump there
    f.dots = {}
    for i = 1, #STEPS do
        local d = CreateFrame("Button", nil, f)
        d:SetSize(14, 14)
        d:SetPoint("BOTTOMLEFT", PAD + (i - 1) * 16, 23)
        d.tex = d:CreateTexture(nil, "ARTWORK")
        d.tex:SetTexture(ART .. "round")
        d.tex:SetPoint("CENTER")
        d:SetScript("OnClick", function() if i ~= idx then Go(i) end end)
        f.dots[i] = d
    end

    f.next = addon.Look.Button(f, L("Next"), "primary", 92, function()
        if idx >= #STEPS then Finish() else Go(idx + 1) end
    end)
    f.next:SetPoint("BOTTOMRIGHT", -PAD, 16)
    f.back = addon.Look.Button(f, L("Back"), "quiet", 52, function() Go(math.max(1, idx - 1)) end)
    f.back:SetPoint("RIGHT", f.next, "LEFT", -8, 0)
    f.skip = addon.Look.Button(f, L("Skip"), "quiet", 46, Finish)
    f.skip:SetPoint("TOPRIGHT", -10, -10)
    f:Hide()
    return f
end

function addon.StartTour()
    if not addon.Look then return end
    Leave(STEPS[idx])
    tour = tour or BuildTour()
    idx = 1
    ShowStep()
end

--------------------------------------------------------------------------------
-- Settings export and import
--------------------------------------------------------------------------------
local function Deflate() return LibStub and LibStub("LibDeflate", true) end

local function IsColor(v)
    if type(v) ~= "table" or #v ~= 3 then return false end
    for i = 1, 3 do if type(v[i]) ~= "number" or v[i] < 0 or v[i] > 1 then return false end end
    return true
end

local function Clean(db)
    local out = {}
    for k, v in pairs(db) do
        local t = type(v)
        if t == "boolean" or t == "number" or t == "string" then out[k] = v
        elseif k == "modules" and t == "table" then
            local m = {}
            for key, val in pairs(v) do if type(val) == "boolean" and type(key) == "string" then m[key] = val end end
            out[k] = m
        elseif IsColor(v) then out[k] = { v[1], v[2], v[3] } end
    end
    out.minimapAngle = nil
    return out
end

local function Export()
    local LD = Deflate()
    local ok, data = pcall(addon.Serialize, addon, Clean(DB()))
    if not ok or not data then return nil end
    if LD then
        local packed = LD:EncodeForPrint(LD:CompressDeflate(data))
        return "FL1:" .. packed
    end
    return "FL0:" .. data
end

local function Import(text)
    text = (text or ""):gsub("%s+", "")
    if #text < 8 or #text > 12000 then return false, "that does not look like a settings line" end
    local LD = Deflate()
    local data
    if text:sub(1, 4) == "FL1:" and LD then
        local raw = LD:DecodeForPrint(text:sub(5))
        data = raw and LD:DecompressDeflate(raw)
    elseif text:sub(1, 4) == "FL0:" then
        data = text:sub(5)
    end
    if not data then return false, "I could not read that line" end
    local ok, t = addon:Deserialize(data)
    if not ok or type(t) ~= "table" then return false, "that line is damaged" end
    local db = DB()
    local n = 0
    local current = Clean(db)
    for k, v in pairs(t) do
        if type(k) == "string" and (current[k] ~= nil or k == "modules") then
            local want = type(current[k])
            if k == "modules" and type(v) == "table" then
                db.modules = db.modules or {}
                for key, val in pairs(v) do if type(val) == "boolean" then db.modules[key] = val; n = n + 1 end end
            elseif type(v) == want and want ~= "table" then
                db[k] = v; n = n + 1
            elseif want == "table" and IsColor(v) then
                db[k] = { v[1], v[2], v[3] }; n = n + 1
            end
        end
    end
    return true, n
end

local box
local function BuildBox()
    local f = CreateFrame("Frame", "ForeverLazy_SettingsBox", UIParent)
    f:SetSize(420, 230)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
    LookPanel(f)
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.title:SetPoint("TOPLEFT", 14, -24)
    f.hint = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.hint:SetPoint("TOPLEFT", 14, -36); f.hint:SetWidth(390); f.hint:SetJustifyH("LEFT")
    local ebBg = f:CreateTexture(nil, "BORDER")
    ebBg:SetPoint("TOPLEFT", 12, -62); ebBg:SetSize(396, 120); ebBg:SetColorTexture(0, 0, 0, 0.6)
    local eb = CreateFrame("EditBox", nil, f)
    eb:SetMultiLine(true); eb:SetFontObject(ChatFontNormal or GameFontHighlight)
    eb:SetSize(384, 116); eb:SetPoint("TOPLEFT", 18, -66); eb:SetAutoFocus(false); eb:SetMaxLetters(12000)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    f.edit = eb
    f.action = LookSkin(CreateFrame("Button", nil, f, "UIPanelButtonTemplate"))
    f.action:SetSize(110, 24); f.action:SetPoint("BOTTOMLEFT", 14, 12)
    local close = LookSkin(CreateFrame("Button", nil, f, "UIPanelButtonTemplate"))
    close:SetSize(90, 24); close:SetPoint("BOTTOMRIGHT", -14, 12); close:SetText(L("Close"))
    close:SetScript("OnClick", function() f:Hide() end)
    f:Hide()
    return f
end

function addon.ExportSettings()
    box = box or BuildBox()
    local s = Export()
    box.title:SetText(L("Export my settings"))
    box.hint:SetText(L("Copy this line (Ctrl+A, Ctrl+C) and send it. The other player pastes it under Import."))
    box.edit:SetText(s or "I could not make the line")
    box.action:SetText(L("Select all"))
    box.action:SetScript("OnClick", function() box.edit:SetFocus(); box.edit:HighlightText() end)
    box:Show()
end

function addon.ImportSettings()
    box = box or BuildBox()
    box.title:SetText(L("Import settings"))
    box.hint:SetText(L("Paste a settings line here (Ctrl+V) and press Apply. Your waypoints and quests are not touched."))
    box.edit:SetText("")
    box.action:SetText(L("Apply"))
    box.action:SetScript("OnClick", function()
        local ok, n = Import(box.edit:GetText())
        if ok then
            Print(string.format(L("imported %d settings"), n))
            if addon.ApplyAll then pcall(addon.ApplyAll, addon) end
            if addon.ModulesChanged then pcall(addon.ModulesChanged) end
            box:Hide()
        else
            Print(n)
        end
    end)
    box:Show()
    box.edit:SetFocus()
end

--------------------------------------------------------------------------------
-- What is new
--------------------------------------------------------------------------------
local NEW = {
    { "1.1.1", {
        "/invite and /ginvite are NOT BLOCKED any more!! OHHH OHHHH!",
        "No more SECRET STRING errors in dungeons!! Heyo typing and reactions WORK! AAAHHH!!!",
    } },

    { "1.1.0", {
        "SEARCH your bags and it JUMPS to the TOP!! OHHH OHHHH!",
    } },

    { "1.0.0", {
        "ONE POINT OH!!! FOREVER LAZY IS ONE POINT OH!! AAAHHH!!!",
        "SEVEN new health bars for the pill frames! DRAGON SCALE! MOLTEN ROCK! /pillbox texture! OHHH OHHHH!",
        "SHARE your frame setup in ONE LINE of text! /pillbox share! AAAHHH!!!",
    } },

    { "0.82.0", {
        "SMART SEARCH in your bags!! Type epic, food, boe, ring or quest! You don't need the NAME! OHHH OHHHH!",
        "A BRAND NEW TOUR!! It GLOWS! It's got PICTURES! /lazy tour! AAAHHH!!!",
    } },

    { "0.81.3", {
        "FRESH quest data! QuestieDB 1.1.20! Your compass KNOWS where to GO! OHHH OHHHH!",
    } },

    { "0.81.2", {
        "FORTY PEOPLE and you could only see the TOP ONES in a fight?! SPIN THE WHEEL! THE BARS SCROLL! AAAHHH!!!",
    } },

    { "0.81.1", {
        "You HOLD SHIFT and it LOOTS EVERYTHING ANYWAY?! NOT ANYMORE! IT LISTENS NOW! AAAHHH!!!",
        "The XP ring HID your XP behind the REST! It is IN FRONT now! OHHH OHHHH!",
    } },

    { "0.81.0", {
        "ALIKE ITEMS! ONE BUTTON on your bank and everything that MATCHES goes IN! AAAHHH!!!",
        "LEFTOVERS at the BANK! Dead quest junk you STASHED in there a YEAR AGO! GET IT OUT! OHHH OHHHH!",
    } },
    { "0.80.0", {
        "EVERY PROFESSION has its OWN CAST BAR! GEARS! HAMMERS! A KNIFE! AAAHHH!!!",
        "No target? Your helpful spell goes on YOU! NOT on that guy from TEN MINUTES AGO! OHHH OHHHH!",
        "You can actually SEE your rested XP! RESTART the WHOLE game for this one!",
    } },
    { "0.79.1", {
        "The cast bar pictures were CHOPPED IN HALF! Not anymore! WHOLE ONES! AAAHHH!!!",
        "And the game's bag does NOT FLASH at you when you press B! OHHH OHHHH!",
    } },
    { "0.79.0", {
        "YOU LEVELED UP!!! CONFETTI! LIGHT RAYS! And it shows the MONEY you BLEW! AAAHHH!!!",
        "You're DROWNING and the breath bar has BUBBLES! BUBBLES!! OHHH OHHHH!",
        "Flights have a SKY! Mana BUBBLES! Rage is ON FIRE! Energy SPARKS!",
        "RESTART THE GAME! The WHOLE GAME! Not a reload! OHHH OHHHH!",
    } },
    { "0.78.0", {
        "LOOK AT THAT CAST BAR!!! EVERY SPELL has its OWN LOOK! EVERY ONE! All NINE CLASSES! AAAHHH!!!",
        "Drag it OFF your frame! It gets BIGGER! With a PICTURE! OHHH OHHHH!",
        "You want the BORING one back?! There's a SWITCH! FINE!",
        "RESTART THE GAME! The WHOLE GAME! Not a reload! OHHH OHHHH!",
    } },
    { "0.77.0", {
        "You have FIVE CHARACTERS and you can't remember what's in their BAGS?! Click CHARACTER! LOOK! OHHH!",
        "A PATTERN DROPPED! It TELLS you who can learn it! You do NOT have to GUESS! AAAHHH!!!",
        "UPGRADE! For you, or for your OTHER GUY! Stop VENDORING IT!",
        "RESTART THE GAME! The WHOLE GAME! Not a reload! OHHH OHHHH!",
    } },
    { "0.76.0", {
        "JUNK from quests you FINISHED WEEKS AGO!!! Still in your BAGS! AAAHHH!!! Find it! DELETE IT!",
        "TANKS!!! Main tank frames! A threat line! You will KNOW who pulled it! OHHH OHHHH!",
        "INTERRUPT THAT CAST!!! It TELLS you! Why are you just STANDING there?!",
    } },
    { "0.75.0", {
        "GREEN ARROW on your face!!! Your finished quests are ENOUGH TO LEVEL!",
        "TURN THEM IN!!! What are you WAITING for?! OHHH OHHHH!",
    } },
    { "0.74.0", {
        "I TOOK YOUR MENU!!! AAAHHH!!! I GAVE IT BACK!",
        "RIGHT-CLICK: the MENU! CTRL + RIGHT-CLICK: the curse is GONE! OHHH OHHHH!",
    } },
    { "0.73.0", {
        "YOUR FRIEND IS CURSED AND YOU ARE JUST STANDING THERE!!! AAAHHH!",
        "DISPEL BUTTONS! Right next to them! RIGHT-CLICK! It's GONE! Even in a FIGHT! OHHH OHHHH!",
        "And the chat quit poking the game's chat! No more screaming errors in dungeons! THAT'S MY JOB!",
    } },
    { "0.72.0", {
        "THE OPTIONS GOT A NEW FACE!!! AAAHHH!",
        "SWITCHES! Big teal ones! You flip it, it GOES! No more squinting at a tiny box! OHHH OHHHH!",
        "Restart the game ALL THE WAY. Not a reload! THE WHOLE THING!",
    } },
    { "0.71.5", {
        "THE QUESTS MOVED!!! AAAHHH!",
        "FRESH quest data! QuestieDB 1.1.17! Your arrow knows where to GO! OHHH OHHHH!",
    } },
    { "0.71.4", {
        "THAT WASN'T EVEN THE RIGHT GUY!!! AAAHHH!",
        "Heyo: Battle.net chats STAY with the RIGHT FRIEND now! Even after a RESTART! And a GREEN DOT when they're ON! OHHH OHHHH!",
        "The OLD chats are in there as OLD CHAT 1, 2, 3! KEEP 'EM OR KILL 'EM!",
    } },
    { "0.71.3", {
        "THE NAME WAS SITTING ON THE NUMBER!!! AAAHHH!",
        "Pill frames: a LONG NAME gets OUT OF THE WAY of the health! You can READ IT NOW! OHHH OHHHH!",
        "AND SOMETHING IS COMING!!! AZEROTH AGLOW! Your LIGHT STRIP plays along with the GAME! AAAAHHH!",
    } },
    { "0.71.2", {
        "WHAT IS THAT LINK!!! AAAHHH!",
        "POINT AT IT! In Heyo the item TELLS YOU what it is! And the plain ones are GREEN so you can SEE them! OHHH OHHHH!",
    } },
    { "0.71.1", {
        "FLY IT ONCE!!! AAAHHH!",
        "Flight times are SHARED by EVERY CHARACTER now! You do NOT time that gryphon TWICE! OHHH OHHHH!",
    } },
    { "0.71.0", {
        "MERRY CHRISTMAS!!! AAAAHHH!",
        "ALL RECIPES! One button on the Skill-Up window and EVERY RECIPE is THERE! Which ones you KNOW, and where to GET the REST! OHHHHH!",
        "Blessings and totems FOLD INTO THE LEFT EDGE! POINT at the tab! RIGHT-CLICK it to KEEP IT OUT! AAAAHH!",
    } },
    { "0.70.0", {
        "HOVER YOUR MONEY in the bags! EVERY character's GOLD and the TOTAL! OHHHHH!",
        "The meter's PER SECOND view shows PER SECOND again! AAAAHH!",
    } },
    { "0.69.0", {
        "SPLITTING STACKS is EASY NOW! SHIFT-CLICK it, pick HOW MANY, and it lands in an EMPTY SLOT! And it STAYS SPLIT till you close the bags! OHHHHH!",
    } },
    { "0.68.1", {
        "HOLD SHIFT to SCROLL your action bars! One stray wheel and your spells were GONE! NOT ANYMORE! OHHHHH!",
    } },
    { "0.68.0", {
        "POLESTAR marks its QUEST ITEMS right there in your BAGS! You will SEE them! OHHHHH!",
    } },
    { "0.67.1", {
        "The CRAFT buttons TALK now! A box that STAYS PUT tells you what you are MISSING. OHHHHH!",
    } },
    { "0.67.0", {
        "A FOCUS FRAME! Your focus, RIGHT THERE, with every buff and debuff on it. OHHHHH!",
        "Your BARS come in ANY SIZE! Big ones! Little ones! And the skill planner CRAFTS THE PARTS for you. OH OH!",
    } },
    { "0.66.2", {
        "Your BARS STAY PUT! Scroll to your spells ONCE and they are STILL THERE after a reload. OHHHHH!",
        "The ding card tells you what you SPENT. Yes, ALL of it. OH OH!",
    } },
    { "0.66.1", {
        "YOUR /way SPOTS GET A FLAG! A big TEAL FLAG on the compass, so you KNOW which one is yours. OHHHHH!",
    } },
    { "0.66.0", {
        "CRAFT BUTTON in the Skill-Up Planner! It STOPS when you hit the step's skill. Quit wasting your leather. OHHHH!",
        "A WORKBENCH TAB on the Professions window, a red line saying what you are MISSING, and compass skins you pick from a LIST. OH OH!",
        "BOXERUI IS OUT! Your WHOLE SCREEN in one glass look, talent planner and all. Get it on CurseForge. OHHHHH!",
    } },
    { "0.65.4", {
        "BAGS IN A FIGHT! Open them mid-pull and they SHOW UP, instead of leaving you with the game's backpack. OHHHH!",
    } },
    { "0.65.3", {
        "GUILD MAP: no more dot of YOURSELF following you around, and positions update every 4 seconds. OHHHH!",
        "RIGHT-CLICK a spell on the movable bars to cast it ON YOURSELF.",
    } },
    { "0.65.2", {
        "BLANK BAR? GONE! An action bar could log in on an empty page the mouse wheel had turned it to. Now every bar starts on its own page. OHHHH!",
        "Vendors and trainers the game hides from addons are skipped quietly.",
    } },
    { "0.65.1", {
        "HEYO: an Invite button at the top of a chat brings them into your group. OHHHH!",
    } },
    { "0.65.0", {
        "LEVEL-UP CARD: lists the dungeons you cleared that level, with an icon on every line. Stays about eight seconds; mouse on it to hold it.",
        "GUILD MAP: switches itself off and tells you if it keeps hitting an error.",
    } },
    { "0.64.0", {
        "GUILD MEMBERS ON THE MAP: class-coloured dots with a green ring on the world map and minimap. Tick it in the options; it works both ways, guild only.",
        "OPENMAP too: guild members sharing with OpenMap show on your map, and see you.",
        "LEVEL-UP CARD: now shows by itself when you level. Restart the game after updating.",
    } },
    { "0.63.1", {
        "FIXED: Errors about blocked action and stance bars in combat with the new action bars, and about casting from the spellbook.",
        "FIXED: The damage meter no longer shows a stray 00 before names.",
        "Quest, creature and item data updated from QuestieDB 1.1.16.",
    } },
    { "0.63.0", {
        "Fully restart the game after updating (new files).",
        "NEW ACTION BARS! Eight movable glass bars, switched on one by one. Tick them under LazyBars or /lazy bars new on.",
        "Elite, rare and boss targets get their own Pillbox frame. Options in three tabs, with a skin preview.",
        "Heyo: typing, receipts, effects and photos now reach Battle.net friends on other servers. No more 'No player named' spam.",
    } },
    { "0.62.0", {
        "Heyo: MESSAGE EFFECTS! Right-click Send to send as Slam, Loud, Gentle or Confetti.",
        "Heyo: CONTACT PHOTOS. Every chat shows the class icon, and More > My photo lets you pick yours.",
        "Heyo: LIVE LOCATION. More > Share live location keeps you moving on their map.",
    } },
    { "0.61.3", {
        "Fully restart the game after updating (the sound file changed).",
        "Heyo: a NEW SEND SOUND, a short airy swoosh that ends on a tiny tick.",
        "TrueNorth (the compass addon) can hand in your finished quests now. If your auto turn-in is on here, TrueNorth stays quiet so the two never fight over a quest.",
    } },
    { "0.61.2", {
        "Fully restart the game after updating (new sound file).",
        "Heyo: the SEND SOUND WORKS! It was a game sound that is silent on some clients, so Heyo plays its own soft rising swoosh now.",
        "Heyo: your BATTLE.NET FRIENDS show up in the list reliably. It re-reads your friend list as it changes, instead of keeping the empty copy from login.",
    } },
    { "0.61.1", {
        "NEW: SHARE YOUR DUNGEON QUESTS WITH THE GROUP! The pop-up when you walk into a dungeon with a group has a Share with group button that hands them every quest you have for it. /lazy dungeons share does it too.",
        "NEW: ONE WHAT'S NEW WINDOW for ALL of my addons, Forever Lazy included. It lists every addon you have with its logo. /lazy new opens it.",
        "Heyo: every setting is in a menu now (the new Tools menu), text size is picked from a list, and on is green, off is red.",
    } },
    { "0.61.0", {
        "NEW: HEYO LOOKS LIKE IMESSAGE! OHHHH! Round avatars, pinned chats as big circles, tails on the bubbles, big stickers, a typing bubble with three dots, and a round Heyo button.",
        "NEW: EDIT A MESSAGE you sent, forward it, copy it, or be reminded about it. Rename groups, add people, and @name someone.",
        "NEW: :skull: and friends for raid icons and faces, hover cards for spells and achievements, alerts when a friend comes online, a colour for each chat, and search through every message.",
        "Fully restart the game after updating (new pictures).",
    } },
    { "0.60.3", {
        "NEW: HEYO SHOWS TYPING SIGNS TO BATTLE.NET FRIENDS AGAIN! OHHHH! If your friend has Heyo too, you get his typing sign, read receipts and reactions, even in his Battle.net chat.",
        "NEW: switch it off with the Options button in Heyo, or /heyo bnet off.",
    } },
    { "0.60.2", {
        "NEW: HEYO TAKES BATTLE.NET WHISPERS! OHHHH! They get their own chat, your replies go through Battle.net, and each friend is ONE chat named after the character he plays.",
        "NEW: hover a friend in Heyo to see his Battle.net name, his character, level, class and zone.",
    } },
    { "0.60.1", {
        "NEW: HEYO TEXT SIZE! OHHHH! Make the messages as big or small as you like with the Options button in Heyo, or /heyo size 10 to 20.",
        "FIXED: typing /w opens Heyo now, with a space after /w or after the name.",
    } },
    { "0.60.0", {
        "NEW: HEYO IS IN FOREVER LAZY NOW! OHHHH! Your whispers become a chat app: a chat for each person, bubbles, drafts, group chats, stickers, and blue and green bubbles like iMessage! /heyo opens it. It is on to start with, and you can switch it off in the options under Chat. Full game restart first!",
        "If you already use the separate Heyo addon, that one runs and this copy steps aside.",
    } },
    { "0.59.0", {
        "NEW: the SKILL-UP PLANNER! /lazy skillup, pick a profession and a goal, and get the cheapest way up with a shopping list! Full game restart first!",
        "NEW: a yellow ! in front of quest links in chat! It is in the options under Chat, and you can switch it off.",
        "FIXED: with OneForAll collecting your minimap buttons, the button box no longer sits there empty.",
    } },
    { "0.58.0", {
        "NEW: your INTERRUPT on the target's cast bar! Tick it in the Pillbox frames' options! Full game restart first!",
        "FIXED: the mana call-out speaks now! It goes by your big heal, or the spell you pick!",
    } },
    { "0.57.1", {
        "NEW: /pillbox mana why says why the mana call-out stayed quiet, and /pillbox mana test sends a test line to your party.",
    } },
    { "0.57.0", {
        "NEW: FRESH quest data from QuestieDB 1.1.15! OHHHH!",
        "NEW: a MANA CALL-OUT for healers! Tick it in the Pillbox frames' options (Extras), or type /pillbox mana! Full game restart first!",
        "After an update, what changed shows up right in your chat, ONCE!",
    } },
    { "0.56.0", {
        "NEW: a SWING TIMER for MELEE! OHHHH! Tick it in the Pillbox frames' options (Extras), or type /pillbox swing! Full game restart first!",
        "CHANGED: gets along with the renamed TRUENORTH compass!",
    } },
    { "0.55.0", {
        "NEW: the THANK-YOU got a glow-up! /thank, your own emote or a whisper, and it tells you who buffed you!",
        "CHANGED: waits 60 seconds before thanking the same person, skips buffs under 60 seconds. Both are sliders!",
        "CHANGED: the compass add-on is now called TRUENORTH!",
    } },
    { "0.54.1", {
        "FIXED: THE DAMAGE METER BUTTONS ARE BACK! A narrow chat tab shoved them off the top. Now it is ONE PLAYER, ONE LINE!",
    } },
    { "0.54.0", {
        "NEW: NEW STYLE BAGS! OHHHH! Categories down the left, click one to see only that! In the bags' ... settings, click Style until it says new!",
        "NEW: LIBRARY BOOKS! All 40, green checks, a count, and the ones you are carrying PULSE GOLD!",
        "NEW: the damage meter SCROLLS with the mouse wheel, and has its buttons right at the top!",
        "CHANGED: items are filed by what they ARE: food, potions, cloth, herbs and MORE!",
        "CHANGED: FRESH levelling route from Polestar 0.5.0.1!",
    } },
    { "0.53.3", {
        "CHANGED: our action bars (LazyBars) are now marked experimental. They have known bugs and you may see errors.",
        "CHANGED: if you had them on, they are switched off once. You can turn them back on in the options.",
        "CHANGED: turning them on now asks if you are sure first.",
    } },
    { "0.53.2", {
        "CHANGED: SHORTER TOOLTIPS! Drops, chests and sellers are one line each until you HOLD SHIFT!",
    } },
    { "0.53.1", {
        "NEW: something broke?! /lazy debug prints your version, any errors, and why your riding set did or did not go on!",
    } },
    { "0.53.0", {
        "NEW: TIPPLE TOOLTIPS! OHHHH! Point at something and it TELLS you! Glass look, where it drops, who sells it, which quests want it, keep or sell!",
        "NEW: point at a player for their spec! HOLD SHIFT for every talent!",
        "NEW: /lazy note to stick your own note on a player, creature or item.",
        "NEW: hate it?! Untick Tipple tooltips under Bags and items, or /lazy tooltips off. Your old tooltips come RIGHT BACK!",
    } },
    { "0.52.19", {
        "CHANGED: FRESH quest data from QuestieDB 1.1.14! OHHHH, new creature spots and new objects!",
    } },
    { "0.52.18", {
        "FIXED: a mount trinket that was already on when you mounted no longer stays on after you get off.",
        "FIXED: gear you take off no longer shows as a new item in the bags.",
        "NEW: trinkets have their own section in the bags.",
    } },
    { "0.52.17", {
        "CHANGED: with Pillbox UF on, the flight bar in the mana bar is twelve green cells that light up one by one as the ride goes, and easier to read.",
    } },
    { "0.52.16", {
        "NEW: with Pillbox UF on, a flight path fills your mana bar as the ride goes, with the time left. Point at it for the details.",
        "CHANGED: a Pillbox square with aggro gets a light red outline instead of a fill.",
    } },
    { "0.52.15", {
        "NEW: your own gear goes back on when a duel starts, so you do not duel in your riding set.",
        "CHANGED: your own gear goes back on at once when you get off your mount.",
    } },
    { "0.52.14", {
        "CHANGED: quest data from QuestieDB 1.1.12. Quests from later WoW Forever phases stay hidden until they are in the game.",
        "CHANGED: the Levelling Route follows the latest Polestar guides.",
    } },
    { "0.52.13", {
        "NEW: a riding set for every slot. Your mount-speed gear goes on when you mount. Options, Bags and items, Riding.",
        "NEW: accept and hand in quests by themselves. Off until you tick them: Options, Quests and map.",
        "NEW: LazyChat keeps your chat, alerts you to whispers and your name, fades when quiet, and gives each whisper its own tab.",
        "CHANGED: LazyBars buttons are built on the game's own action button, and Masque can skin them.",
        "FIXED: your equipped bags show along the bottom of the bag window, and your bags open beside the bank.",
        "KNOWN PROBLEM: cooldown and action bar errors can still show up with LazyBars turned on.",
    } },
    { "0.52.12", {
        "CHANGED: with two mount trinkets on, the second one goes in your second trinket slot and the first in your first slot.",
        "FIXED: the cooldown and action bar errors that came back in combat and went away on a reload. Our action bars, bags and windows no longer touch the game's own code.",
    } },
    { "0.52.11", {
        "NEW: two mount trinkets. Off until you tick it: Options, Bags and items, Riding.",
        "FIXED: party, raid and instance chat reach the Party tab of LazyChat in a dungeon.",
    } },
    { "0.52.10", {
        "FIXED: action bar errors. LazyBars leaves the game's pet bar alone, so the cooldown, flyout and pet bar errors stop.",
        "FIXED: range colours hook nothing while tullaRange does the job or the option is off.",
    } },
    { "0.52.9", {
        "NEW: the options show which version you are running and whether a newer one has been seen. Options, Start here, Help.",
    } },
    { "0.52.8", {
        "NEW: the LEVELLING ROUTE, a set route from level 1 to 60 that the compass follows step by step, with a small panel. Off until you tick it: Options, Levelling Route.",
        "NEW: a new look. Pop-ups are cards and our windows are navy and gold.",
        "NEW: a card in town when a quest needs an item only the auction house sells. Off until you tick it: Options, Bags and items, Item help.",
        "FIXED: right-clicking any usable item in our bag window always uses it.",
        "FIXED: the flight timer no longer has time left when you land.",
    } },
    { "0.52.7", {
        "NEW: your chosen mount trinket (Carrot on a Stick to start with) is put on when you mount, and your own comes back after. Options, Bags and items, Riding.",
    } },
    { "0.52.6", {
        "FIXED: an error on every bag change with the new item glow and the New section both off.",
    } },
    { "0.52.5", {
        "FIXED: turn-in markers clear from the map, arrow and compass once you hand the quest in.",
    } },
    { "0.52.4", {
        "COMPASS: finished quests with a turn-in nearby now show on it.",
        "FIXED: the plan rebuilds in a new zone, and the arrow and compass skip steps you have already done.",
    } },
    { "0.52.3", {
        "PERFORMANCE PASS, less stuttering: the quest map now rebuilds its pins only when your quests really change, not on a timer or on every kill.",
        "/lazy lag shows what costs time, if you still get stutters. Restart the game after updating.",
    } },
    { "0.52.2", {
        "LAZYBARS: fixed a flood of action bar errors in combat.",
        "CHAT: text size now goes up to 40 (Options > Chat window).",
    } },
    { "0.52.1", {
        "CHAT WINDOW SCALE: make all of LazyChat bigger or smaller (Options > Chat window).",
    } },
    { "0.52.0", {
        "LAZYCHAT, my own chat window with pill tabs (off until you turn it on, Options > Chat window). Fixed: LazyBars cooldowns and key bindings, doubled minimap coordinates and compass quest markers. Restart the game after updating.",
    } },
    { "0.51.0", {
        "LAZYBARS action bars with XP, bag and menu bars, MINIMAP looks and a button box, and the LAZYPANEL info bar: all off until you turn them on in the options. Pillbox UF gets new skins, full-frame ready checks and lively portraits. Restart the game after updating.",
    } },
    { "0.50.0", {
        "BAGS: new sections for what is NEW, things to OPEN and SOUL SHARDS, your own categories (press + New category and drag items on), and headings that fold with a click. Grey items always go under Junk.",
    } },
    { "0.49.0", {
        "RAID MARKS now show on the Pillbox UF frames. The paladin seal watcher keeps your last seal, greyed out once it is gone. And the bags are also their own addon: LazyBags.",
    } },
    { "0.48.0", {
        "OVERHEAL: the Pillbox UF frames mark in red when a heal on the way is more than is missing. And the seal watcher pulses when your seal has five seconds or less.",
    } },
    { "0.47.0", {
        "SEAL WATCHER for paladins (off until you turn it on: /lazy sealwatch): the seal you have on and its time left. And incoming heals now show on the Pillbox UF frames.",
    } },
    { "0.46.0", {
        "COMPASS: a skin for your class (Options > Compass > My class), and the place you are heading for now glows and grows as you close in. Restart the game after updating.",
    } },
    { "0.45.0", {
        "LEVEL-UP CARD (on unless you untick it, Options > Extras > Alerts): time, quests, distance, money and deaths for the level, with a button to share it. /lazy levelcard shows it. Restart the game after updating.",
    } },
    { "0.44.0", {
        "PILLBOX UF: see when a res is already on the way, and an energy tick spark for rogues and cats. Both off until you tick them in /pillbox. A /reload is enough.",
    } },
    { "0.43.0", {
        "PILLBOX UF: missing class buffs, the target's cast bar, combo points and a pet frame. All off until you tick them under Extras in /pillbox. A /reload is enough.",
    } },
    { "0.42.0", {
        "PILLBOX UF: heals on the way now show on its frames as a pale green stretch past the health. A /reload is enough.",
    } },
    { "0.41.0", {
        "NEW: compass skins. Parchment, Gold trim, Minimal, Neon, Faction banner, Ruler, Snowstorm and Gryphons. Right-click the compass to change.",
        "NEW: Pillbox UF unit and raid frames are built in, off until you tick them on the Pillbox UF page in the options and /reload.",
        "Fully restart the game after updating.",
    } },
    { "0.40.0", {
        "THE BIG ARROW is DEPRECATED: the compass replaces it. It is off unless you turned it on, and still works for now.",
        "NEW: auto /thank for buffs from strangers (/lazy thank) and Item help: quest item warnings, locked chest and key notes, and combine tips. All off until you turn them on.",
        "ALSO: bigger money in the bag window, a strength slider for the map's quest shading, speed-ups and fresh quest data from QuestieDB 1.1.10. Fully restart the game after updating.",
    } },
    { "0.39.3", {
        "BAGS: new items pulse blue in the Forever Lazy bag window, and /lazy toss lists the cheapest things to throw away. A /reload is enough.",
        "Please tell us what you see.",
    } },
    { "0.39.2", {
        "COMPASS: it now flashes and dings when you reach a guard's spot or your own waypoint. A /reload is enough.",
        "Please tell us what you see.",
    } },
    { "0.39.1", {
        "GUARDS: where a guard sends you now comes first on the compass and arrow until you get there. A /reload is enough.",
        "Please tell us what you see.",
    } },
    { "0.39.0", {
        "GUARDS: ask where something is and the compass shows a picture of what you asked for.",
        "PARTY NEWS: a quest picture now stands in place of [Forever Lazy] for people who run the addon.",
        "NEW LOOKS: the soft pill compass and a rounded blessing panel are now the usual ones. The old looks are in the options.",
        "FRESH QUEST DATA from QuestieDB 1.1.9, and your arrow on the map stays above the quest circles. A /reload is enough.",
        "Please tell us what you see.",
    } },
    { "0.38.2", {
        "BLESSINGS: follow PallyPower (off until you turn it on: /lazy blessings pp). The button casts what your group's leader assigns you there; when they clear it, your own choices are back. A /reload is enough.",
        "Please tell us what you see.",
    } },
    { "0.38.1", {
        "NODE PINS: the herb and ore pins on the world map and the minimap are smaller. A /reload is enough.",
        "Please tell us what you see.",
    } },
    { "0.38.0", {
        "COMPASS: a new soft pill look (right-click the bar, or the compass settings): a rounded bar with a pointer in the middle, bigger N E S W, markers that fade and shrink towards the edges, and a different picture for each kind of marker. Off until you pick it. A /reload is enough.",
        "FRESH QUEST DATA from QuestieDB 1.1.8: new and corrected quests, creatures, objects, items and quest XP.",
        "Please tell us what you see.",
    } },
    { "0.37.0", {
        "MAP: a Hide marks button on the world map hides my markers there and on the minimap; press it again to bring them back.",
        "FISHING: the fishing bar now shows only while your pole is on. Put it on with your cast key or the pole key (game key bindings, AddOns).",
        "NEW, each off until you tick it: quest-type colours in a quest giver's window (Quest map), and party messages for finished objectives, accepted and abandoned quests and quest-starting loot (Quest sounds).",
        "A /reload is enough after 0.36.0. Please tell us what you see.",
    } },
    { "0.36.0", {
        "RESTART THE GAME after updating (not just /reload): there are new files.",
        "A BETTER QUEST MAP: tighter, rounder areas that follow where the mobs are, and ! and ? coloured by kind (blue repeatable, red PvP, purple event). Options, Quest map.",
        "NEW ON THE MAP, each off until you tick it: Blizzard's own quest markers, walking routes, grey low-level quests, and service markers (mailboxes, trainers, flight masters and more).",
        "SEARCH (/lazy find) now finds creatures, objects and items too. The tracker shows quest timers, sorts five ways, and can list your tracked achievements and recipes.",
        "Please tell us what you see.",
    } },
    { "0.35.1", {
        "TRACKER FIXED: a spot outdoors named after a dungeon no longer counts as being inside it, and hidden dungeon quests no longer read as an empty log. A /reload is enough.",
        "MAP: each quest's area has its own colour, and hovering anywhere inside one shows what to kill or collect and your progress.",
        "Right-clicking or left-clicking the quest item and gear upgrade buttons should work again. Please tell us what you see.",
    } },
    { "0.35.0", {
        "A LESS CLUTTERED MAP: where your quest mobs are is now a blue area with a bright edge, on the map and minimap, in place of the circles. No pins on mobs, and your ! and ? stay on top. A /reload is enough.",
        "Hover the edge of an area for the quest, and click it to point the compass there. If it looks wrong, please send us a screenshot.",
    } },
    { "0.34.0", {
        "RESTART THE GAME after updating (not just /reload): there are new files.",
        "FISHING ROUTE: /lazy fish route, the button on the Fishing page or the minimap menu. Where to fish at your skill, what to train next, and buttons that point the arrow. On those trips the arrow is a FISH (/lazy arrow turns the big arrow on).",
        "Two new ticks on the Fishing page, off until you tick them: the fishing level your zone needs, and about what you have earned this session, both on the fishing bar.",
        "The zone numbers come from fishing guides that use Classic data, and prices are rough. Please tell us if anything looks wrong.",
    } },
    { "0.33.1", {
        "FRESH QUEST DATA from QuestieDB 1.1.7: updated quests, creatures, objects and drops, and goals for the mount quests.",
        "QuestieDB thinned out many creature spawn points, so some kill areas may look different. Please tell us if the compass or map sends you to a wrong spot.",
    } },
    { "0.33.0", {
        "RESTART THE GAME after updating (not just /reload): there is a new file.",
        "BATTLEGROUNDS (experimental) has its own page in the options, all off until you turn it on: queue timers, base capture and flag timers, a score guess, shift-click callouts and Alterac Valley hand-ins. It includes Darkspear Islands.",
        "/lazy pvp test shows sample timers. In a battleground, /lazy pvp check prints what we need for a bug report.",
    } },
    { "0.32.1", {
        "Cosmetic fix to the nameplate options: only the plates you are using show ticks now. The other kind's settings are kept and come back when you switch.",
    } },
    { "0.32.0", {
        "RESTART THE GAME after updating (not just /reload): there is a new file.",
        "PLATES V2, under Combat: who each mob is attacking, your threat as a percentage, a PULL! warning, and tank colours. All off until you turn them on.",
        "Our first health bar colours are now called PLATES V1. A switch picks v1 or v2, and each keeps its settings. Quest icons show with both.",
        "This is new, especially in dungeons where the game hides some combat values. /lazy threat check, with a mob targeted in a fight, says what is hidden. Please tell us what you see.",
    } },
    { "0.31.0", {
        "COOKING YOUR CATCH: /lazy fish cook says which of your recipes use the fish in your bags, how many you can make now, what is missing, and which can still raise your cooking. There is a tick on the Fishing page to show it on the fishing bar (off until you do).",
        "Open your cooking window once first, and again after your cooking changes. Coming from 0.29.1 or older? RESTART THE GAME, not just /reload.",
    } },
    { "0.30.0", {
        "RESTART THE GAME after updating (not just /reload): there is a new file and new key bindings.",
        "FISHING has its own page in the options. Everything on it is off until you turn it on: a cast key and double right-click casting, a louder bobber splash, a pole button that gives your weapons back, a lure button with warnings, auto loot while fishing, a catch log (/lazy fish log), your skill, and pool spots on the world map.",
        "Nothing fishes for you: you press for every cast and click the bobber. This is new, so please tell us what works and what does not.",
        "FIXED: /lazy fish no longer counts zeppelin or shipwreck debris as a fishing spot.",
    } },
    { "0.29.1", {
        "STUTTERING: the quest map does a lot less repeat work, mostly noticeable with hunting quests. If your game still skips, tell us where, and whether /lazy questmap off stops it.",
    } },
    { "0.29.0", {
        "RESTART THE GAME after updating (not just /reload): the key bindings changed.",
        "SHAMANS: give DROP THE SET its own key. Under My class, Totems, click the button and press the key. It is also in the game's key bindings, and works with the totem bar off. One totem a press. Please tell us if it works in a fight.",
    } },
    { "0.28.1", {
        "HUNT AND TARGETING: no more blocked-action error from the addon when you target or point at a mob during a fight.",
        "CAST BAR FLASH: /lazy flash on turns it on (it is off until you do). /lazy flash check, typed while your target casts, says why nothing flashes.",
        "INTERRUPTS are now looked up in your spellbook too.",
    } },
    { "0.28.0", {
        "SPECS ON TOOLTIPS: point at a player to see their spec (off until you turn it on: /lazy spec on).",
        "PALADIN HELPERS under My class: seal and aura buttons with pop-out menus, Righteous Fury and cleanse buttons. All start off.",
        "The chat highlight now needs your full name, and player levels next to names are saved under full names.",
    } },
    { "0.27.1", {
        "/lazy version (or /lazy ver) tells you which version you are running.",
    } },
    { "0.27.0", {
        "PALADINS, FIXED: the big blessing button now casts what it shows. One click could cast nothing when you were alone, or skip a player in a group.",
        "SHAMANS: point at a totem on the bar and all its totems pop out, so you click the one you want. It is set up to work in a fight too: please tell us if it does.",
        "SHAMANS: the panel has its own size, lock and layout (across or up and down), a totem recall button, and an option to hide the game's totem bar (off until you tick it).",
        "HAND-INS: a turn-in counts as reached from 20 yards, with the hand-in message, sound and minimap ping. The arrow and compass now find a hand-in close by from much farther off, as they were meant to.",
    } },
    { "0.26.0", {
        "RESTART THE GAME after updating if you want the new tombstone picture.",
        "THE BIG ARROW is now OFF until you turn it on: /lazy arrow. The compass shows the way: it points at the same stop the arrow would, and reaching a stop counts without the arrow.",
        "COMPASS ONLY? Under Compass you can show the next stop in words under the bar (off until you tick it).",
        "AS A GHOST the compass shows your body as a tombstone. Died in a dungeon? It leads to the entrance.",
        "LIBRARY BOOKS on the world map say which book they are when you hover, and right-click marks them collected or not. Other stops are no longer drawn as books.",
        "DUNGEONS: five more entrances (Alcaz Prison, Blackmaw Hold, The Drowned City, Krol'dok Stronghold, Shaper's Terrace), and names written as OpenMap writes them.",
    } },
    { "0.25.0", {
        "RESTART THE GAME after updating (not just /reload): this version has new files.",
        "THE OPTIONS are now pages with a search box that finds any setting. Point at a tick box or slider and it says what it does.",
        "THE COMPASS has its own page and its own rules: turning the arrows off no longer hides it. New: N E S W, distances, quest icons (each off until you tick it), hover a marker to see what it is, right-click for a menu.",
        "SHAMANS get helpers under My class: totem bar with timers and sets, range warning, weapon and shield buttons, ankh count, cure buttons, a Purge mark and a Ghost Wolf reminder. All off until you tick them.",
        "PALADINS: the blessing panel is now OFF until you turn it on: /lazy blessings on, or the options under My class.",
        "CLICK A QUEST in the tracker and the arrow goes to it (and it still opens in your quest log).",
        "A new option under Nameplates flashes a mob's cast bar while your interrupt is ready. Hammer of Justice counts as a paladin interrupt.",
    } },
    { "0.24.8", {
        "THE MAP is less crowded: where to kill or collect is now shown as coloured areas, one colour for each quest, without skulls and diamonds on top (they are an option under Quest map). Pins are smaller.",
        "THINGS ON THE GROUND you need to click for a quest show as small green dots. They could be missing when mobs also dropped the item.",
        "FAR AWAY QUESTS no longer wait until you walk up to them to show on the world map.",
        "PALADINS: when everyone is blessed, the big button no longer casts on the last player again.",
        "GROUP FINDER FILTER: picking a role now works for players looking too, so a leader can look for just damage, a healer or a tank.",
    } },
    { "0.24.7", {
        "THE HUNT WINDOW works again: clicking a mob in it targets the mob and puts a skull on it. The buttons did not react to the click on some setups.",
    } },
    { "0.24.6", {
        "PEOPLE WITH QUESTIE can see your quest progress again: we sent them a message type their Questie did not know, so it showed an error line in their chat and ignored it. Now it is one they read.",
        "THE ARROW goes to a finished quest you can hand in nearby (within about 450 yards) even when your plan has no stop for it, for example a plan that is only library books.",
    } },
    { "0.24.5", {
        "PALADIN BLESSINGS: each class row now shows who still needs the blessing, or the shortest time left on it (amber under 2 minutes). LEFT-CLICK a class row to bless the next person of that class who needs it. RIGHT-CLICK cycles that class's blessing (shift-right-click goes back), which used to be the left-click.",
        "The blessing button no longer keeps trying a player a cast failed on (out of range, out of sight): it steps past them for 30 seconds.",
    } },
    { "0.24.4", {
        "BANK BAG SLOTS now work from our own bank window: a small box under it shows your eight bank bag slots. Click an empty slot with a bag on your cursor to put the bag in, click a filled one to take it out, and the green + buys the next slot (the game asks you to confirm, and the price shows when you hover). /lazy bankslots window brings the game's own bank window forward if you want it.",
    } },
    { "0.24.3", {
        "The CHAT INPUT BOX ON TOP no longer covers the chat tabs: it sits above the row of tabs now, so General, Combat Log and the others stay clickable.",
        "CHAT TABS NEVER FADE (off until you turn it on: /lazy chat tabs solid, or the tickbox under Chat in the options): General, Combat Log and the other tabs stay fully visible instead of dimming when the mouse is away. /lazy chat tabs default puts the game's own fading back.",
    } },
    { "0.24.2", {
        "THE BANK WINDOW counts the right containers now: it said 32 free when the game said the bank was full. It redraws when a bank slot is bought, and the item counts never count your bags as bank.",
        "BANK BAG SLOTS: a button under the bank window brings the game's own bank window forward, where you buy slots and put bags in them. /lazy bankslots says what this client offers.",
        "The row of text tabs at the top of the bag window (All, Quest, Equipment...) is off by default, since the sections already name each kind of item. The window's settings (the ... button) have Category tabs on top to bring it back.",
    } },
    { "0.24.1", {
        "SPELL RANK UPGRADES are off until you turn them on (the Newest spell rank tickbox in the options). /lazy rankup, or the Fix my bars now button, still does it once whenever you ask.",
        "The QUEST ITEM BAR is gone: the strip of quest item buttons near the bottom of the screen and the pop-up bar for quest items. The quest tracker still shows an item button beside a quest that has one.",
    } },
    { "0.24.0", {
        "SELL GREY LOOT (off until you turn it on: the Sell grey loot tickbox in the options, or /lazy sellgray on): when a vendor opens, the grey items in your bags are sold and the total is said in chat. Items you protect with /lazy keep are never sold. /lazy sellgray now sells at an open vendor any time.",
        "FASTER AUTO LOOT (off until you turn it on: /lazy fastloot on): the loot window empties the moment it opens, when auto loot is on in the game's options.",
    } },
    { "0.23.2", {
        "The item tooltip no longer says your bank holds what is in your bags. The bank scan counted a container you carry as bank. Open your bank once on each character to refresh its saved bank, and /lazy inventory lists what is counted as bags and bank.",
    } },
    { "0.23.1", {
        "FRESH QUEST DATA from QuestieDB 1.1.6: one new quest, fixes to about 65 quests (chains, quest spots, the Tattered Journal starter), moved creature spawns, new objects, two corrected drop chances, faction fixes for four NPCs and five new quest XP values.",
    } },
    { "0.23.0", {
        "LIVE METER BARS (off until you turn them on: the Live bars tickbox under Damage meter, or /lazy meter live on). The game hides damage numbers from addons while you fight, so the Meter tab could only show its last picture. For the length of a fight a window of real bars now sits over the Meter tab and moves as you fight, then the tab shows the full list again.",
        "RANGE COLOURS are off until you turn them on (the Colour action buttons tickbox in the options, or /lazy range on).",
    } },
    { "0.22.4", {
        "The BLESSINGS button moves on to the next person after each click, so it no longer blesses the same player again and again, and it moves on when a cast did not land.",
        "KEYS no longer get an item button: a key that a quest gives you (like the Dalaran Sewer Key) opens a gate when you walk up to it. /lazy keys show brings the buttons back.",
    } },
    { "0.22.3", {
        "Item tooltips list each of your characters once. A character that had been saved under several realm spellings showed up as extra lines (for example Bad, Bad Altitude and Bad-CAMWOW) and was counted twice.",
    } },
    { "0.22.2", {
        "The GEAR BAR is off until you turn it on (tick Gear bar in the options, or /lazy gear bar on). The green ^ arrows in the bags and at vendors and the Upgrade line in tooltips are not affected.",
    } },
    { "0.22.1", {
        "GROUP FINDER FILTER: open the Browse tab, search, then click Filter groups (or /lazy groups). Drop-down lists pick groups or lone players, a role a started group still needs (a healer, say), how new the listing is and the sort order, and you can search words and fit your level. Click a row to whisper the leader.",
        "PALADIN BLESSINGS now work with other paladins who have Forever Lazy: if two of you give the same blessing to a class, the one first in the alphabet casts it. A Split button gives every class a blessing the others are not giving, /lazy blessings team shows everyone's choices, and the button covers a class when the other paladin is dead or far away. The Blessings button casts now.",
        "NAMEPLATES: an aggressive mob is red BEFORE it attacks you, not just in a fight; a mob fighting someone else is orange.",
        "GEAR ADVISOR: green ^ arrows now show in the standard bag windows too, and /lazy gear why explains each piece of gear in your bags.",
        "The quest tracker inside a dungeon lists only that dungeon's quests, and /lazy dungeons here now finds a dungeon this server does not label as one.",
        "The PEDOMETER counts now (it was reading only part of your position), and so do a few quest and map spots that had the same mistake.",
        "Item tooltips no longer list your own character twice, and after an update you get one line in chat instead of a window.",
    } },
    { "0.22.0", {
        "PEDOMETER! It adds up how far you walk on foot (not mounted, not on a flight): this session, today, this level and in total, plus the zones you walk the most. /lazy steps shows it, /lazy steps show puts a small readout on the screen. The unit follows your distance setting (yards, meters or steps).",
        "PALADIN BLESSINGS: for a paladin in a group, one button blesses the next player who needs it, and you pick the blessing for each class by clicking it (Might for fighters and Wisdom for casters to start with). /lazy blessings shows or hides the panel, /lazy blessings debug shows what it sees.",
        "NAMEPLATE COLOURS (off until you turn them on, in the options under Nameplates): a hostile mob attacking you is RED, one fighting someone else is yellow, and a quest mob that is not in a fight is purple. You pick the colours. /lazy platecolors on|off.",
        "/lazy lfg shows what the group finder gives to addons, to see what a group finder filter could do.",
    } },
    { "0.21.0", {
        "TRANSLATIONS are possible now: every text goes through one lookup, so a language file only has to list the texts. About 940 are ready to translate (docs/LOCALIZATION.md). Until a language is added, everything stays English. /lazy l10n shows the state, and the options have a Language button.",
        "Stop labels like Turn in: and Pick up: are shown in your language once translated, while the rules that use them keep working on the English words.",
    } },
    { "0.20.0", {
        "GEAR ADVISOR! Hover an item and a green line says if it is an upgrade for your class and spec (stat priorities from the WoW Forever lists). Upgrades in your bags get a green ^ in the bag window and a button on the gear bar: click it to equip. /lazy gear shows what you are scored as, /lazy gear stats shows what it reads from your gear.",
        "QUEST ITEM SPARKLES: the game's own sparkle on quest items you can loot stays on, even after a graphics preset (credit: Forever Loot Sparkles by Ashtar Senior).",
        "RANGE COLOURS: action buttons turn red out of range, blue without mana, grey when unusable (credit: tullaRange by Tuller). Both step aside if those addons are installed.",
        "The quest reward star uses the same gear scoring now.",
        "The SPELL RANK SWAP works now (it stopped on an event this game does not know). /lazy rankup keep <spell> keeps a low rank on purpose.",
        "Something wrong? /lazy report makes a bug report you can copy (nothing is sent), /lazy commands lists every command, /lazy apis checks the game functions the new features need.",
    } },
    { "0.19.1", {
        "FRESH QUEST DATA from Questie 12.13.0 (QuestieDB 1.1.5): new quests and objects, moved creature spawns, and updated quest flags (repeatable and daily quests).",
        "Seven quest titles that showed in Title Case (Look To The Stars) are spelled like the game now (Look to the Stars).",
    } },
    { "0.19.0", {
        "ARROW AND PLAN: a finished quest you can hand in CLOSE BY now goes first (not the ones back in town), the arrow clears the stop it points at when you arrive, and the arrow says why it points where it does. A quest you skipped still gets its hand-in when it is close.",
        "THE TRACKER: click a quest to open it in the quest log, shift-click to move the plan and arrow to it, ctrl-click to share it. Quest item buttons work again.",
        "THE OPTIONS open on a Start here page (Just point me, Leveler, Duo, Everything), with the extras you can tick on or off, and show only the basics until you press Show all options. A module that is off hides its options.",
        "The DAMAGE METER tab looks more like Details: class icon, rank, name, a bar, total, per second and percent.",
        "The quest item bar is off by default, and the whole options text got a plain-words pass.",
        "FRESH QUEST DATA from Questie 12.12.0 (QuestieDB 1.1.4): about 100 new quests, many fixes to levels, zones, drops and names. Rebuilt without needing the game.",
    } },
    { "0.17.7", {
        "Party announcements show [Forever Lazy] in YELLOW for everyone running the addon.",
    } },
    { "0.17.6", {
        "HUNT PANEL! A little panel with a button for every mob your quests need. Click one to target it and put a skull on it. Follow a friend's plan and it names the mobs for their stop too. Close it with the X.",
        "The ARROW goes to the CLOSEST stop in your zone, and hands in quests that are about to turn grey first.",
        "PLAN SHARING calms down: no more asking you to accept a new plan after every kill, and shared plans carry their quest ids.",
        "The BAG WINDOW is off by default (the game has its own one-bag view). Turning ours off turns the game's Combine Bags on. Free slots count is the game's own number.",
        "The minimap button sits on the outer edge of any minimap, trainer visits only at even levels, the craft planner is off by default, and the what's-new window fades after 5 seconds.",
    } },
    { "0.17.5", {
        "FREE SLOTS ON TOP! The bag window shows your empty slots first, so you can drop things in right away.",
        "/lazy pet test no longer leaves the pet reminder stuck on when you are not a hunter.",
        "CREDITS: thanks to Questie, whose quest data this addon builds on. See media/CREDITS.txt.",
    } },
    { "0.17.4", {
        "OPTIONS FIXED! Eleven checkboxes (quest sounds, the quest map switches, nameplate icons, the interrupt marker, the spell rank swap and more) could only turn OFF, never back ON. Now they work both ways. OHHHH!",
        "The bag settings for auto sort, quest border and item level had the same bug. Fixed too.",
        "SPELL RANK SWAP talks now: Fix my bars now, or /lazy rankup, tells you why nothing changed. /lazy rankup debug shows what the bars look like.",
    } },
    { "0.17.3", {
        "BAG BUG FIXED! An error popped up after every bag change since 0.17.1 (the auto sort). GONE!",
        "PLAN SPAM FIXED! A group plan is only sent, and only announced, when it actually changes.",
        "The ARROW stays in the zone you are in. It no longer picks a kill spot over the border.",
        "FEWER ! on nameplates: only mobs that really drop a quest starter, and not when you already carry the item or did the quest.",
        "A TOUGHER DAMAGE METER: one hidden player no longer blanks the list, the Meter tab comes back if you close it, hover tooltips never go stale, and a new dungeon starts a fresh meter (/lazy meter autoreset off to keep old numbers).",
    } },
    { "0.17.2", {
        "PLAN SPAM FIXED! A group plan is only sent, and only announced, when it actually changes. No more same message over and over!",
        "The release zip is cleaner (just the ForeverLazy folder). Download ForeverLazy-0.17.2.zip, not GitHub's Source code.",
    } },
    { "0.17.1", {
        "THE BANK IS A SECOND WINDOW!! Open the bank and your bags sit on the right, the bank on the left. Move stuff across. OHHHH!",
        "Your HEARTHSTONE has its own TRAVEL section at the very top of the bag.",
        "Right-click an item in the bag to USE it again (recipes, food, the sleeping bag).",
        "OPENMAP PLAYS NICE: quest areas, skulls, diamonds, ! and ? show on its big map, and quest givers show for the map you are LOOKING at, not just where you stand.",
        "/lazy questmap debug opens a popup you can copy. /lazy tracker debug does the same for the tracker.",
    } },
    { "0.17.0", {
        "THE BAG HAS REAL SECTIONS NOW!! Equipment, Food and drink, Potions, Bandages, Consumables, Trade goods, Reagents, Recipes, Gems, Ammo, Bags, Keys, Misc and Junk. A section only shows up when you carry something for it! OHHHH!",
        "The bag SCROLLS now, so a full bag is not a giant window. The category buttons are plain text tabs, and the section names are bigger.",
        "NEW SPELL RANK? It goes on your action bars BY ITSELF, in place of the old rank. Switch it off in the options if you hate fun.",
        "INTERRUPT MARKER on nameplates! A mob casts, you see the spell. GREEN border, your interrupt is ready. RED, it is on cooldown. GREY, you have none.",
        "QUEST ITEM REMINDER! Stand where a quest wants an item used and a BUTTON with the item pops up. Click it. Shift-drag to move it.",
        "Quest starter mobs get a BIG gold ! above the nameplate. Pick up a quest from an item drop and your party hears about it!",
        "Click a quest on the game's world map and the arrow points to it. A pin you click in another zone no longer vanishes.",
        "The arrow no longer points at a quest in ANOTHER zone. It waits until you are there, or shows the next stop that is here.",
        "FIXED: nameplate swords and loot bags go away when the quest needs no more of that mob.",
    } },
    { "0.16.0", {
        "ONE BAG WINDOW!! All your bags in ONE window with search, category buttons, quality borders, auto sort and the bank too. Press B! Turn Bagnon OFF and this takes over. OHHHH!",
        "Look inside your OTHER characters' bags, bank and mail from the same window. Full names, like Tank Hanks!",
        "Pick LAYOUT BY CATEGORY in the ... settings and your stuff sorts into Quest, Gear, Consumables, Trade goods, Misc and Junk!",
        "NAMEPLATE ICONS like Questie! A SWORD on mobs you need to kill, a LOOT BAG on mobs that drop what you need, a bag with a ! on mobs that drop a quest STARTER.",
        "The party hears about it! Finish a quest and Forever Lazy tells your group what you did.",
        "QUEST SEARCH, QUEST HISTORY, QUEST CHAINS and quest link tooltips in chat. A ping when you stand next to the person who takes your finished quest!",
        "The coach finds NEW zones and dungeons by itself, so the levelling guide keeps up with WoW Forever. The guide text no longer overlaps.",
        "CHAT TWEAKS like Prat: timestamps, class colours, short channel names, keyword highlight, copy chat, links you can click, and chat windows you can RESIZE. All off until you turn them on in the options!",
        "FIXED: drop rates over 100% in item tooltips now say about 1.5 per kill. Other characters show their full names in item tooltips, and one character no longer shows up twice.",
    } },
    { "0.15.4", {
        "QUEST STARTER ITEMS GO AWAY!! An item that only STARTED a quest no longer sits on your quest item button once the quest is in your log. OHHHH!",
    } },
    { "0.15.3", {
        "CLICK A QUEST in the tracker and it OPENS in your quest log! Ctrl-click to do it next. Yeah!",
        "The tracker title counts your quests out of 40, like 16/40. OHHHH!",
    } },
    { "0.15.2", {
        "JOB'S DONE!! Quest sounds from the game itself: a sound effect when a quest step is done, and the Job's done voice when the quest is ready to hand in. Pick them in the options!",
        "Hover a quest giver and the tooltip lists the quests they GIVE (! ) and the ones you can hand in to them (? ).",
        "CLICK the quest map! Click a pin or a coloured area and the arrow points right there. Hover it for the QUEST LEVEL, the MOB LEVELS and the named area, like Goldshire!",
        "The arrow and the plan name the AREA of each stop, not just the zone.",
        "The damage meter: hover a name and see the MOVES they used, with amounts and percents. It no longer flickers or sticks.",
        "FIXED: fly to a new zone and the arrow now updates by itself!",
    } },
    { "0.15.1", {
        "DROP RATES WITHOUT QUESTIE!! The real chance that every creature drops every quest item, from Questie's own tables. The best place to farm an item is a REAL answer now, not a guess!",
    } },
    { "0.15.0", {
        "Forever Lazy no longer needs Questie: it carries its own quest data and rules, checked against Questie's. Questie still works as a second source. The addon is now GPL-3.0.",
        "The quest map: where your quests' mobs, items and objects are, on the world map and minimap, with coloured areas, a yellow ! for quests to pick up and a yellow ? for hand-ins. The route lines are gone.",
        "Quest tooltips: hover a mob, object or item a quest needs and it says which quest, in bold gold, and how far along you are. In a group it shows each person's progress too, including people who run Questie.",
        "Turn-ins come first in an area that has them. Yellow quests rank above orange. The Ready line in the tracker is green.",
        "Couch mode (/lazy couch), talent reminders (/lazy talents), come back to a quest later, a tracker grouped by zone, mob level ranges (/lazy moblevels), and an update notice with a What's new button.",
    } },    { "0.14.0", {
        "Forever Lazy's own quest tracker (/lazy tracker): your quests in plan order with XP, live objectives and who to turn in to. Click to do one next, right-click for more. It can replace WoW's, has a no-background option, scrolls, resizes and fits its text.",
        "Autopilot (/lazy autopilot on): vendor and trainer stops between quests, then the next zone and a plan for it, by itself.",
        "The arrow points at the nearest spot where the kills or items are, and moves on when you have cleared it.",
        "A step window (/lazy steps) lists the plan as steps and ticks them off. The plan only moves on when a step is really done.",
        "The planner weighs XP for the time, counts nearby quests and leaves small ones out. Quest rewards are picked for your class and spec.",
        "Making sure the plan is right: /lazy plan log shows every change and why, /lazy plan check fixes broken steps, and it asks if you are stuck.",
        "In a group, entering a dungeon your quests need something in shows what you need there. /lazy dungeons here shows it any time.",
    } },
    { "0.13.0", {
        "Level a zone: /lazy level (or /lazy level ashenvale). Plans every quest worth doing in the zone and opens a window of what to get, where to kill and what to hand in.",
        "Ask a guard where something is and the arrow takes you there, then goes away.",
        "Class quests: a pop-up when you enter a zone that has something for one, /lazy class quest for what to do, /lazy class here for this zone.",
        "Plans never include dungeon quests, and the plan rebuilds by itself when you change continent.",
        "Walk close to a quest you can hand in and the plan puts it next. A stop for a quest you have not finished no longer clears just because you arrived.",
        "The craft plan stops where the trainer has new recipes, one batch at a time.",
        "A protected item that is sold anyway puts a big message on the screen. Node pins show a hover tooltip on the minimap too, and fade while the node respawns.",
        "Fixes: skip works again, the arrow menu keeps its skip option, and the craft panel no longer covers the tabs.",
    } },
    { "0.12.0", {
        "A damage meter in its own chat tab called Meter (/lazy meter). It reads the game's built-in meter, so no other addon is needed.",
        "The Hive learns how long each kind of mob takes to kill and what it costs you (/lazy grind), and where players die: you get a word when you walk into a place where people keep dying (/lazy danger).",
        "Ore and herb nodes you gather are marked on the map and minimap, and the arrow can farm them (/lazy nodes farm). /lazy nodes silver lists the zones that have it.",
        "Turn the plan off and keep your place: /lazy plan off, /lazy plan on. The route lines and markers go away while it is off.",
        "Protect items from vendors: /lazy keep <item>. Your Cozy Sleeping Bag is protected from the start; a sale gets bought back.",
        "Fix: the craft plan panel no longer covers the profession window tabs.",
    } },
    { "0.11.2", {
        "Fix: a trip step by tram, boat or flight now finishes when it has taken you away from where you boarded, so the arrow no longer points back at the boarding spot.",
    } },
    { "0.11.1", {
        "Fix: the measured XP per hour was too high (a big quest hand-in after a long walk counted as 30 seconds). The time since your last XP now counts, up to 15 minutes. /lazy pace reset clears the old numbers.",
    } },
    { "0.11.0", {
        "The Coach (/lazy coach, or Ask the Coach in the menus): compares doing the quests here, the best grind and other zones by measured XP per hour and tells you the best thing to do now, with a button to set it up.",
        "Real quest spots: with the Hive on, the addon learns where quest objectives are really done and the plan uses those places instead of the original data. Grind advice can point at where you killed a mob most.",
        "A far-off plan stop starts a flight trip by itself when a flight is quicker.",
        "Fix: a quest handed in out of order, or dropped, is taken out of the plan at once, so the arrow no longer sends you back to its giver.",
    } },
    { "0.10.2", {
        "The plan finishes the quests in an area before walking back to hand any in, unless handing one in continues a chain (Options > Extras to turn it off).",
        "This window now has Sam on it.",
    } },
    { "0.10.1", {
        "The craft plan panel beside the profession window now always appears (it could be missed when another addon loaded that window first), and says why in chat if it cannot.",
    } },
    { "0.10.0", {
        "The Hive: the addon learns from your own play. Your real XP per hour (/lazy pace), the drops you loot (/lazy drops, item tooltips, the crafting plan), how long each quest really takes you, and a session report (/lazy session).",
        "Best grind (/lazy grind): which mobs give the most XP per hour near your level. Rare pins turn into timers after a kill, with how long the rare usually takes to come back.",
        "The guide and the new-zone box show your measured pace and your fastest zone, and quests that were slow for you are marked in the skip menu.",
        "Turn the Hive on (Options > The Hive) to share what it learns with other players who have it on: drop rates, quest times and zone paces, rare spawns on the map, and how many players are in a zone. Only ids and numbers, never your name, and never a track of where you are.",
    } },
    { "0.9.2", {
        "Item tooltips say how many you have in bags, bank, mail, worn and the guild bank, and what your other characters have (/lazy has <item>).",
        "Hunters are warned when ammo runs low, and when a better kind of arrow or bullet opens up for their level.",
    } },
    { "0.9.1", {
        "You can now point the arrow at the nearest library book (right-click the arrow).",
    } },
    { "0.9.0", {
        "The levelling guide: /lazy guide opens your journey to 60 with where you are, quests worth doing, dungeons that fit and a Take me there button. Its text size scales for the couch and TV (A-, A+, TV).",
        "XP hot spots: a light heat layer on the zone map (the XP button, or /lazy xpmap) showing where the quests worth doing for your level are.",
        "One arrow: right-click it and pick what it points at (what is next, my plan, my nearest quest, my partner, my friend's quest). It switches at once.",
    } },
    { "0.8.9", {
        "Hunter pets: a huge shaking FEED ME!!! across the screen when your pet is hungry (it can be turned off), and your own sound clip plays if you put one in media\\custom.",
    } },
    { "0.8.8", {
        "New zone: after you have stayed a little while, a small box offers to plan it. It stays quiet while you are just passing through, and when every quest there is red or grey.",
    } },
    { "0.8.7", {
        "One Forever Lazy button for Titan Panel and other bars: an icon, your next stop, and the whole menu when you hover.",
        "Your route is drawn on the minimap too, and trips are drawn on the world map and minimap with flights, boats and walks in different colours.",
        "A far-off stop: Lazy Mode sends you to a flight master and says where to fly, and the flight map rings that destination.",
        "Lazy Mode skips the trainer when there is nothing to learn. Collected library books turn into a green tick.",
    } },
    { "0.8.6", {
        "A Sam Kinison minimap button.",
        "The services menu on the arrow adapts: in a city it offers every service in the city, in the open world only those within a walk.",
        "This what's new window scrolls.",
    } },
    { "0.8.5", {
        "Right-click the arrow for a short menu: services near me (repair, inn, bank and more, only the ones close by), skip or do this quest next, and Lazy Mode.",
        "The addon's macros have their own icons, and any older ones are renamed to Lazy ... on login.",
    } },
    { "0.8.4", {
        "The craft plan shows how many to make on the recipe row, names the zones to get materials, and has a Clear button.",
        "The old LRXP name is gone: commands are /lazy, macros are called Lazy ..., and your settings carry over. /lrxp still works.",
    } },
    { "0.8.3", {
        "Fixes for this client: crafting and the window buttons now load, and the craft plan reads your recipes.",
        "The recommended recipe lights up in the profession window, with a Show it button.",
        "/lazy check now names any file that failed to load, and errors in commands show in chat.",
    } },
    { "0.8.2", {
        "Buttons and menus in the game windows: a menu on the minimap button, a search box on the world map, quest log buttons, a craft plan beside your profession window.",
        "Numbered stop markers on the route drawn on the world map.",
        "A tour of all this, settings export and import, and this window.",
    } },
    { "0.8.0", {
        "Take me there: /lazy go <place> plans a whole trip by flight path, boat, tram and hearthstone.",
        "Every Forever flight point is built in; boat routes updated.",
    } },
    { "0.7.0", {
        "Lazy Mode, crafting with bank counting, journey, gathering routes, fishing spots, duo mode, modules and presets.",
    } },
}

local newWin
-- autoFade: the window that comes up by itself after an update fades away after 5 seconds (staying put while the mouse is on it)
local function ShowNew(current, newer, who, autoFade)
    newWin = newWin or (function()
        local f = CreateFrame("Frame", "ForeverLazy_New", UIParent)
        f:SetSize(420, 380)
        f:SetPoint("CENTER", 0, 80)
        f:SetFrameStrata("DIALOG")
        f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
        LookPanel(f)
        f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        f.title:SetPoint("TOPLEFT", 14, -24)
        f.title:SetWidth(320); f.title:SetJustifyH("LEFT")
        f.sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        f.sub:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -4); f.sub:SetWidth(320); f.sub:SetJustifyH("LEFT")
        -- Sam, top right (photo: media/CREDITS.txt, CC BY-SA 2.0)
        local face = f:CreateTexture(nil, "ARTWORK")
        face:SetSize(56, 56)
        face:SetPoint("TOPRIGHT", -14, -12)
        face:SetTexture("Interface\\AddOns\\ForeverLazy\\media\\kinison.tga")
        face:SetTexCoord(62 / 256, 186 / 256, 28 / 256, 152 / 256)
        local ohh = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        ohh:SetPoint("TOP", face, "BOTTOM", 0, -2)
        ohh:SetText(L("|cffff3333OH Oh OHH|r"))
        local by = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        by:SetPoint("TOPLEFT", 14, -6); by:SetWidth(330); by:SetJustifyH("LEFT")
        by:SetText(L("Brought to you by Sam Skinison and Tank Hanks"))
        local credit = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        credit:SetPoint("BOTTOM", 0, 14)
        credit:SetWidth(170)
        credit:SetText(L("Photo: The World Famous Comedy Store, CC BY-SA 2.0 (Wikimedia Commons)"))
        -- the list sits in a scroll area so a long history never runs off the window
        f.scroll = CreateFrame("ScrollFrame", "ForeverLazy_NewScroll", f, "UIPanelScrollFrameTemplate")
        f.scroll:SetPoint("TOPLEFT", 14, -92); f.scroll:SetPoint("BOTTOMRIGHT", -34, 46)
        f.content = CreateFrame("Frame", nil, f.scroll)
        f.content:SetSize(360, 10)
        f.scroll:SetScrollChild(f.content)
        f.text = f.content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        f.text:SetPoint("TOPLEFT", 0, 0); f.text:SetWidth(360); f.text:SetJustifyH("LEFT"); f.text:SetJustifyV("TOP")
        -- shown when a newer version exists: where to get it (select the line and copy it)
        f.url = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
        f.url:SetSize(300, 20); f.url:SetPoint("BOTTOMLEFT", 20, 44); f.url:SetAutoFocus(false)
        f.url:SetText("https://github.com/everyday3d/ForeverLazy/releases")
        f.url:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
        f.url:SetScript("OnTextChanged", function(s, user) if user then s:SetText("https://github.com/everyday3d/ForeverLazy/releases") end end)
        f.url:Hide()
        local tourBtn = LookSkin(CreateFrame("Button", nil, f, "UIPanelButtonTemplate"))
        tourBtn:SetSize(120, 24); tourBtn:SetPoint("BOTTOMLEFT", 14, 12); tourBtn:SetText(L("Take the tour"))
        tourBtn:SetScript("OnClick", function() f:Hide(); addon.StartTour() end)
        local close = LookSkin(CreateFrame("Button", nil, f, "UIPanelButtonTemplate"))
        close:SetSize(90, 24); close:SetPoint("BOTTOMRIGHT", -14, 12); close:SetText(L("Close"))
        close:SetScript("OnClick", function() f:Hide() end)
        f:SetScript("OnUpdate", function(self, dt)
            if not self.fadeLeft then return end
            if self:IsMouseOver() then self.fadeLeft = 5; self:SetAlpha(1); return end       -- reading it: it stays
            self.fadeLeft = self.fadeLeft - dt
            if self.fadeLeft <= 0 then
                self.fadeLeft = nil; self:Hide(); self:SetAlpha(1)
            elseif self.fadeLeft < 1 then
                self:SetAlpha(self.fadeLeft)                                                 -- the last second fades out
            end
        end)
        f:SetScript("OnHide", function(self) self.fadeLeft = nil; self:SetAlpha(1) end)
        f:Hide()
        return f
    end)()
    newWin.fadeLeft = nil
    newWin:SetAlpha(1)
    local lines = {}
    for _, v in ipairs(NEW) do
        lines[#lines + 1] = "|cffffd100" .. v[1] .. "|r"
        for _, item in ipairs(v[2]) do lines[#lines + 1] = "  - " .. L(item) end
        lines[#lines + 1] = ""
    end
    newWin.title:SetText(L("What's new new |cffff3333NEWWW!|r"))
    newWin.sub:SetText("Forever Lazy " .. (current or Version()) .. " (installed)")
    if newer then
        newWin.sub:SetText("You have Forever Lazy " .. (current or Version()) .. ". Version " .. newer .. " is out" .. (who and (" (" .. who .. " runs it)") or "") ..
            ". Get it from the link below (select it, Ctrl+C), then reload. The list shows what your installed version has.")
        newWin.url:Show()
        newWin.scroll:SetPoint("TOPLEFT", 14, -160); newWin.scroll:SetPoint("BOTTOMRIGHT", -34, 72)
    else
        newWin.url:Hide()
        newWin.scroll:SetPoint("TOPLEFT", 14, -104); newWin.scroll:SetPoint("BOTTOMRIGHT", -34, 46)
    end
    newWin.text:SetText(table.concat(lines, "\n"))
    newWin.content:SetHeight(newWin.text:GetStringHeight() + 10)
    if newWin.scroll.SetVerticalScroll then newWin.scroll:SetVerticalScroll(0) end
    newWin:Show()
    if autoFade and not newer then newWin.fadeLeft = 5 end
end
-- the one What's new window shared by all of the addons has Forever Lazy in its list too
local function RegisterNews()
    local family = _G.LazyFamilyNews
    if not (family and family.Register) then return false end
    local data = {}
    for i, v in ipairs(NEW) do
        if i > 8 then break end
        local items = {}
        for _, item in ipairs(v[2]) do items[#items + 1] = L(item) end
        data[#data + 1] = { version = tostring(v[1]), changes = items }
    end
    family.Register("ForeverLazy", { title = "Forever Lazy", data = data })
    return true
end
addon.RegisterNews = RegisterNews
function addon.ShowWhatsNew()
    -- a newer version being out still uses the older window (it says where to get it)
    if not addon.newerVersion and RegisterNews() and _G.LazyFamilyNews.Open("ForeverLazy", 1) then return end
    ShowNew(Version(), addon.newerVersion, addon.newerFrom)
end

--------------------------------------------------------------------------------
-- When these show by themselves
--------------------------------------------------------------------------------
local ev = CreateFrame("Frame")
pcall(ev.RegisterEvent, ev, "PLAYER_ENTERING_WORLD")
ev:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_ENTERING_WORLD")
    if not C_Timer then return end
    C_Timer.After(8, function()
        RegisterNews()
        local root = addon.GetRoot()
        if not root then return end
        local current = Version()
        if root.welcomed and not root.tourDone and not root.tourOffered then
            root.tourOffered = true
            Print(L("a quick tour of the buttons: /lazy tour"))
        end
        if root.seenVersion and root.seenVersion ~= current and root.welcomed then
            -- a line in chat, not a window that gets in the way (the full list is one command away)
            Print(string.format(L("Updated to v%s: type /lazy new to see what's new, or use the What's new button in the options."), (tostring(current):gsub("^v", ""))))
        end
        root.seenVersion = current
    end)
end)

local prev = addon.HandleExtraCommand
function addon:HandleExtraCommand(cmd, rest)
    local word = (cmd or ""):lower()
    if word == "tour" then addon.StartTour(); return true
    elseif word == "export" then addon.ExportSettings(); return true
    elseif word == "import" then addon.ImportSettings(); return true
    elseif word == "new" or word == "whatsnew" then
        if ((rest or ""):lower():gsub("%s", "")) == "test" then
            -- shows the line a player gets after an update, so it can be seen without updating
            Print(string.format(L("Updated to v%s: type /lazy new to see what's new, or use the What's new button in the options."), (tostring(Version()):gsub("^v", ""))))
        else addon.ShowWhatsNew() end
        return true
    elseif word == "welcome" then if addon.ShowWelcome then addon.ShowWelcome() end; return true end
    if prev then return prev(self, cmd, rest) end
end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["Help.lua"] = true end end
