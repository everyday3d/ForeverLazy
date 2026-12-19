-- Skill-Up Planner, the planning part: the cheapest way to take a crafting profession from the skill it has to a target.
-- Pure counting, so it runs (and is tested) without the game; SkillUpUI.lua gives it the game's answers and a window.
--   Chance:  a craft is certain while the recipe is orange, then falls in a line to nothing at grey.
--   Cost:    what the materials cost (a vendor's price, or the auction house's, whichever is less), per skill point gained.
--   Route:   for every skill point the recipe with the lowest cost among those that still work well (orange, yellow, early green:
--            a chance of one in two or better). Only when none is left does it take a worse one (one in four, then anything), so it
--            never tells you to make 45 of something that has gone green or grey on you. The cost is counted per skill point, with the one-time price of learning a recipe counted in:
--            a recipe that costs more to learn than it saves is left out.
--   Crafts:  two numbers for each step, as OneForAll's helper has them: `expected` (the crafts it takes on average) and `safe` (with a
--            buffer for bad luck, so the whole climb is enough in 9 of 10 tries: the sum of the lucky and unlucky crafts is nearly a bell,
--            the buffer shared out by how much each step can vary, and an orange step, where every craft works, gets none).
--            Materials are worked out for `safe`; `crafts` is the same number as `safe`.
local _, ns = ...
local SU = {}
ns.SkillUp = SU

local Z90 = 1.2816          -- one-sided 90 %
local TRAINER_RANKS = { 75, 150, 225, 300 }

