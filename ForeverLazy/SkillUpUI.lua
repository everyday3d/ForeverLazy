-- Skill-Up Planner, the game part: what the game says (skill, prices, what I hold, what I know), the window and /lazy skillup.
--   /lazy skillup                  open the planner
--   /lazy skillup <profession> [skill goal]   plan it and show it
--   /lazy skillup list             say the shopping list in chat
-- The planning itself is in SkillUp.lua.
local ADDON, ns = ...
local addon = ns.addon
local SU = ns.SkillUp
if not (addon and SU) then return end
-- Skillbench is installed: it has the planner, so /lazy skillup just hands over to it
if addon.skillQuiet then
    local prevQ = addon.HandleExtraCommand
    function addon:HandleExtraCommand(cmd, rest)
        local word = (cmd or ""):lower()
        if word == "skillup" or word == "skill" then
            local go = SlashCmdList and SlashCmdList["SKILLBENCH"]
            if go then go(rest or "") else self.Print("Skillbench has the planner now: /sb") end
            return true
        end
        if prevQ then return prevQ(self, cmd, rest) end
    end
    return
end
local api = ns.api
local Print = addon.Print
-- rounded corners, when the look that is loaded has them (square is better than no planner)
local function Round(f, r) if addon.Look and addon.Look.Round then addon.Look.Round(f, r) end end
local function LookClose(b) return addon.Look and addon.Look.SkinClose(b) or b end

local CALLER = ADDON
local CMD = (ADDON == "ForeverLazy") and "/lazy skillup" or "/skillbench"          -- what to type, said in my own words
local win, plan, chosenProf, goal, query, results
local browsing, openCats, picked = false, {}, nil          -- the "All recipes" view: folded groups and the recipe opened up

--------------------------------------------------------------------------------
-- What the game says
--------------------------------------------------------------------------------
local function Root()
    local root = addon.GetRoot()
    root.skillSeen = root.skillSeen or {}
    return root.skillSeen
end

-- my skill and its cap in every profession I have. This client lists skills through C_SkillInfo; the old calls are the fallback.
local function MySkills()
    local out = {}
    local mine = {}
    for _, name in ipairs(SU.Professions()) do mine[name:lower()] = name end
    local function Add(name, rank, max)
        local ours = name and mine[tostring(name):lower()]
        if ours and type(rank) == "number" then
            local seen = out[ours]
            if not seen or rank > seen.rank then out[ours] = { rank = rank, max = max or (seen and seen.max) or rank } end
        end
    end
    local S = C_SkillInfo
    if S and S.GetNumSkillLines and S.GetSkillLineInfo then
        -- lines under a closed header are not listed: open them, from the bottom up
        if S.ExpandSkillHeader then
            for i = S.GetNumSkillLines(), 1, -1 do
                local line = S.GetSkillLineInfo(i)
                if line and line.isHeader and line.isCollapsed then pcall(S.ExpandSkillHeader, i) end
            end
        end
        for i = 1, S.GetNumSkillLines() do
            local line = S.GetSkillLineInfo(i)
            if line and not line.isHeader then Add(line.name, line.rank or line.skillRank, line.maxRank or line.skillMaxRank) end
        end
    elseif GetNumSkillLines and GetSkillLineInfo then
        for i = 1, GetNumSkillLines() do
            local name, header, _, rank, _, _, maxRank = GetSkillLineInfo(i)
            if name and not header then Add(name, rank, maxRank) end
        end
    end
    return out
end
local function Call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if ok then return v end
end

local function Market(id)
    local a = type(Auctionator) == "table" and Auctionator.API and Auctionator.API.v1
    if type(a) == "table" then
        local p = Call(a.GetAuctionPriceByItemID, CALLER, id)
        if type(p) == "number" and p > 0 then return p end
    end
    local t = rawget(_G, "TSM_API")
    if type(t) == "table" and type(rawget(t, "GetCustomPriceValue")) == "function" then
        local key = "i:" .. id
        local p = Call(t.GetCustomPriceValue, "DBMinBuyout", key)
        if not (type(p) == "number" and p > 0) then p = Call(t.GetCustomPriceValue, "DBMarket", key) end
        if type(p) == "number" and p > 0 then return p end
    end
end
function SU.HasPrices()
    return (type(Auctionator) == "table" and Auctionator.API and Auctionator.API.v1 and true) or rawget(_G, "TSM_API") ~= nil
end

local function Context()
    local QDB = (api and api.QuestieReady and api.QuestieReady()) and api.GetQuestie and api.GetQuestie() or nil
    local seen = Root()
    return {
        level = UnitLevel and UnitLevel("player") or 60,
        known = function(spell)
            if IsPlayerSpell and IsPlayerSpell(spell) then return true end
            if IsSpellKnown and IsSpellKnown(spell) then return true end
            return false
        end,
        have = function(id) return (GetItemCount and GetItemCount(id, true)) or 0 end,
        vendor = function(id)
            if not QDB then return false end
            local v = QDB.QueryItemSingle(id, "vendors")
            return type(v) == "table" and next(v) ~= nil
        end,
        market = Market,
        fee = function(r) local s = seen[r.n]; return s and s.fee end,
        req = function(r) local s = seen[r.n]; return s and s.req end,
    }
end

-- the trainer's window tells me what each recipe costs and what skill it wants: kept for the plan
local function ReadTrainer()
    if not (GetNumTrainerServices and GetTrainerServiceInfo) then return end
    local seen = Root()
    local lookup = {}
    for _, prof in ipairs(SU.Professions()) do
        for _, r in ipairs(SU.Data().recipes[prof]) do lookup[r.n] = true end
    end
    for i = 1, GetNumTrainerServices() do
        local name, _, category = GetTrainerServiceInfo(i)
        if name and category ~= "header" and lookup[name] then
            local cost = GetTrainerServiceCost and select(1, GetTrainerServiceCost(i))
            local _, level = (GetTrainerServiceSkillReq and GetTrainerServiceSkillReq(i))
            seen[name] = seen[name] or {}
            if type(cost) == "number" then seen[name].fee = cost end
            if type(level) == "number" and level > 0 then seen[name].req = level end
        end
    end
end

--------------------------------------------------------------------------------
-- Making the plan, and saying it
--------------------------------------------------------------------------------
local function Colour(hex, text) return "|cff" .. hex .. text .. "|r" end
local GOLD, TEAL, GREY, RED = "ffd100", "33d6c0", "a0a6b4", "ff7a6a"

local function Name(id) return SU.ItemName(id) end

