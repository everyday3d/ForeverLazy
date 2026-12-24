-- The settings page, under the game's own Options, AddOns.
local ADDON, ns = ...
local addon = ns.addon

local panel = CreateFrame("Frame", "Bagtastic_Options", UIParent)
panel.name = "Bagtastic"
panel:Hide()

local CHECKS = {
    { "Use Bagtastic for the bag keys and buttons",
        function(db) return db.bagsReplace == true end,
        function(db, v) db.bagsReplace = v or nil; if addon.BagSyncWrappers then addon.BagSyncWrappers(true) end end },
    { "New items glow until I have looked at them",
        function(db) return db.bagsNewGlow == true end,
        function(db, v) db.bagsNewGlow = v end },
    { "A \"New\" section for what came in since I last closed my bags",
        function(db) return db.bagsNewSection ~= false end,
        function(db, v) if v then db.bagsNewSection = nil else db.bagsNewSection = false end end },
    { "Item tooltips show how many I have in bags, bank, mail and worn",
        function(db) return db.itemTooltip ~= false end,
        function(db, v) db.itemTooltip = v end },
    { "... and on my other characters and in guild banks",
        function(db) return db.itemTooltipAlts ~= false end,
        function(db, v) db.itemTooltipAlts = v end },
    { "Keep protected items safe from vendors (/bt keep)",
        function(db) return db.keepOn ~= false end,
        function(db, v) db.keepOn = v end },
    { "Sell grey items when I open a vendor",
        function(db) return db.sellGray == true end,
        function(db, v) db.sellGray = v or nil end },
    { "Faster auto loot",
        function(db) return db.fastLoot == true end,
        function(db, v) db.fastLoot = v or nil end },
    { "When my bags are full, show the cheapest things I could throw away",
        function(db) return db.tossPrompt == true end,
        function(db, v) db.tossPrompt = v or nil end },
    { "Bank bag slots under the bank window",
        function(db) return db.bankSlots ~= false end,
        function(db, v) if v then db.bankSlots = nil else db.bankSlots = false end end },
}

local boxes, built, note = {}, false, nil

function addon.OptionsRefresh()
    local db = addon.GetDB()
    if not (built and db) then return end
    for i, box in ipairs(boxes) do box:SetChecked(CHECKS[i][2](db)) end
    note:SetText(addon.bagsQuiet
        and "Forever Lazy is installed, so its bags are in charge and these settings are resting."
        or "/bt opens your bags. The \"...\" button on the bag window has the look and layout settings.")
end

local function Button(text, y, fn)
    local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    b:SetPoint("TOPLEFT", 16, y)
    b:SetSize(220, 22)
    b:SetText(text)
    b:SetScript("OnClick", fn)
    return b
end

local function Build()
    if built then return end
    built = true
    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Bagtastic")
    note = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    note:SetPoint("TOPLEFT", 16, -40)
    local y = -62
    for i, row in ipairs(CHECKS) do
        local box = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
        box:SetPoint("TOPLEFT", 16, y)
        box:SetSize(24, 24)
        local fs = box:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        fs:SetPoint("LEFT", box, "RIGHT", 2, 0)
        fs:SetText(row[1])
        box:SetScript("OnClick", function(self)
            local db = addon.GetDB()
            if db and not addon.bagsQuiet then row[3](db, self:GetChecked() and true or false) end
            addon.OptionsRefresh()
        end)
        boxes[i] = box
        y = y - 26
    end
    Button("Open my bags", y - 12, function() addon.Command("") end)
    Button("Put the bag window back", y - 40, function() addon.Command("reset") end)
    if addon.UpdateRow then addon.UpdateRow(panel, 16, y - 84, 440) end
end

panel:SetScript("OnShow", function() Build(); addon.OptionsRefresh() end)

local category
if Settings and Settings.RegisterCanvasLayoutCategory then
    category = Settings.RegisterCanvasLayoutCategory(panel, "Bagtastic")
    Settings.RegisterAddOnCategory(category)
elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(panel)
end

function addon.OpenOptions()
    if category and Settings.OpenToCategory then Settings.OpenToCategory(category:GetID())
    elseif InterfaceOptionsFrame_OpenToCategory then InterfaceOptionsFrame_OpenToCategory(panel) end
end