function SU.Data() return ns.skillData end
function SU.Professions()
    local out = {}
    for name in pairs(SU.Data() and SU.Data().recipes or {}) do out[#out + 1] = name end
    table.sort(out)
    return out
end

-- how good a craft is at this chance: 1 (one in two or better), 2 (one in four or better), 3 (anything above nothing)
function SU.Tier(chance)
    if chance >= 0.5 then return 1 end
    if chance >= 0.25 then return 2 end
    return 3
end

-- chance of a skill-up from one craft at this skill
function SU.Chance(r, skill)
    local y, gr = r.y or 0, r.gr or 0
    if skill < y then return 1 end
    if skill >= gr then return 0 end
    return (gr - skill) / (gr - y)
end

function SU.Item(id) local d = SU.Data(); return d and d.items and d.items[id] end
function SU.ItemName(id) local it = SU.Item(id); return it and it.n or ("item " .. tostring(id)) end

-- what one of an item costs, and where from: "vendor", "auction", or a "guess" from what a vendor would pay for it
function SU.Unit(id, ctx)
    local it = SU.Item(id)
    local vendor
    if it and (it.b or 0) > 0 and ctx.vendor and ctx.vendor(id) then vendor = it.b / (it.v or 1) end
    local market = ctx.market and ctx.market(id)
    local price, source
    if vendor and market then
        if market < vendor then price, source = market, "auction" else price, source = vendor, "vendor" end
    elseif vendor then price, source = vendor, "vendor"
    elseif market then price, source = market, "auction"
    end
    -- something I can make myself (a bolt of cloth from its cloth) may cost less to make than to buy
    local maker = ctx.producer and ctx.producer(id)
    if maker and ctx.busy and not ctx.busy[id] then
        ctx.busy[id] = true
        local made = SU.CraftCost(maker, ctx) / (maker.c or 1)
        ctx.busy[id] = nil
        if not price or made < price then return made, "craft" end
    end
    if price then return price, source end
    return ((it and it.s) or 0) * 3 + 1, "guess"
end

function SU.CraftCost(r, ctx)
    local total, guessed = 0, false
    for _, re in ipairs(r.r) do
        local unit, source = SU.Unit(re[1], ctx)
        total = total + unit * re[2]
        if source == "guess" then guessed = true end
    end
    return total, guessed
end

-- what learning a recipe costs, when I do not know it yet: the fee seen at a trainer, else a guess by how hard it is
function SU.Fee(r, ctx)
    if ctx.fee then local f = ctx.fee(r); if f then return f, false end end
    local level = r.req or r.y or 1
    return math.max(10, math.floor(level * level * 0.2)), true
end

-- what a vendor asks for the recipe item (a manual), per one
function SU.RecipePrice(r)
    local it = r.ri and SU.Item(r.ri)
    return it and ((it.b or 0) / (it.v or 1)) or 0
end

-- can I craft it at this skill: (yes?, already known?, learned by an item I hold or can buy?, that item is one to buy?)
local function Learnable(r, skill, ctx)
    if ctx.known and ctx.known(r.s) then return true, true end
    if r.start then return true, true end
    if r.lv and ctx.level and ctx.level < r.lv then return false end
    local need = (ctx.req and ctx.req(r)) or r.req or math.max((r.y or 0) - 10, 0)
    if r.ri then
        -- a manual still wants the skill it asks for
        if skill < need then return false end
        -- learned from an item: only when I hold it
        if ctx.have and ctx.have(r.ri) > 0 then return true, false, true end
        -- a manual a vendor sells: buy it, and the recipe is mine (its price counts like a trainer's fee)
        local it = SU.Item(r.ri)
        if it and (it.b or 0) > 0 and ctx.vendor and ctx.vendor(r.ri) then return true, false, true, true end
        return false
    end
    if skill >= need then return true, false end
    return false
end

-- the rank a skill is held at: where the next trainer visit is needed
function SU.RankCap(skill)
    for _, cap in ipairs(TRAINER_RANKS) do if skill < cap then return cap end end
    return TRAINER_RANKS[#TRAINER_RANKS]
end

-- opts: skill (now), target, max (the most this rank allows), plus the context functions known, have, vendor, market, fee, req, level
function SU.Plan(prof, opts)
    local data = SU.Data()
    local list = data and data.recipes and data.recipes[prof]
    if not list then return nil, "I do not know the profession " .. tostring(prof) end
    local from = math.max(1, math.floor(opts.skill or 1))
    local to = math.floor(opts.target or from)
    local plan = { prof = prof, from = from, steps = {}, mats = {}, need = {}, notes = {}, makes = {} }
    opts.busy = {}
    -- what I can make myself on the way (a bolt of cloth from its cloth): what I know, what everyone starts with, what a trainer teaches
    local makers, makerKnown = {}, {}
    for _, r in ipairs(list) do
        if r.i and #r.r > 0 then
            local ok, isKnown = Learnable(r, to, opts)
            if ok then
                local better = not makers[r.i] or (isKnown and not makerKnown[r.i]) or (isKnown == makerKnown[r.i] and (r.c or 1) > (makers[r.i].c or 1))
                if better then makers[r.i], makerKnown[r.i] = r, isKnown or false end
            end
        end
    end
    opts.producer = function(id) return makers[id] end
    if opts.max and to > opts.max then
        to = opts.max
        plan.notes[#plan.notes + 1] = string.format("Your rank stops at %d: train the next rank, then plan again.", opts.max)
    end
    plan.to = to
    if to <= from then plan.empty = true; return plan end

    -- what a craft costs, once per recipe
    local unitCost, guessed = {}, {}
    for _, r in ipairs(list) do unitCost[r], guessed[r] = SU.CraftCost(r, opts) end

    local banned, chosen = {}, {}
    local function Pass()
        chosen = {}
        for k = from, to - 1 do
            local best, bestC, second, bestTier
            for _, r in ipairs(list) do
                if not banned[r] and #r.r > 0 then
                    local ok = Learnable(r, k, opts)
                    local chance = ok and SU.Chance(r, k) or 0
                    if chance > 0 then
                        local tier = SU.Tier(chance)
                        local c = unitCost[r] / (chance * (r.u or 1))
                        if not bestTier or tier < bestTier then best, bestC, second, bestTier = r, c, nil, tier
                        elseif tier == bestTier then
                            if c < bestC then second = bestC; best, bestC = r, c
                            elseif not second or c < second then second = c end
                        end
                    end
                end
            end
            chosen[k] = best and { r = best, c = bestC, alt = second, tier = bestTier } or false
        end
    end
    local fees = {}
    for _ = 1, 30 do
        Pass()
        -- a recipe to learn must save more than it costs to learn
        local saving, count = {}, {}
        for _, pick in pairs(chosen) do
            if pick then
                local _, isKnown = Learnable(pick.r, math.huge, opts)
                if not isKnown then
                    saving[pick.r] = (saving[pick.r] or 0) + ((pick.alt and (pick.alt - pick.c)) or math.huge)
                end
            end
        end
        local dropped
        for r, s in pairs(saving) do
            local fee = SU.Fee(r, opts)
            local _, _, byItem, buy = Learnable(r, math.huge, opts)
            if buy then fee = SU.RecipePrice(r) elseif byItem then fee = 0 end
            fees[r] = fee
            if s < fee then banned[r] = true; dropped = true end
        end
        if not dropped then break end
    end

    -- steps: runs of one recipe
    local k = from
    local means, vars = {}, {}
    while k < to do
        local pick = chosen[k]
        if not pick then
            plan.stuck = k
            plan.to = k
            plan.notes[#plan.notes + 1] = string.format("Nothing I know gives skill-ups from %d. Learn a recipe or get one by item, then plan again.", k)
            break
        end
        local first = k
        local mean, var = 0, 0
        while k < to and chosen[k] and chosen[k].r == pick.r do
            if chosen[k].tier == 3 and not plan.slowAt then
                plan.slowAt = k
                plan.notes[#plan.notes + 1] = string.format("Around skill %d nothing I know gives dependable skill-ups, so those crafts take many tries. A new recipe (or a better rank) would help.", k)
            end
            local chance = SU.Chance(pick.r, k)
            local u = pick.r.u or 1
            mean = mean + 1 / (chance * u)
            var = var + (1 - chance) / (chance * chance * u * u)
            k = k + 1
        end
        local _, isKnown, byItem, buy = Learnable(pick.r, k - 1, opts)
        local fee, estimated = 0, false
        if buy then fee = SU.RecipePrice(pick.r)
        elseif not isKnown and not byItem then fee, estimated = SU.Fee(pick.r, opts) end
        plan.steps[#plan.steps + 1] = { r = pick.r, from = first, to = k, mean = mean, var = var, known = isKnown,
            byItem = byItem and not buy, buyItem = buy and pick.r.ri or nil,
            fee = fee, estimated = estimated, guess = guessed[pick.r] }
    end

    -- the crafts, with the buffer for bad luck shared out by how much each step could vary
    local sumMean, sumVar = 0, 0
    for _, st in ipairs(plan.steps) do sumMean = sumMean + st.mean; sumVar = sumVar + st.var end
    local extra = sumVar > 0 and (Z90 * math.sqrt(sumVar)) or 0
    -- what each step takes, in order: a thing an earlier step made is used before anything is bought or made again
    local stock = {}
    local function Need(id, n, depth)
        if n <= 0 then return end
        local _, source = SU.Unit(id, opts)
        local maker = makers[id]
        if source == "craft" and maker and depth < 6 then
            if stock[id] == nil then stock[id] = (opts.have and opts.have(id)) or 0 end
            local use = math.min(stock[id], n)
            stock[id] = stock[id] - use
            local rest = n - use
            if rest > 0 then
                local crafts = math.ceil(rest / (maker.c or 1))
                plan.makes[id] = (plan.makes[id] or 0) + crafts * (maker.c or 1)
                if not makerKnown[id] then plan.learnToo = plan.learnToo or {}; plan.learnToo[maker] = true end
                stock[id] = stock[id] + crafts * (maker.c or 1) - rest
                for _, re in ipairs(maker.r) do Need(re[1], crafts * re[2], depth + 1) end
            end
            return
        end
        plan.mats[id] = (plan.mats[id] or 0) + n
    end
    for _, st in ipairs(plan.steps) do
        local share = sumVar > 0 and (extra * st.var / sumVar) or 0
        st.expected = st.mean
        st.safe = math.ceil(st.mean + share - 1e-9)
        st.crafts = st.safe
        plan.expected = (plan.expected or 0) + st.mean
        plan.safe = (plan.safe or 0) + st.safe
        for _, re in ipairs(st.r.r) do Need(re[1], st.crafts * re[2], 0) end
        if st.r.i then stock[st.r.i] = (stock[st.r.i] or 0) + st.crafts * (st.r.c or 1) end
    end

    -- what it all costs, and what is left to buy after what I already hold
    local total, toBuy, anyGuess = 0, 0, false
    for id, n in pairs(plan.mats) do
        local unit, source = SU.Unit(id, opts)
        if source == "guess" then anyGuess = true end
        total = total + unit * n
        local missing = math.max(0, n - ((opts.have and opts.have(id)) or 0))
        plan.need[id] = missing
        toBuy = toBuy + unit * missing
    end
    local feeTotal = 0
    plan.extraLearn = {}
    for r in pairs(plan.learnToo or {}) do
        local fee, estimated = SU.Fee(r, opts)
        plan.extraLearn[#plan.extraLearn + 1] = { r = r, fee = fee, estimated = estimated }
        feeTotal = feeTotal + fee
    end
    table.sort(plan.extraLearn, function(a, b) return a.r.s < b.r.s end)
    for _, st in ipairs(plan.steps) do feeTotal = feeTotal + st.fee; st.cost = 0
        for _, re in ipairs(st.r.r) do st.cost = st.cost + st.crafts * re[2] * (SU.Unit(re[1], opts)) end
    end
    plan.total, plan.toBuy, plan.fees, plan.guess = total, toBuy, feeTotal, anyGuess
    return plan
end

-- the step I am on at this skill (nil when the plan is done)
function SU.StepAt(plan, skill)
    for i, st in ipairs(plan.steps) do
        if skill < st.to then return st, i end
    end
end

-- finding a recipe by what it is called (the recipe, the thing it makes, or a material it needs)
function SU.Search(query, limit)
    local q = (query or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local out = {}
    if #q < 2 then return out end
    local data = SU.Data()
    if not (data and data.recipes) then return out end
    for _, prof in ipairs(SU.Professions()) do
        for _, r in ipairs(data.recipes[prof]) do
            local name = (r.n or ""):lower()
            local score
            if name == q then score = 1
            elseif name:sub(1, #q) == q then score = 2
            elseif name:find(q, 1, true) then score = 3
            else
                for _, re in ipairs(r.r) do
                    if SU.ItemName(re[1]):lower():find(q, 1, true) then score = 4; break end
                end
            end
            if score then out[#out + 1] = { prof = prof, r = r, score = score } end
        end
    end
    table.sort(out, function(a, b)
        if a.score ~= b.score then return a.score < b.score end
        if a.r.n ~= b.r.n then return a.r.n < b.r.n end
        return a.prof < b.prof
    end)
    while #out > (limit or 12) do out[#out] = nil end
    return out
end
-- gold, silver, copper as words
function SU.Money(copper)
    copper = math.floor((copper or 0) + 0.5)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    if g > 0 then return string.format("%dg %ds", g, s) end
    if s > 0 then return string.format("%ds %dc", s, c) end
    return string.format("%dc", c)
end