local function Words(p, skill)
    local out = {}
    local function Add(line) out[#out + 1] = line end
    if plan.empty then
        Add(string.format("%s is already at %d. Pick a higher goal.", p.prof, p.from))
        return out
    end
    Add(string.format("%s: skill %d to %d", Colour(GOLD, p.prof), p.from, p.to))
    Add(Colour(GREY, string.format("About %s in all%s, and about %s of it to buy.", SU.Money(p.total),
        p.fees > 0 and (" plus " .. SU.Money(p.fees) .. " to learn recipes") or "", SU.Money(p.toBuy))))
    if p.guess then Add(Colour(RED, "Some prices are guesses: scan the auction house, or have Auctionator or TSM, for real ones.")) end
    for _, note in ipairs(p.notes) do Add(Colour(RED, note)) end
    Add(" ")
    Add(Colour(TEAL, "Steps"))
    local now = SU.StepAt(p, skill)
    for i, st in ipairs(p.steps) do
        local done = skill >= st.to
        local line = string.format("%d.  Make %s until skill %d  (from %d: usually about %d crafts, materials for %d)  (%s)", i, st.r.n, st.to, st.from, math.ceil(st.expected - 1e-9), st.safe, SU.Money(st.cost))
        if st.buyItem then
            line = line .. string.format("  - buy %s from a vendor (%s)", SU.ItemName(st.buyItem), SU.Money(st.fee))
        elseif not st.known and not st.byItem then
            line = line .. string.format("  - learn it from the trainer (%s%s)", st.estimated and "about " or "", SU.Money(st.fee))
        elseif st.byItem then
            line = line .. "  - learn it from the recipe in your bags"
        end
        if done then line = Colour(GREY, line) elseif st == now then line = Colour(GOLD, "> " .. line) end
        Add(line)
    end
    if p.extraLearn and #p.extraLearn > 0 then
        Add(" ")
        Add(Colour(TEAL, "Also learn, to make parts yourself"))
        for _, e in ipairs(p.extraLearn) do Add(string.format("    %s (%s%s)", e.r.n, e.estimated and "about " or "", SU.Money(e.fee))) end
    end
    local makes = {}
    for id, n in pairs(p.makes or {}) do makes[#makes + 1] = { id = id, n = n } end
    table.sort(makes, function(a, b) return Name(a.id) < Name(b.id) end)
    if #makes > 0 then
        Add(" ")
        Add(Colour(TEAL, "Make along the way"))
        for _, m in ipairs(makes) do Add(string.format("    %d x %s", m.n, Name(m.id))) end
    end
    local list = {}
    for id, n in pairs(p.mats) do list[#list + 1] = { id = id, n = n, need = p.need[id] or 0 } end
    table.sort(list, function(a, b) return Name(a.id) < Name(b.id) end)
    Add(" ")
    Add(Colour(TEAL, "Materials"))
    for _, m in ipairs(list) do
        local have = (GetItemCount and GetItemCount(m.id, true)) or 0
        local line = string.format("    %d x %s   (have %d%s)", m.n, Name(m.id), have, m.need > 0 and (", buy " .. m.need) or "")
        Add(m.need > 0 and line or Colour(GREY, line))
    end
    return out
end

-- where a recipe comes from: what the game and Questie say about the item it is learned from
local function Questie()
    return (api and api.QuestieReady and api.QuestieReady()) and api.GetQuestie and api.GetQuestie() or nil
end

local function Names(QDB, ids, limit, friendly)
    local out, n = {}, 0
    for _, npc in pairs(ids or {}) do
        local ok = true
        if friendly and QDB.IsFriendlyToPlayer then ok = QDB.IsFriendlyToPlayer(QDB.QueryNPCSingle(npc, "friendlyToFaction")) end
        local name = ok and QDB.QueryNPCSingle(npc, "name")
        if name then
            n = n + 1
            if #out < limit then out[#out + 1] = name end
        end
    end
    return out, n
end

local function HowLearned(r, profession)
    local lines = {}
    local ctx = Context()
    local known = ctx.known(r.s)
    if known then lines[#lines + 1] = Colour(TEAL, "You already know this recipe.") end
    if r.start then
        lines[#lines + 1] = "Known from the start: every " .. "character of the profession has it."
    elseif r.ri then
        lines[#lines + 1] = string.format("Learned from an item: %s", Colour(GOLD, SU.ItemName(r.ri)))
        local QDB = Questie()
        local knownSource = false
        if QDB then
            local v = Names(QDB, QDB.QueryItemSingle(r.ri, "vendors"), 3, true)
            if #v > 0 then lines[#lines + 1] = "    Sold by: " .. table.concat(v, ", ") end
            local d, total = Names(QDB, QDB.QueryItemSingle(r.ri, "npcDrops"), 4, false)
            if #d > 0 then lines[#lines + 1] = string.format("    Dropped by: %s%s", table.concat(d, ", "), total > #d and (" and " .. (total - #d) .. " more") or "") end
            local q = QDB.QueryItemSingle(r.ri, "questRewards")
            if type(q) == "table" and next(q) then lines[#lines + 1] = "    Also a quest reward." end
            knownSource = #v > 0 or #d > 0 or (type(q) == "table" and next(q) ~= nil)
        end
        -- what you have seen yourself (vendors, quest offers, drops you looted)
        if addon.RecipeSeen then
            local seen = addon.RecipeSeen(r.ri)
            for _, s in ipairs(seen.vendors) do
                lines[#lines + 1] = string.format("    %s sells it%s %s", s.name or "A vendor", s.zone and (" in " .. s.zone) or "", Colour(GREY, "(seen by you)"))
                knownSource = true
            end
            for _, s in ipairs(seen.quests) do
                lines[#lines + 1] = string.format("    Reward of the quest %s%s%s %s", Colour(GOLD, s.title), s.giver and (" from " .. s.giver) or "", s.zone and (" in " .. s.zone) or "", Colour(GREY, "(seen by you)"))
                knownSource = true
            end
            if seen.drop then
                lines[#lines + 1] = string.format("    Dropped by %s, %d%% of the kills you saw %s", seen.drop.name or "a creature", math.floor((seen.drop.rate or 0) * 100 + 0.5), Colour(GREY, "(seen by you)"))
                knownSource = true
            end
        end
        if not knownSource then
            lines[#lines + 1] = Colour(GREY, "    No source known yet. Open vendors, read quest offers and loot as you play, and I will remember where you find it.")
        end
    else
        local seen = Root()[r.n]
        lines[#lines + 1] = string.format("Taught by a trainer, once your skill is %d.%s", (seen and seen.req) or r.req or 1,
            seen and seen.fee and (" Cost: " .. SU.Money(seen.fee) .. ".") or " Open the trainer once and I will remember the price.")
        for _, tr in ipairs(addon.TrainersSeen and addon.TrainersSeen(profession) or {}) do
            lines[#lines + 1] = string.format("    Trainer you have seen: %s%s", tr.name or "?", tr.zone and (" in " .. tr.zone) or "")
        end
    end
    return lines
end

local function SearchWords()
    local out = {}
    local function Add(line) out[#out + 1] = line end
    if not results or #results == 0 then
        Add(query and #query >= 2 and ("No recipe matches " .. Colour(GOLD, query) .. ".") or "Type at least two letters of a recipe, the thing it makes, or a material.")
        return out
    end
    local mine = MySkills()
    Add(Colour(TEAL, string.format("%d match%s for %s", #results, #results == 1 and "" or "es", query)))
    for i, hit in ipairs(results) do
        local r = hit.r
        Add(" ")
        Add(string.format("%d.  %s  (%s)", i, Colour(GOLD, r.n), hit.prof))
        local rank = mine[hit.prof] and mine[hit.prof].rank
        Add(Colour(GREY, string.format("    Skill: orange %d, yellow %d, green %d, grey %d%s", r.req or 1, r.y or 0, r.g or 0, r.gr or 0,
            rank and string.format("   (yours: %d)", rank) or "   (you do not have this profession)")))
        for _, l in ipairs(HowLearned(r, hit.prof)) do Add("    " .. l) end
        local mats = {}
        for _, re in ipairs(r.r) do
            mats[#mats + 1] = string.format("%d x %s (%d)", re[2], Name(re[1]), (GetItemCount and GetItemCount(re[1], true)) or 0)
        end
        if #mats > 0 then Add("    Needs: " .. table.concat(mats, ", ")) end
    end
    Add(" ")
    Add(Colour(GREY, CMD .. " where <number> puts an arrow on the nearest place to get that recipe."))
    return out
end

--------------------------------------------------------------------------------
-- Drawing the plan: cards for the steps, rows for the materials, three numbers on top
--------------------------------------------------------------------------------
local C = {
    text = { 0.93, 0.94, 0.97 }, muted = { 0.62, 0.66, 0.74 }, gold = { 0.96, 0.78, 0.38 }, goldDark = { 0.10, 0.07, 0.02 },
    teal = { 0.20, 0.84, 0.75 }, green = { 0.42, 0.85, 0.45 }, amber = { 0.95, 0.70, 0.25 }, red = { 1.0, 0.48, 0.42 },
    card = { 0.10, 0.12, 0.19 }, edge = { 0.26, 0.31, 0.42 },
}
local ROW_W = 520

local fontPath
local function Fnt(fs, size, c, flags)
    fontPath = fontPath or (GameFontNormal and GameFontNormal:GetFont()) or "Fonts\\FRIZQT__.TTF"
    fs:SetFont(fontPath, size, flags or "")
    c = c or C.text
    fs:SetTextColor(c[1], c[2], c[3])
    return fs
end
local function Tint(tex, c, a) tex:SetColorTexture(c[1], c[2], c[3], a or c[4] or 1) end

-- the pictures: an item or profession icon cut round, on a coloured ring
local PROF_ICON = { Alchemy = "Trade_Alchemy", Blacksmithing = "Trade_BlackSmithing", Cooking = "INV_Misc_Food_15", Enchanting = "Trade_Engraving",
    Engineering = "Trade_Engineering", ["First Aid"] = "Spell_Holy_SealOfSacrifice", Leatherworking = "INV_Misc_ArmorKit_17", Tailoring = "Trade_Tailoring" }
local function ItemIcon(id)
    local icon = id and ((C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id)))
    return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end
local function Medal(parent, size)
    local m = CreateFrame("Frame", nil, parent)
    m:SetSize(size, size)
    m.ring = m:CreateTexture(nil, "ARTWORK"); m.ring:SetAllPoints()
    m.ring:SetColorTexture(1, 1, 1, 1)
    pcall(function()
        local edge = m:CreateMaskTexture()
        edge:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        edge:SetAllPoints(m.ring)
        m.ring:AddMaskTexture(edge)
    end)
    m.icon = m:CreateTexture(nil, "OVERLAY")
    m.icon:SetPoint("TOPLEFT", 2, -2); m.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    pcall(function()
        local mask = m:CreateMaskTexture()
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(m.icon)
        m.icon:AddMaskTexture(mask)
    end)
    m:SetScript("OnEnter", function(self)
        local id = rawget(self, "item")
        if not (id and GameTooltip and GameTooltip.SetItemByID) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetItemByID(id); GameTooltip:Show()
    end)
    m:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    function m.show(texture, ring, item)
        m.icon:SetTexture(texture)
        m.ring:SetVertexColor(ring[1], ring[2], ring[3], 1)
        m.item = item
        m:EnableMouse(item and true or false)
        m:Show()
    end
    return m
end
local function RowMedal(r, size)
    if not rawget(r, "art") then r.art = Medal(r, size) end
    r.art:SetSize(size, size); r.art:ClearAllPoints()
    return r.art
end

local function NewRow(parent)
    local r = CreateFrame("Frame", nil, parent)
    r:SetWidth(ROW_W)
    r.bg = r:CreateTexture(nil, "BACKGROUND"); r.bg:SetAllPoints()
    r.stripe = r:CreateTexture(nil, "BORDER")
    r.stripe:SetPoint("TOPLEFT", 3, -6); r.stripe:SetPoint("BOTTOMLEFT", 3, 6); r.stripe:SetWidth(3)
    Round(r, 9)
    r.rule = r:CreateTexture(nil, "BORDER")
    r.rule:SetPoint("BOTTOMLEFT"); r.rule:SetPoint("BOTTOMRIGHT"); r.rule:SetHeight(1)
    r.num = Fnt(r:CreateFontString(nil, "OVERLAY"), 18, C.muted, "OUTLINE")
    r.title = Fnt(r:CreateFontString(nil, "OVERLAY"), 13, C.text)
    r.sub = Fnt(r:CreateFontString(nil, "OVERLAY"), 10, C.muted)
    r.right = Fnt(r:CreateFontString(nil, "OVERLAY"), 12, C.gold)
    r.track = r:CreateTexture(nil, "ARTWORK")
    r.fill = r:CreateTexture(nil, "OVERLAY")
    if r.SetScript then r:SetScript("OnMouseUp", function(self) local go = rawget(self, "onClick"); if go then go() end end) end
    return r
end

-- a row's ground: rounded with a faint teal edge (nothing at all when no alpha is given)
local function Ground(r, c, a)
    if r.roundKit then
        r:SetBackdropColor(c[1], c[2], c[3], a or 0)
        r:SetBackdropBorderColor(C.teal[1], C.teal[2], C.teal[3], a and 0.22 or 0)
    elseif a then
        Tint(r.bg, c, a); r.bg:Show()
    end
end

local function Clear(r)
    Ground(r, C.card)
    r:SetAlpha(1)
    r.onClick = nil; r:EnableMouse(false)
    r.title:SetWidth(0)
    r.bg:Hide(); r.stripe:Hide(); r.rule:Hide(); r.track:Hide(); r.fill:Hide()
    for _, fs in ipairs({ r.num, r.title, r.sub, r.right }) do fs:SetText(""); fs:ClearAllPoints() end
    if rawget(r, "craft") then r.craft:Hide() end
    if rawget(r, "art") then r.art:Hide() end
    if rawget(r, "gem") then r.gem:Hide() end
    if rawget(r, "fade") then r.fade:Hide() end
    if rawget(r, "lack") then r.lack:Hide() end
    if rawget(r, "make") then r.make:Hide() end
    for _, p in ipairs(rawget(r, "parts") or {}) do p.text:Hide(); p.button:Hide() end
end

-- "Craft": hand the game this step's recipe and stop it the moment the step's skill is reached, so lucky skill-ups do not
-- leave it making things that are no longer needed. The profession's own window has to be open.
local watch, watcher

-- what the Craft buttons have to say goes in a small window of its own, newest at the bottom: a chat line is easy to miss
-- behind the planner. Without frames to draw with, it is said in chat.
local box, said = nil, {}
local function Tell(msg)
    said[#said + 1] = msg
    while #said > 6 do table.remove(said, 1) end
    if not box then
        local ok = pcall(function()
            local f = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
            f:SetSize(380, 80); f:SetPoint("TOP", UIParent, "TOP", 0, -150)
            f:SetFrameStrata("TOOLTIP"); f:SetClampedToScreen(true); if f.SetToplevel then f:SetToplevel(true) end
            f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
            f:SetScript("OnDragStart", f.StartMoving); f:SetScript("OnDragStop", f.StopMovingOrSizing)
            f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
            f:SetBackdropColor(0.04, 0.06, 0.1, 0.96); f:SetBackdropBorderColor(0.31, 0.82, 0.77, 0.8)
            Round(f, 14)
            local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            title:SetPoint("TOPLEFT", 12, -10); title:SetText("Crafting")
            f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            f.text:SetPoint("TOPLEFT", 12, -30); f.text:SetWidth(356); f.text:SetJustifyH("LEFT"); f.text:SetSpacing(3)
            local x = LookClose(CreateFrame("Button", nil, f, "UIPanelCloseButton"))
            x:SetPoint("TOPRIGHT", 2, 2)
            x:SetScript("OnClick", function() f:Hide(); while #said > 0 do table.remove(said) end end)
            box = f
        end)
        if not (ok and box) then return addon.Print(msg) end
    end
    box.text:SetText(table.concat(said, "\n"))
    box:SetHeight(44 + math.max(16, tonumber(box.text.GetStringHeight and box.text:GetStringHeight()) or 16))
    box:Show()
    if box.Raise then box:Raise() end
end
SU.Tell = Tell

local function SkillNow(prof) local mine = MySkills()[prof]; return mine and mine.rank or 0 end
local function StopWatch() watch = nil; if watcher then watcher:UnregisterAllEvents() end end
local function Watch(_, event)
    if not watch then return StopWatch() end
    if event == "UNIT_SPELLCAST_INTERRUPTED" then return StopWatch() end          -- moved, or stopped by hand
    local T = C_TradeSkillUI
    if SkillNow(watch.prof) >= watch.to then
        StopWatch()
        if T.StopRecipeRepeat and pcall(T.StopRecipeRepeat) then Tell("Step done: crafting stopped.") end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" and T.GetRemainingRecasts then
        local ok, left = pcall(T.GetRemainingRecasts)
        if ok and type(left) == "number" and left <= 1 then StopWatch() end
    end
end

-- what stands between me and one more of this: what is short in my bags, and for a part I make myself, what that takes
function SU.Missing(r, prof)
    local out = {}
    local function InBags(id) return (GetItemCount and GetItemCount(id)) or 0 end
    for _, need in ipairs(r.r or {}) do
        local id, short = need[1], need[2] - InBags(need[1])
        if short > 0 then
            local line = short .. " x " .. SU.ItemName(id)
            for _, maker in ipairs(SU.Data().recipes[prof] or {}) do
                if maker.i == id then
                    local parts = {}
                    local times = math.ceil(short / (maker.c or 1))
                    for _, part in ipairs(maker.r) do
                        parts[#parts + 1] = string.format("%d %s, you have %d", part[2] * times, SU.ItemName(part[1]), InBags(part[1]))
                    end
                    line = line .. " (make it: " .. table.concat(parts, "; ") .. ")"
                    break
                end
            end
            out[#out + 1] = line
        end
    end
    return out
end

-- the step's recipe as the open profession window knows it: by its number first, then by its name (the game's number for
-- a recipe is not always the one in our list)
local function OpenRecipe(T, r)
    local info = T.GetRecipeInfo(r.s)
    if info and info.learned and (info.name == nil or info.name == r.n) then return info, r.s end
    for _, id in ipairs(T.GetAllRecipeIDs and T.GetAllRecipeIDs() or {}) do
        local other = T.GetRecipeInfo(id)
        if other and other.learned and other.name == r.n then return other, id end
    end
    -- the game does not say "learned" for every recipe: trust it unless it says no
    if info and info.learned ~= false then return info, r.s end
end

function SU.CraftStep(st, prof)
    local T = C_TradeSkillUI
    if not (T and T.CraftRecipe and T.GetRecipeInfo) then return Tell("This game will not let me start a craft.") end
    -- short of something: say what, whichever window is open
    local lacking = SU.Missing(st.r, prof)
    if #lacking > 0 then return Tell("To make " .. st.r.n .. " you are missing " .. table.concat(lacking, ", ") .. ".") end
    local info, recipe = OpenRecipe(T, st.r)
    if not info then
        local open = T.GetBaseProfessionInfo and T.GetBaseProfessionInfo()
        return Tell(string.format("To craft %s, click the %s icon on your Professions window to open its recipe list, then press Craft again. (Window: %s, ready: %s, recipes listed: %d.)",
            st.r.n, prof, tostring(open and open.professionName), tostring(T.IsTradeSkillReady and T.IsTradeSkillReady()),
            #(T.GetAllRecipeIDs and T.GetAllRecipeIDs() or {})))
    end
    local can = info.numAvailable
    if can == nil then can = #SU.Missing(st.r, prof) == 0 and st.safe or 0 end
    if can < 1 then
        local short = SU.Missing(st.r, prof)
        if #short == 0 then return Tell("You cannot make " .. st.r.n .. " yet: check for a tool or a place it needs (anvil, fire).") end
        return Tell("To make " .. st.r.n .. " you are missing " .. table.concat(short, ", ") .. ".")
    end
    -- enough for bad luck when we can stop it; only the usual number when we cannot
    local n = T.StopRecipeRepeat and st.safe or math.ceil(st.expected - 1e-9)
    n = math.max(1, math.min(can, n))
    if T.StopRecipeRepeat then
        watch = { prof = prof, to = st.to }
        if not watcher then watcher = CreateFrame("Frame"); watcher:SetScript("OnEvent", Watch) end
        watcher:RegisterEvent("SKILL_LINES_CHANGED")
        for _, e in ipairs({ "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_INTERRUPTED" }) do
            if watcher.RegisterUnitEvent then watcher:RegisterUnitEvent(e, "player") else watcher:RegisterEvent(e) end
        end
    end
    T.CraftRecipe(recipe, n)
    SU.WatchEvent = Watch
    return n
end

-- a part I can make myself from what is in my bags: the recipe, and how many crafts (no more than are wanted). Nil when
-- there is no recipe for it in a craft of mine, or not enough for even one
function SU.Part(id, prof, want)
    if not want or want < 1 then return nil end
    local mine = MySkills()
    local order = { prof }
    for name in pairs(mine) do if name ~= prof then order[#order + 1] = name end end
    for _, p in ipairs(order) do
        for _, maker in ipairs(SU.Data().recipes[p] or {}) do
            if maker.i == id and (not mine[p] or (mine[p].rank or 0) >= (maker.req or 0)) then
                local can
                for _, part in ipairs(maker.r or {}) do
                    local n = math.floor(((GetItemCount and GetItemCount(part[1])) or 0) / part[2])
                    can = can and math.min(can, n) or n
                end
                if can and can >= 1 then return { r = maker, prof = p, id = id, n = math.min(can, math.ceil(want / (maker.c or 1))) } end
            end
        end
    end
end

-- did the game start casting after I asked? It says nothing when it quietly refuses, so I look, and report what I asked for
local listen, heard
local function Expect(what, recipe, info)
    if not (C_Timer and C_Timer.After) then return end
    if not listen then
        listen = CreateFrame("Frame")
        listen:SetScript("OnEvent", function() heard = true end)
    end
    heard = false
    for _, e in ipairs({ "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_START" }) do
        if listen.RegisterUnitEvent then listen:RegisterUnitEvent(e, "player") else listen:RegisterEvent(e) end
    end
    C_Timer.After(1.5, function()
        listen:UnregisterAllEvents()
        if heard then return end
        local T = C_TradeSkillUI
        local open = T.GetBaseProfessionInfo and T.GetBaseProfessionInfo()
        Tell(string.format("The game did not start %s. (recipe %s, can make %s, learned %s, window %s)", what, tostring(recipe),
            tostring(info.numAvailable), tostring(info.learned), tostring(open and open.professionName)))
    end)
end

function SU.CraftPart(part)
    local T = C_TradeSkillUI
    if not (T and T.CraftRecipe and T.GetRecipeInfo) then return Tell("This game will not let me start a craft.") end
    local info, recipe = OpenRecipe(T, part.r)
    if not info then return Tell(string.format("To craft %s, open its recipe list from the %s icon on your Professions window, then press Craft again.", part.r.n, part.prof)) end
    local n = math.min(part.n, info.numAvailable or part.n)
    if n < 1 then return Tell("You cannot make " .. part.r.n .. " yet: check for a tool or a place it needs (anvil, fire).") end
    StopWatch()                        -- a step's "stop at this skill" is not for its parts
    Tell(string.format("Crafting %d x %s.", n, part.r.n))
    Expect(part.r.n, recipe, info)
    T.CraftRecipe(recipe, n)
    return n
end

-- our own glass button (dark, thin teal edge), so it never shows as the game's plain red one
local function GlassButton(parent, text, w)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b.glassSkip = true
    b:SetSize(w, 20)
    b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
    local function Paint(over)
        b:SetBackdropColor(0.07, 0.12, 0.17, over and 1 or 0.9)
        b:SetBackdropBorderColor(C.teal[1], C.teal[2], C.teal[3], over and 1 or 0.65)
    end
    local label = Fnt(b:CreateFontString(nil, "OVERLAY"), 12, C.text)
    label:SetPoint("CENTER"); label:SetText(text)
    b:SetScript("OnEnter", function() Paint(true) end)
    b:SetScript("OnLeave", function() Paint(false) end)
    Round(b, 10)
    Paint(false)
    b.label = label
    return b
end

local STYLE = {}
function STYLE.head(r, it)
    Clear(r); r:SetHeight(28)
    Fnt(r.title, 12, C.teal, "OUTLINE")
    r.title:SetPoint("BOTTOMLEFT", 18, 6); r.title:SetText(it.text)
    if not rawget(r, "gem") then
        r.gem = r:CreateTexture(nil, "OVERLAY"); r.gem:SetSize(7, 7)
        pcall(function() r.gem:SetRotation(math.rad(45)) end)
        r.fade = r:CreateTexture(nil, "ARTWORK"); r.fade:SetPoint("BOTTOMLEFT"); r.fade:SetPoint("BOTTOMRIGHT"); r.fade:SetHeight(2)
    end
    Tint(r.gem, C.gold, 1); r.gem:ClearAllPoints(); r.gem:SetPoint("BOTTOMLEFT", 4, 8); r.gem:Show()
    r.fade:SetColorTexture(1, 1, 1, 1)
    if not pcall(function() r.fade:SetGradient("HORIZONTAL", CreateColor(C.teal[1], C.teal[2], C.teal[3], 0.9), CreateColor(C.teal[1], C.teal[2], C.teal[3], 0)) end) then
        Tint(r.fade, C.teal, 0.4)
    end
    r.fade:Show()
    if it.right then Fnt(r.right, 11, C.muted); r.right:SetPoint("BOTTOMRIGHT", -4, 5); r.right:SetText(it.right) end
end
function STYLE.note(r, it)
    Clear(r)
    Fnt(r.title, 11, it.colour or C.muted)
    r.title:SetPoint("TOPLEFT", it.indent or 4, -4); r.title:SetWidth(ROW_W - (it.indent or 4) - 4); r.title:SetJustifyH("LEFT"); r.title:SetText(it.text)
    r:SetHeight(math.max(20, (r.title:GetStringHeight() or 14) + 8))
end
function STYLE.step(r, it)
    Clear(r); r:SetHeight(52)
    local st = it.st
    Ground(r, C.card, it.now and 0.95 or 0.7)
    Tint(r.stripe, it.done and C.green or (it.now and C.gold or C.edge), 1); r.stripe:Show()
    local art = RowMedal(r, 34)
    art:SetPoint("TOPLEFT", 12, -9)
    art.show(st.r.i and ItemIcon(st.r.i) or ("Interface\\Icons\\" .. (PROF_ICON[it.plan.prof] or "INV_Misc_QuestionMark")),
        it.done and C.green or (it.now and C.gold or C.teal), st.r.i)
    if not rawget(r, "badge") then r.badge = CreateFrame("Frame", nil, art); r.badge:SetAllPoints(); r.num = r.badge:CreateFontString(nil, "OVERLAY") end
    Fnt(r.num, 12, it.now and C.gold or C.text, "OUTLINE"); r.num:ClearAllPoints(); r.num:SetPoint("BOTTOMRIGHT", art, "BOTTOMRIGHT", 3, -3); r.num:SetText(tostring(it.index))
    Fnt(r.title, 13, C.text)
    r.title:SetPoint("TOPLEFT", 56, -9); r.title:SetPoint("RIGHT", r, "RIGHT", -110, 0); r.title:SetJustifyH("LEFT")
    r.title:SetText(string.format("%s until skill %d", st.r.n, st.to))     -- a skill to stop at, not a number to make
    local how
    if st.known then how = "you know it"
    elseif st.buyItem then how = string.format("plans from a vendor, %s", SU.Money(st.fee))
    elseif st.byItem then how = "learn it from the recipe in your bags"
    else how = string.format("learn it at a trainer for %s%s", st.estimated and "about " or "", SU.Money(st.fee)) end
    Fnt(r.sub, 10, C.muted)
    r.sub:SetPoint("TOPLEFT", 56, -28); r.sub:SetPoint("RIGHT", r, "RIGHT", -12, 0); r.sub:SetJustifyH("LEFT"); r.sub:SetText(string.format("From %d  -  usually about %d crafts, materials for %d  -  %s", st.from, math.ceil(st.expected - 1e-9), st.safe, how))
    Fnt(r.right, 13, C.gold); r.right:SetPoint("TOPRIGHT", -12, -9); r.right:SetText(SU.Money(st.cost))
    -- where this step sits in the whole climb
    local span = math.max(1, it.plan.to - it.plan.from)
    local w = ROW_W - 68
    Tint(r.track, C.edge, 0.45); r.track:ClearAllPoints()
    r.track:SetPoint("BOTTOMLEFT", 56, 6); r.track:SetSize(w, 3); r.track:Show()
    Tint(r.fill, it.done and C.green or (it.now and C.gold or C.teal), 1); r.fill:ClearAllPoints()
    r.fill:SetPoint("BOTTOMLEFT", 56 + w * (st.from - it.plan.from) / span, 6)
    r.fill:SetSize(math.max(3, w * (st.to - st.from) / span), 3); r.fill:Show()
    if it.done then r:SetAlpha(0.55) end
    -- the step you are on gets a button (not Enchanting: each enchant needs an item picked)
    if it.now and not it.done and st.r.i and it.plan.prof ~= "Enchanting" then
        if not rawget(r, "craft") then
            r.craft = GlassButton(r, "Craft", 64)
            r.craft:SetPoint("TOPRIGHT", -10, -24)
        end
        r.craft:SetScript("OnClick", function() SU.CraftStep(st, it.plan.prof) end)
        r.craft:Show()
        r.sub:SetPoint("RIGHT", r, "RIGHT", -82, 0)
        local short = SU.Missing(st.r, it.plan.prof)
        if #short > 0 then
            if not rawget(r, "lack") then r.lack = r:CreateFontString(nil, "OVERLAY") end
            Fnt(r.lack, 10, C.red)
            r.lack:ClearAllPoints(); r.lack:SetPoint("TOPLEFT", 56, -44); r.lack:SetPoint("RIGHT", r, "RIGHT", -10, 0)
            r.lack:SetJustifyH("LEFT"); r.lack:SetText("Missing: " .. table.concat(short, ", "))
            r.lack:Show()
            r:SetHeight(52 + math.max(14, math.ceil((r.lack.GetStringHeight and tonumber(r.lack:GetStringHeight())) or 14)))
        end
        -- under it, each part of this step I can make right now, with its own Craft button
        local y, shown = r:GetHeight() or 52, 0
        for _, need in ipairs(st.r.r or {}) do
            local bags = (GetItemCount and GetItemCount(need[1])) or 0
            local want = need[2] * math.max(1, math.ceil((st.expected or 1) - 1e-9))
            local part = SU.Part(need[1], it.plan.prof, want - bags)
            if part then
                shown = shown + 1
                if not rawget(r, "parts") then r.parts = {} end
                local p = r.parts[shown]
                if not p then p = { text = r:CreateFontString(nil, "OVERLAY"), button = GlassButton(r, "Craft", 74) }; r.parts[shown] = p end
                Fnt(p.text, 11, C.text)
                p.text:ClearAllPoints(); p.text:SetPoint("TOPLEFT", 56, -(y + (shown - 1) * 22 + 3))
                p.text:SetText(string.format("%s: you have %d of %d", Name(need[1]), bags, want))
                p.button:ClearAllPoints(); p.button:SetPoint("TOPRIGHT", -10, -(y + (shown - 1) * 22))
                p.button.label:SetText("Craft " .. part.n)
                p.button:SetScript("OnClick", function() SU.CraftPart(part) end)
                p.text:Show(); p.button:Show()
            end
        end
        if shown > 0 then r:SetHeight(y + shown * 22 + 8) end
    end
end
function STYLE.line(r, it)
    Clear(r); r:SetHeight(24)
    Ground(r, C.card, 0.45)
    Tint(r.stripe, it.colour or C.edge, 1); r.stripe:Show()
    local x = 12
    if it.id then
        r:SetHeight(30)
        local art = RowMedal(r, 24)
        art:SetPoint("LEFT", 10, 0)
        art.show(ItemIcon(it.id), it.colour or C.edge, it.id)
        x = 42
    end
    Fnt(r.title, 12, C.text); r.title:SetPoint("LEFT", x, 0); r.title:SetText(it.text)
    if it.right then Fnt(r.right, 11, it.rightColour or C.muted); r.right:SetPoint("RIGHT", it.part and -86 or -10, 0); r.right:SetText(it.right) end
    if it.click then r.onClick = it.click; r:EnableMouse(true) end
    if it.part then
        if not rawget(r, "make") then r.make = GlassButton(r, "Craft", 74); r.make:SetPoint("RIGHT", -4, 0) end
        r.make.label:SetText("Craft " .. it.part.n)
        r.make:SetScript("OnClick", function() SU.CraftPart(it.part) end)
        r.make:Show()
    end
end

local function Draw(items)
    local y = 0
    for i, it in ipairs(items) do
        local r = win.rows[i]
        if not r then r = NewRow(win.holder); win.rows[i] = r end
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", win.holder, "TOPLEFT", 0, -y)
        STYLE[it.kind](r, it)
        r:Show()
        y = y + (r:GetHeight() or 24) + (it.kind == "step" and 5 or (it.kind == "head" and 2 or 1))
    end
    for i = #items + 1, #win.rows do win.rows[i]:Hide() end
    win.holder:SetHeight(math.max(y + 8, 20))
end

local function PlanItems(p, skill)
    local items = {}
    local function Add(it) items[#items + 1] = it end
    if p.empty then
        Add({ kind = "note", text = string.format("%s is already at %d. Pick a higher goal.", p.prof, p.from), colour = C.text })
        return items
    end
    for _, note in ipairs(p.notes) do Add({ kind = "note", text = note, colour = C.red }) end
    if p.guess then Add({ kind = "note", text = "Some prices are guesses. Scan the auction house, or install Auctionator or TradeSkillMaster, for real ones.", colour = C.amber }) end
    Add({ kind = "head", text = "Steps", right = string.format("usually about %d crafts, materials for %d (9 in 10 enough)", math.ceil((p.expected or 0) - 1e-9), p.safe or 0) })
    local now = SU.StepAt(p, skill)
    for i, st in ipairs(p.steps) do
        Add({ kind = "step", st = st, plan = p, index = i, done = skill >= st.to, now = (st == now) })
    end
    if p.extraLearn and #p.extraLearn > 0 then
        Add({ kind = "head", text = "Also learn, to make parts yourself" })
        for _, e in ipairs(p.extraLearn) do
            Add({ kind = "line", id = e.r.i, text = e.r.n, right = (e.estimated and "about " or "") .. SU.Money(e.fee), rightColour = C.gold, colour = C.teal })
        end
    end
    local makes = {}
    for id, n in pairs(p.makes or {}) do makes[#makes + 1] = { id = id, n = n } end
    table.sort(makes, function(a, b) return Name(a.id) < Name(b.id) end)
    if #makes > 0 then
        Add({ kind = "head", text = "Make along the way" })
        for _, m in ipairs(makes) do Add({ kind = "line", id = m.id, text = Name(m.id), right = "x " .. m.n, colour = C.teal, part = SU.Part(m.id, p.prof, m.n - ((GetItemCount and GetItemCount(m.id)) or 0)) }) end
    end
    local list = {}
    for id, n in pairs(p.mats) do list[#list + 1] = { id = id, n = n, need = p.need[id] or 0 } end
    table.sort(list, function(a, b) return Name(a.id) < Name(b.id) end)
    Add({ kind = "head", text = "Materials", right = string.format("%d kinds", #list) })
    for _, m in ipairs(list) do
        local have = (GetItemCount and GetItemCount(m.id, true)) or 0
        local colour, right
        if m.need == 0 then colour, right = C.green, string.format("%d needed - you have them", m.n)
        elseif have > 0 then colour, right = C.amber, string.format("%d needed - have %d, buy %d", m.n, have, m.need)
        else colour, right = C.red, string.format("%d needed - buy %d", m.n, m.need) end
        Add({ kind = "line", id = m.id, text = Name(m.id), right = right, rightColour = colour, colour = colour, part = SU.Part(m.id, p.prof, m.need) })
    end
    return items
end

-- every recipe of a profession, grouped as the game groups them. A group opens on a click, and so does a recipe.
local Show
local function BrowseItems(prof, rank)
    local items, cats, names, known = {}, {}, {}, 0
    local ctx = Context()
    local all = SU.Data().recipes[prof] or {}
    for _, r in ipairs(all) do
        local cat = r.cat or "Other"
        if not cats[cat] then cats[cat] = { known = 0 }; names[#names + 1] = cat end
        table.insert(cats[cat], r)
        if ctx.known(r.s) then known = known + 1; cats[cat].known = cats[cat].known + 1 end
    end
    table.sort(names)
    for _, cat in ipairs(names) do
        local list, key = cats[cat], prof .. "|" .. cat
        local open = openCats[key]
        items[#items + 1] = { kind = "line", text = (open and "-  " or "+  ") .. cat, colour = C.teal,
            right = list.known > 0 and string.format("%d recipes, you know %d", #list, list.known) or string.format("%d recipes", #list),
            click = function() openCats[key] = not open; Show() end }
        if open then
            table.sort(list, function(a, b) if (a.req or 1) ~= (b.req or 1) then return (a.req or 1) < (b.req or 1) end return a.n < b.n end)
            for _, r in ipairs(list) do
                local req, right, colour = r.req or 1
                if ctx.known(r.s) then right, colour = "you know it", C.green
                else
                    right = string.format("skill %d, %s", req, r.ri and "from a recipe" or (r.start and "from the start" or "trainer"))
                    colour = (rank and rank >= req) and C.amber or C.muted
                end
                items[#items + 1] = { kind = "line", text = "      " .. r.n, right = right, rightColour = colour, colour = colour,
                    click = function() picked = (picked ~= r.s) and r.s or nil; Show() end }
                if picked == r.s then
                    local words = { string.format("Skill: orange %d, yellow %d, green %d, grey %d", req, r.y or 0, r.g or 0, r.gr or 0) }
                    for _, l in ipairs(HowLearned(r, prof)) do words[#words + 1] = l end
                    local mats = {}
                    for _, re in ipairs(r.r or {}) do mats[#mats + 1] = string.format("%d x %s (you have %d)", re[2], Name(re[1]), (GetItemCount and GetItemCount(re[1], true)) or 0) end
                    if #mats > 0 then words[#words + 1] = "Needs: " .. table.concat(mats, ", ") end
                    items[#items + 1] = { kind = "note", text = table.concat(words, "\n"), colour = C.muted, indent = 36 }
                end
            end
        end
    end
    return items, #all, known
end
SU.BrowseItems = BrowseItems
function SU.BrowseOpen(prof, cat, spell) openCats[prof .. "|" .. cat] = true; picked = spell end

local function RefreshTabs()
    if not (win and win.tabs) then return end
    local mine = MySkills()
    local any = next(mine) ~= nil
    for _, t in ipairs(win.tabs) do
        local on = (t.prof == chosenProf) and not (query and #query > 0)
        t.light(on, any and not mine[t.prof])
    end
end

function Show()
    if not win then return end
    if win.browseChip then win.browseChip.label:SetText(browsing and "Back to the plan" or "All recipes") end
    local searching = query and #query > 0
    if searching then
        results = SU.Search(query, 8)
        for _, r in ipairs(win.rows) do r:Hide() end
        for _, s in ipairs(win.stats) do s.frame:Hide() end
        win.text:Show()
        win.text:SetText(table.concat(SearchWords(), "\n"))
        win.holder:SetHeight(math.max((win.text:GetStringHeight() or 400) + 10, 100))
        RefreshTabs()
        return
    end
    win.text:Hide()
    for _, s in ipairs(win.stats) do s.frame:Show() end
    if not chosenProf then
        for _, s in ipairs(win.stats) do s.value:SetText("-") end
        Draw({ { kind = "note", text = "Pick a profession above.", colour = C.muted } })
        RefreshTabs()
        return
    end
    local skills = MySkills()
    local mine = skills[chosenProf]
    local skill = mine and mine.rank or 1
    if win.stats[1].art then win.stats[1].art.icon:SetTexture("Interface\\Icons\\" .. (PROF_ICON[chosenProf] or "INV_Misc_Book_09")) end
    if win.progress then win.progress(0) end
    local labels = browsing and { "Your skill", "Recipes", "You know" } or { "Skill", "Whole plan", "Still to pay" }
    for i, s in ipairs(win.stats) do if s.cap then s.cap:SetText(labels[i]) end end
    if browsing then
        local items, total, known = BrowseItems(chosenProf, mine and mine.rank)
        win.stats[1].value:SetText(mine and tostring(mine.rank) or "none")
        win.stats[2].value:SetText(tostring(total)); win.stats[3].value:SetText(tostring(known))
        Draw(items)
        RefreshTabs()
        return
    end
    local ctx = Context()
    ctx.skill, ctx.target, ctx.max = skill, goal or SU.RankCap(skill), mine and mine.max or nil
    local why
    plan, why = SU.Plan(chosenProf, ctx)
    if not plan then Draw({ { kind = "note", text = tostring(why), colour = C.red } }); RefreshTabs(); return end
    win.goalBox:SetText(tostring(plan.to or ""))
    for _, chip in ipairs(win.goalChips) do chip.light(plan.to == chip.value) end
    if plan.empty then
        win.stats[1].value:SetText(tostring(plan.from)); win.stats[2].value:SetText("-"); win.stats[3].value:SetText("-")
    else
        win.stats[1].value:SetText(string.format("%d to %d", plan.from, plan.to))
        if win.progress and plan.to > 0 then win.progress(skill / plan.to) end
        win.stats[2].value:SetText(SU.Money(plan.total + plan.fees))
        win.stats[3].value:SetText(SU.Money(plan.toBuy + plan.fees))
    end
    Draw(PlanItems(plan, skill))
    RefreshTabs()
end

local function PickProfession(name, target)
    query = nil
    if win and win.findBox then win.findBox:SetText(""); if win.findHint then win.findHint:Show() end end
    chosenProf = name
    goal = tonumber(target)
    Show()
end

--------------------------------------------------------------------------------
-- The shopping list
--------------------------------------------------------------------------------
local function ShoppingList()
    local out = {}
    if not plan then return out end
    local ctx = Context()
    for id, n in pairs(plan.need) do
        if n > 0 then
            local name = Name(id)
            local vendor = ctx.vendor(id)
            out[#out + 1] = { id = id, n = n, name = name, vendor = vendor }
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

local function SayList()
    local list = ShoppingList()
    if #list == 0 then Print("Nothing to buy, or no plan yet: " .. CMD .. " <profession>"); return end
    Print("Shopping list for " .. plan.prof .. ":")
    for _, m in ipairs(list) do Print(string.format("  %d x %s%s", m.n, m.name, m.vendor and "  (a vendor sells it)" or "")) end
end

local function SendToAuctionator()
    local a = type(Auctionator) == "table" and Auctionator.API and Auctionator.API.v1
    if not (type(a) == "table" and a.CreateShoppingList) then Print("Auctionator is not installed, so I cannot send it a list. " .. CMD .. " list says it in chat."); return end
    local terms = {}
    for _, m in ipairs(ShoppingList()) do
        if not m.vendor and m.name then terms[#terms + 1] = '"' .. m.name .. '"' end
    end
    if #terms == 0 then Print("Nothing to buy at the auction house."); return end
    local ok = pcall(a.CreateShoppingList, CALLER, "Skill-Up " .. (plan and plan.prof or ""), terms)
    Print(ok and ("Sent " .. #terms .. " items to a new Auctionator shopping list.") or "Auctionator would not take the list.")
end

--------------------------------------------------------------------------------
-- The window
--------------------------------------------------------------------------------
-- a button that looks like one: quiet (a faint box), chosen (gold) or primary (gold, filled)
local function Chip(parent, text, w, primary, fn)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, 24)
    b:SetFrameLevel((parent:GetFrameLevel() or 1) + 8)
    b:EnableMouse(true)
    if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp") end
    b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetAllPoints()
    b.label = Fnt(b:CreateFontString(nil, "OVERLAY"), 12, C.text)
    b.label:SetPoint("CENTER")
    b.label:SetText(text)
    local on, hover = false, false
    Round(b, 11)
    local function Paint()
        local gold = primary or on
        local c, a = { 1, 1, 1 }, hover and 0.16 or 0.07
        if gold then c, a = C.gold, hover and 1 or 0.92 end
        if b.roundKit then
            b:SetBackdropColor(c[1], c[2], c[3], a)
            local e = gold and C.gold or C.teal
            b:SetBackdropBorderColor(e[1], e[2], e[3], (gold or hover) and 0.9 or 0.45)
        else
            Tint(b.bg, c, a)
        end
        local t = gold and C.goldDark or C.text
        b.label:SetTextColor(t[1], t[2], t[3])
    end
    function b.light(state) on = state and true or false; Paint() end
    b:SetScript("OnEnter", function() hover = true; Paint() end)
    b:SetScript("OnLeave", function() hover = false; Paint() end)
    if fn then b:SetScript("OnClick", fn) end
    Paint()
    return b
end

-- a text box in the window's own look, with a hint that shows while it is empty
local function Field(parent, w, hint, numeric)
    local box = CreateFrame("Frame", nil, parent)
    box:SetSize(w, 24)
    box:SetFrameLevel((parent:GetFrameLevel() or 1) + 8)
    Round(box, 11)
    if box.roundKit then
        box:SetBackdropColor(0.02, 0.03, 0.06, 0.9)
        box:SetBackdropBorderColor(C.teal[1], C.teal[2], C.teal[3], 0.5)
    else
        local bg = box:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); Tint(bg, { 0.02, 0.03, 0.06 }, 0.9)
    end
    local eb = CreateFrame("EditBox", nil, box)
    eb:SetPoint("TOPLEFT", 7, -3); eb:SetPoint("BOTTOMRIGHT", -7, 3)
    eb:SetAutoFocus(false)
    eb:SetFont(fontPath or "Fonts\\FRIZQT__.TTF", 12, "")
    eb:SetTextColor(C.text[1], C.text[2], C.text[3])
    if numeric then eb:SetNumeric(true); eb:SetMaxLetters(3) else eb:SetMaxLetters(40) end
    local h = Fnt(box:CreateFontString(nil, "OVERLAY"), 11, C.muted)
    h:SetPoint("LEFT", 8, 0); h:SetText(hint or "")
    eb:SetScript("OnEditFocusGained", function() h:Hide() end)
    eb:SetScript("OnEditFocusLost", function(self) if (self:GetText() or "") == "" then h:Show() end end)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    return box, eb, h
end

-- the drawn tools in the header are the profession buttons: centres in the picture (1024 wide, shown 578 wide)
local TABS = {
    { "Alchemy", "Alchemy", 325 }, { "Smithing", "Blacksmithing", 413 }, { "Cooking", "Cooking", 501 }, { "Enchant", "Enchanting", 589 },
    { "Engineer", "Engineering", 677 }, { "First Aid", "First Aid", 765 }, { "Leather", "Leatherworking", 853 }, { "Tailoring", "Tailoring", 941 },
}

local function Build()
    local f = CreateFrame("Frame", ADDON .. "_SkillUp", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(580, 620)
    f:SetPoint("CENTER", 0, 20)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) if not rawget(self, "docked") then self:StartMoving() end end)     -- not out of the profession window
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    if addon.Look then addon.Look.Backdrop(f, 0.97) end
    f.rows, f.stats, f.goalChips, f.tabs = {}, {}, {}, {}
    -- the drawn artwork: warm and cool light in the body, a workbench of tools along the top
    local glow = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    glow:SetPoint("TOPLEFT", 1, -60); glow:SetPoint("BOTTOMRIGHT", -1, 1)
    glow:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\media\\skillup_glow")
    local banner = f:CreateTexture(nil, "BACKGROUND", nil, 2)
    banner:SetPoint("TOPLEFT", 1, -1); banner:SetPoint("TOPRIGHT", -1, -1)
    banner:SetHeight(578 / 8)
    banner:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\media\\skillup_header")
    local title = Fnt(f:CreateFontString(nil, "OVERLAY"), ADDON == "BoxerUI" and 15 or 17, C.gold, "OUTLINE")
    title:SetPoint("TOPLEFT", ADDON == "BoxerUI" and 32 or 16, -14)     -- BoxerUI's dog peeks over that corner
    title:SetText("Skill-Up Planner")
    local close = LookClose(CreateFrame("Button", nil, f, "UIPanelCloseButton"))
    close:SetPoint("TOPRIGHT", -2, -2)
    close:SetFrameLevel(f:GetFrameLevel() + 12)

    -- the tools are the profession buttons
    for _, t in ipairs(TABS) do
        local label, prof, cx = t[1], t[2], t[3]
        local b = CreateFrame("Button", nil, f)
        b:SetSize(54, 62)
        b:SetPoint("TOP", f, "TOPLEFT", 1 + cx * 578 / 1024, -3)
        b:SetFrameLevel(f:GetFrameLevel() + 8)
        b:EnableMouse(true)
        if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp") end
        b.prof = prof
        Round(b, 12)
        local box
        if not b.roundKit then box = b:CreateTexture(nil, "BACKGROUND"); box:SetAllPoints() end
        local line = b:CreateTexture(nil, "OVERLAY")
        line:SetPoint("BOTTOM", 0, 1); line:SetSize(44, 3); Tint(line, C.gold, 1); line:Hide()
        local fs = Fnt(b:CreateFontString(nil, "OVERLAY"), 9, { 0.95, 0.9, 0.7 })
        fs:SetPoint("BOTTOM", 0, 6); fs:SetWidth(54); fs:SetWordWrap(false); fs:SetJustifyH("CENTER"); fs:SetText(label)
        local chosen, off, hover = false, false, false
        local function Paint()
            local tint = hover and { 1, 1, 1 } or C.gold
            local a = chosen and 0.20 or (hover and 0.10 or 0)
            if off and not chosen and not hover then tint, a = { 0.03, 0.04, 0.09 }, 0.55 end     -- not one of yours: dimmed
            if b.roundKit then
                b:SetBackdropColor(tint[1], tint[2], tint[3], a)
                b:SetBackdropBorderColor(C.gold[1], C.gold[2], C.gold[3], chosen and 0.8 or 0)
            else
                Tint(box, tint, a)
            end
            line:SetShown(chosen)
            local c = chosen and C.gold or (off and C.muted or { 0.95, 0.9, 0.7 })
            fs:SetTextColor(c[1], c[2], c[3])
        end
        function b.light(isChosen, isOff) chosen = isChosen and true or false; off = isOff and true or false; Paint() end
        b:SetScript("OnEnter", function(self)
            hover = true; Paint()
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
                GameTooltip:AddLine(prof, 1, 0.82, 0.2)
                local mine = MySkills()[prof]
                GameTooltip:AddLine(mine and string.format("Your skill: %d of %d", mine.rank, mine.max) or "You do not have this profession. A plan starts from skill 1.", 0.9, 0.9, 0.9, true)
                GameTooltip:Show()
            end
        end)
        b:SetScript("OnLeave", function() hover = false; Paint(); if GameTooltip then GameTooltip:Hide() end end)
        b:SetScript("OnClick", function() PickProfession(prof) end)
        f.tabs[#f.tabs + 1] = b
    end

    -- the goal: four common ones and any number
    local goalLabel = Fnt(f:CreateFontString(nil, "OVERLAY"), 11, C.muted)
    goalLabel:SetPoint("TOPLEFT", 18, -92)
    goalLabel:SetText("Skill goal")
    local x = 82
    for _, g in ipairs({ 75, 150, 225, 300 }) do
        local chip = Chip(f, tostring(g), 44, false, function() goal = g; Show() end)
        chip:SetPoint("TOPLEFT", f, "TOPLEFT", x, -86)
        chip.value = g
        f.goalChips[#f.goalChips + 1] = chip
        x = x + 50
    end
    local gbox, geb = Field(f, 46, "", true)
    gbox:SetPoint("TOPLEFT", f, "TOPLEFT", x + 4, -86)
    geb:SetScript("OnEnterPressed", function(self) goal = tonumber(self:GetText()); self:ClearFocus(); Show() end)
    f.goalBox = geb

    local sbox, seb, shint = Field(f, 176, "Find a recipe")
    sbox:SetPoint("TOPRIGHT", f, "TOPRIGHT", -18, -86)
    seb:SetScript("OnTextChanged", function(self, user)
        if not user then return end
        query = self:GetText()
        if query == "" then query = nil end
        Show()
    end)
    seb:SetScript("OnEscapePressed", function(self) self:SetText(""); query = nil; self:ClearFocus(); Show() end)
    f.findBox, f.findHint = seb, shint

    -- three numbers
    local LABELS = { "Skill", "Whole plan", "Still to pay" }
    for i, label in ipairs(LABELS) do
        local card = CreateFrame("Frame", nil, f)
        card:SetSize(168, 44)
        card:SetPoint("TOPLEFT", f, "TOPLEFT", 18 + (i - 1) * 176, -122)
        Round(card, 11)
        local accent = i == 3 and C.gold or C.teal
        if card.roundKit then
            card:SetBackdropColor(C.card[1], C.card[2], C.card[3], 0.9)
            card:SetBackdropBorderColor(accent[1], accent[2], accent[3], 0.75)
        else
            local bg = card:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); Tint(bg, C.card, 0.9)
        end
        local value = Fnt(card:CreateFontString(nil, "OVERLAY"), 16, i == 3 and C.gold or C.text, "OUTLINE")
        value:SetPoint("TOPLEFT", 44, -8)
        local art = Medal(card, 28)
        art:SetPoint("LEFT", 9, 0)
        art.show("Interface\\Icons\\" .. ({ "INV_Misc_Book_09", "INV_Misc_Coin_01", "INV_Misc_Bag_08" })[i], i == 3 and C.gold or C.teal)
        local cap = Fnt(card:CreateFontString(nil, "OVERLAY"), 10, C.muted)
        cap:SetPoint("BOTTOMLEFT", 44, 8); cap:SetText(label)
        f.stats[i] = { frame = card, value = value, cap = cap, art = art }
        if i == 1 then
            local track = card:CreateTexture(nil, "ARTWORK"); track:SetPoint("BOTTOMLEFT", 44, 4); track:SetSize(112, 3); Tint(track, C.edge, 0.6)
            local fill = card:CreateTexture(nil, "OVERLAY"); fill:SetPoint("BOTTOMLEFT", 44, 4); fill:SetSize(1, 3); Tint(fill, C.teal, 1)
            function f.progress(part)
                part = math.max(0, math.min(1, tonumber(part) or 0))
                track:SetShown(part > 0); fill:SetShown(part > 0); fill:SetWidth(math.max(1, 112 * part))
            end
        end
    end

    local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 18, -176)
    scroll:SetPoint("BOTTOMRIGHT", -34, 52)
    f.holder = CreateFrame("Frame", nil, scroll)
    f.holder:SetSize(ROW_W, 400)
    scroll:SetScrollChild(f.holder)
    f.text = Fnt(f.holder:CreateFontString(nil, "OVERLAY"), 12, C.text)
    f.text:SetPoint("TOPLEFT", 0, 0)
    f.text:SetWidth(ROW_W)
    f.text:SetJustifyH("LEFT"); f.text:SetJustifyV("TOP")
    f.text:Hide()

    local list = Chip(f, "Say the list", 110, false, SayList)
    list:SetPoint("BOTTOMLEFT", 18, 16)
    local send = Chip(f, "Send to Auctionator", 170, true, SendToAuctionator)
    send:SetPoint("LEFT", list, "RIGHT", 10, 0)
    f.browseChip = Chip(f, "All recipes", 130, false, function()
        browsing = not browsing
        query = nil; f.findBox:SetText(""); f.findHint:Show()
        Show()
    end)
    f.browseChip:SetPoint("BOTTOMRIGHT", -18, 16)

    f:RegisterEvent("SKILL_LINES_CHANGED")
    f:RegisterEvent("BAG_UPDATE_DELAYED")
    f:RegisterEvent("TRAINER_UPDATE")
    local pending
    f:SetScript("OnEvent", function(self, event)
        if event == "TRAINER_UPDATE" then ReadTrainer() end
        if not self:IsShown() or pending then return end
        pending = true
        if C_Timer and C_Timer.After then C_Timer.After(0.5, function() pending = false; Show() end) else pending = false; Show() end
    end)
    if UISpecialFrames then table.insert(UISpecialFrames, ADDON .. "_SkillUp") end
    f:Hide()
    return f
end

local function Professions()
    local mine = MySkills()
    local out = {}
    for _, name in ipairs(SU.Professions()) do if mine[name] then out[#out + 1] = name end end
    -- none found (or the game would not say): offer all eight, planned from skill 1
    if #out == 0 then for _, name in ipairs(SU.Professions()) do out[#out + 1] = name end end
    return out, mine
end

local function Toggle(profession, target)
    win = win or Build()
    if profession then
        win:Show()
        PickProfession(profession, target)
        return
    end
    if win:IsShown() then win:Hide(); return end
    win:Show()
    if not chosenProf then chosenProf = Professions()[1] end
    PickProfession(chosenProf, goal)
end

local function Match(word)
    word = (word or ""):lower()
    if word == "" then return nil end
    for _, name in ipairs(SU.Professions()) do
        if name:lower():sub(1, #word) == word then return name end
    end
end

local function Where(n)
    local hit = results and results[tonumber(n) or 1]
    if not hit then Print("Search for a recipe first: " .. CMD .. " find <name>"); return end
    local r = hit.r
    if not r.ri then Print(r.start and "Everyone with this profession has it from the start." or "A trainer teaches it. Any trainer of that profession will do.") return end
    local QDB = Questie()
    local find = addon.CraftNearestSource
    local src = QDB and find and find(QDB, r.ri) or nil
    if not src and addon.RecipeSeen then
        local seen = addon.RecipeSeen(r.ri)
        local v = seen.vendors[1] or seen.quests[1]
        if v and v.map and v.zx then
            addon:AddWaypointZone(v.map, v.zx, v.zy, string.format("Get %s: %s", SU.ItemName(r.ri), v.name or v.giver or "seen"))
            return
        end
    end
    if not src then Print("I do not know a place for " .. SU.ItemName(r.ri) .. " yet. Visit vendors and read quest offers and I will remember.") return end
    local s = src.spawn
    addon:AddWaypointZone(s.uiMapId, s.zx, s.zy, string.format("Get %s: %s", SU.ItemName(r.ri), src.name or src.kind))
    Print(string.format("Arrow set: %s (%s).", src.name or src.kind, src.kind))
end

local prev = addon.HandleExtraCommand
function addon:HandleExtraCommand(cmd, rest)
    local word = (cmd or ""):lower()
    if word == "skillup" or word == "skill" then
        local arg = ((rest or ""):lower():gsub("^%s+", ""):gsub("%s+$", ""))
        if arg == "list" then SayList(); return true end
        local where = arg:match("^where%s*(%d*)$")
        if where then Where(where); return true end
        local looking = arg:match("^find%s+(.+)$")
        if looking then
            Toggle(); if win and not win:IsShown() then win:Show() end
            query = looking
            if win then win.findBox:SetText(looking) end
            Show()
            return true
        end
        local name = arg:match("^(%a[%a ]-)%s*%d*$")
        local target = arg:match("(%d+)%s*$")
        local prof = Match(name)
        if arg == "" then Toggle() elseif prof then Toggle(prof, target)
        else Print("Which profession? " .. table.concat(SU.Professions(), ", ")) end
        return true
    end
    if prev then return prev(self, cmd, rest) end
end

local events = CreateFrame("Frame")
events:RegisterEvent("TRAINER_SHOW")
events:RegisterEvent("TRAINER_UPDATE")
events:SetScript("OnEvent", function() pcall(ReadTrainer) end)

addon.SkillUpToggle = Toggle

-- a button on the game's crafting window: opens the planner on the profession you are looking at
local function OpenProfession()
    local info = C_TradeSkillUI and C_TradeSkillUI.GetBaseProfessionInfo and C_TradeSkillUI.GetBaseProfessionInfo()
    local prof = Match(info and info.professionName)
    if not prof and GetTradeSkillLine then prof = Match((GetTradeSkillLine())) end
    if not prof and GetCraftDisplaySkillLine then prof = Match((GetCraftDisplaySkillLine())) end
    return prof
end

local craftButtons = {}

-- opened from the profession window's tab, the planner is one of its pages: it takes the window's size (scaled to its
-- width, the list getting the height that is left), so it is one panel and not a panel on a black square. The window
-- stays open underneath, which the game needs for Craft.
local cover
local function Covering() return cover ~= nil and cover:IsShown() end
local function Fit(f)
    local w, h = f.GetWidth and tonumber(f:GetWidth()), f.GetHeight and tonumber(f:GetHeight())
    local theirs = f.GetEffectiveScale and tonumber(f:GetEffectiveScale())
    local ours = UIParent and UIParent.GetEffectiveScale and tonumber(UIParent:GetEffectiveScale())
    if not (w and h and w > 0 and h > 0) then return end
    local ratio = (theirs and ours and ours > 0) and theirs / ours or 1
    local scale = math.max(0.8, math.min(1.4, (w + 4) * ratio / 580))
    win:SetScale(scale)
    win:SetSize(580, math.max(460, (h + 4) * ratio / scale))
end
local function Uncover()
    if not Covering() then return end
    cover:Hide()
    win.docked = nil
    win:SetScale(1); win:SetSize(580, 620)
    win:ClearAllPoints(); win:SetPoint("CENTER")
end
local function CoverWindow(f)
    if not (win and win:IsShown() and f and f.IsShown and f:IsShown()) then return end
    if not cover then
        cover = CreateFrame("Frame", nil, win)
        cover:EnableMouse(true)          -- clicks must not reach the window underneath
        Round(cover, 14)     -- the same shape as the planner, so no corners stick out
        if cover.roundKit then
            cover:SetBackdropColor(0.03, 0.04, 0.08, 1)
        else
            local back = cover:CreateTexture(nil, "BACKGROUND")
            back:SetAllPoints(); back:SetColorTexture(0.03, 0.04, 0.08, 1)
        end
        win:HookScript("OnHide", Uncover)
        f:HookScript("OnHide", function() if Covering() then win:Hide() end end)
    end
    win.docked = true
    Fit(f)
    win:ClearAllPoints(); win:SetPoint("CENTER", f, "CENTER", 0, 0)
    win:SetFrameLevel(math.max(win:GetFrameLevel() or 1, (f:GetFrameLevel() or 1) + 100))
    cover:ClearAllPoints()
    cover:SetPoint("TOPLEFT", f, "TOPLEFT", -2, 2); cover:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 2, -2)
    cover:SetFrameLevel(math.max(0, win:GetFrameLevel() - 1))
    cover:Show()
end
SU.CoverWindow = CoverWindow

local function Clicked(f)
    Toggle(OpenProfession())
    if win and win:IsShown() then
        if f then CoverWindow(f) end
        if win.Raise then win:Raise() end
    end
end

-- the profession window has a column of picture tabs down its right side: ours is one more, under the last one showing
local SIDE_TABS = { "ProfessionsOverviewTab", "Professions1Tab", "Professions2Tab", "Professions3Tab", "Professions4Tab",
    "Professions5Tab", "Professions6Tab", "Professions7Tab" }
local function PlaceTab(f, b)
    local last
    for _, key in ipairs(SIDE_TABS) do
        local tab = f[key]
        if tab and tab.IsShown and tab:IsShown() then last = tab end
    end
    if not last then return end
    b:ClearAllPoints()
    b:SetPoint("TOP", last.Icon or last, "BOTTOM", 0, -7)
end

local function SideTab(f)
    local b = GlassButton(f, "", 46)
    b:SetHeight(46)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 3, -3); icon:SetPoint("BOTTOMRIGHT", -3, 3)
    icon:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\media\\skillup_bench")
    b.icon = icon
    b:HookScript("OnEnter", function()
        if not GameTooltip then return end
        GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
        GameTooltip:SetText(ADDON == "ForeverLazy" and "Skill-Up planner" or "Skillbench")
        GameTooltip:AddLine("Plan this profession: what to make, and until what skill.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    local function Place() PlaceTab(f, b) end
    f:HookScript("OnShow", function() Place(); if C_Timer and C_Timer.After then C_Timer.After(0.1, Place) end end)
    b.place = Place
    -- picking one of the game's own tabs goes back to the window
    for _, key in ipairs(SIDE_TABS) do
        local tab = f[key]
        if tab and tab.HookScript then tab:HookScript("OnMouseUp", function() if Covering() then win:Hide() end end) end
    end
    Place()
    return b
end
local function AddCraftButtons()
    for _, name in ipairs({ "ProfessionsFrame", "TradeSkillFrame", "CraftFrame" }) do
        local f = _G[name]
        if f and not craftButtons[name] then
            local b
            if f.ProfessionsOverviewTab then
                b = SideTab(f)
            else          -- the older crafting windows have no side tabs: a button on the title bar
                b = GlassButton(f, ADDON == "ForeverLazy" and "Skill-Up" or "Skillbench", 90)
                b:SetPoint("TOPRIGHT", f, "TOPRIGHT", -60, -2)
                b:SetFrameLevel((f:GetFrameLevel() or 1) + 20)
            end
            local page = f.ProfessionsOverviewTab and f or nil
            b:SetScript("OnClick", function() Clicked(page) end)
            craftButtons[name] = b
        elseif f and craftButtons[name].place then craftButtons[name].place()
        end
    end
end
SU.CraftButtons = craftButtons

local buttonEvents = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "TRADE_SKILL_SHOW", "CRAFT_SHOW" }) do pcall(buttonEvents.RegisterEvent, buttonEvents, e) end
buttonEvents:SetScript("OnEvent", function() pcall(AddCraftButtons) end)
pcall(AddCraftButtons)

do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["SkillUpUI.lua"] = true end end
