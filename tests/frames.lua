-- Pillbox UF (no game needed): lua tests/frames.lua
local drivers, watched, made = {}, {}, {}
local inCombat, units = false, {}
local function Thing()
    local t = { shown = true, attrs = {}, scripts = {} }
    return setmetatable(t, { __index = function(_, k)
        if not k:find("^%u") then return nil end
        if k == "CreateTexture" or k == "CreateFontString" or k == "CreateMaskTexture" then return function() return Thing() end end
        if k == "GetStatusBarTexture" then return function() return Thing() end end
        if k == "SetHeight" then return function(self, v) self.height = v end end
        if k == "SetCooldown" then return function(self, a, b) self.cd = { a, b } end end
        if k == "SetAttribute" then return function(self, a, v) self.attrs[a] = v end end
        if k == "SetScript" then return function(self, a, v) self.scripts[a] = v end end
        if k == "SetPoint" then return function(self, ...) self.point = { ... } end end
        if k == "SetText" then return function(self, v) self.text = v end end
        if k == "SetValue" then return function(self, v) self.value = v end end
        if k == "SetAlpha" then return function(self, v) self.alpha = v end end
        if k == "Show" then return function(self) self.shown = true end end
        if k == "Hide" then return function(self) self.shown = false end end
        if k == "SetShown" then return function(self, v) self.shown = v and true or false end end
        if k == "IsShown" or k == "IsVisible" then return function(self) return self.shown end end
        if k == "SetFrameLevel" then return function(self, v) self.frameLevel = v end end
        if k == "GetFrameLevel" then return function(self) return self and self.frameLevel or 1 end end
        if k == "GetChecked" then return function() return true end end
        return function() end
    end })
end
local events
CreateFrame = function(_, name)
    local f = Thing()
    if not events then events = f end
    if name then made[name] = f end
    return f
end
UIParent = Thing()
RegisterStateDriver = function(f, _, rule) drivers[f] = rule end
RegisterUnitWatch = function(f) watched[#watched + 1] = f end
InCombatLockdown = function() return inCombat end
UnitClass = function() return "Priest", "PRIEST" end
UnitName = function(u) return units[u] or u end
UnitHealth = function() return 50 end
UnitHealthMax = function() return 100 end
local auras = {}
C_UnitAuras = { GetAuraDataByIndex = function(u, i) return auras[u] and auras[u][i] end }
SlashCmdList = {}
local ns = {}
assert(loadfile("shared/OptionsKit.lua"))()
for _, file in ipairs({ "Core", "Face", "Raid", "Units", "Kick", "Mana", "Options" }) do
    assert(loadfile("PillboxUF/" .. file .. ".lua"))("PillboxUF", ns)
end
local F = ns.F
local function fire(e, ...) events.scripts.OnEvent(events, e, ...) end

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end

test("raid groups get their own columns, and empty units the places left over", function()
    local group = { [1] = 2, [2] = 1, [3] = 2 }
    local spot = F.Layout(40, group)
    assert(spot[1].g == 1 and spot[1].n == 0 and spot[3].g == 1 and spot[3].n == 1 and spot[2].g == 0)
    local seen = {}
    for i = 1, 40 do
        local key = spot[i].g .. ":" .. spot[i].n
        assert(not seen[key], "two squares in one place " .. key)
        seen[key] = true
    end
end)
test("groups run down or across", function()
    local db = { width = 10, height = 5, spacing = 1 }
    local x, y = F.Offset({ g = 2, n = 3 }, db)
    assert(x == 22 and y == -18)
    db.horizontal = true
    x, y = F.Offset({ g = 2, n = 3 }, db)
    assert(x == 33 and y == -12)
end)
test("a button for every unit, fixed to it", function()
    fire("PLAYER_LOGIN")
    assert(#watched == 48)   -- 45 grid squares, the target, its target and the focus
    assert(made["PillboxUF_raid17"].attrs.unit == "raid17")
    assert(made["PillboxUF_player"].attrs["*type1"] == "target")
    assert(ClickCastFrames[made["PillboxUF_party2"]])
    assert(drivers[made["PillboxUFRaid"]] == "[group:raid] show; hide")
    assert(drivers[made["PillboxUFParty"]]:find("show; hide$"))
end)
test("only debuffs my class can remove count as removable", function()
    auras.party1 = { { icon = 1, dispelName = "Curse" }, { icon = 2, dispelName = "Magic" } }
    local mine, any = F.Debuffs("party1", "PRIEST")
    assert(mine.kind == "Magic" and mine.icon == 2 and any.icon == 1)
    mine = F.Debuffs("party1", "WARRIOR")
    assert(mine == nil)
end)
test("hidden values go to the bar and are never worked on", function()
    local secret = setmetatable({}, { __lt = function() error("compared") end, __add = function() error("added") end })
    issecretvalue = function(v) return v == secret end
    UnitHealth = function() return secret end
    local db = F.DB()
    local face = F.MakeFace(Thing())
    F.Paint(face, F.Read("party1", "PRIEST"), db)
    assert(face.health.value == secret)
    issecretvalue, UnitHealth = nil, function() return 50 end
end)
test("a light red outline on anyone with aggro, unless dead or switched off", function()
    local face, db = F.MakeFace(Thing()), F.DB()
    local d = { name = "A", hp = 1, hpMax = 2, aggro = true }
    F.Paint(face, d, db); assert(face.tint.shown and face.tint[1].shown and face.tint[4].shown)
    d.dead = true; F.Paint(face, d, db); assert(not face.tint.shown)
    d.dead = false; db.aggroTint = false; F.Paint(face, d, db); assert(not face.tint.shown)
    db.aggroTint = true; d.aggro = false; F.Paint(face, d, db); assert(not face.tint.shown)
end)
test("spots step through the statuses both ways", function()
    assert(F.NextStatus("none") == "dispel" and F.NextStatus("dispel", true) == "none")
    assert(F.NextStatus("none", true) == "healer" and F.NextStatus("healer") == "none")
end)
test("preview, and nothing is moved in combat", function()
    F.SetTest(25)
    assert(F.TestCount() == 25 and drivers[made["PillboxUFRaid"]] == "hide")
    inCombat = true
    F.SetTest(0)
    assert(F.TestCount() == 25)
    local before = made["PillboxUF_raid1"].point
    F.Apply()
    assert(made["PillboxUF_raid1"].point == before)
    inCombat = false
    F.SetTest(0)
    assert(drivers[made["PillboxUFRaid"]] == "[group:raid] show; hide")
end)
test("the party and raid frames can be left to the game", function()
    local db = F.DB()
    assert(db.group == true)
    db.group = false
    F.Apply()
    assert(drivers[made["PillboxUFRaid"]] == "hide" and drivers[made["PillboxUFParty"]] == "hide")
    F.SetTest(10)
    assert(F.TestCount() == 0)
    local game = Thing()
    CompactRaidFrameContainer = game
    fire("PLAYER_LOGIN")
    assert(drivers[game] == nil)
    db.group = true
    fire("PLAYER_LOGIN")
    F.Apply()
    assert(drivers[game] == "hide" and drivers[made["PillboxUFRaid"]] == "[group:raid] show; hide")
    CompactRaidFrameContainer = nil
end)
test("the raid mark shows on the target frame, hidden number and all, and goes when cleared", function()
    local secret = setmetatable({}, { __lt = function() error("compared") end, __add = function() error("added") end })
    local mark, asked
    issecretvalue = function(v) return v == secret end
    GetRaidTargetIndex = function(u) if u == "target" then return mark end end
    SetRaidTargetIconTexture = function(_, i) asked = i end
    local target = F.Units.frames.target
    mark = 8; fire("RAID_TARGET_UPDATE")
    assert(target.mark.shown and asked == 8)
    mark = secret; fire("PLAYER_TARGET_CHANGED")
    assert(target.mark.shown and asked == secret)
    mark = nil; fire("RAID_TARGET_UPDATE")
    assert(not target.mark.shown)
    issecretvalue, GetRaidTargetIndex, SetRaidTargetIconTexture = nil, nil, nil
end)
test("heals on the way show on both kinds of frame, hidden amounts and all, unless switched off", function()
    local db = F.DB()
    local secret = setmetatable({}, { __lt = function() error("compared") end, __add = function() error("added") end })
    issecretvalue = function(v) return v == secret end
    UnitGetIncomingHeals = function() return secret end
    local face = F.MakeFace(Thing())
    face.health.heal.shown = false
    F.Paint(face, F.Read("party1", "PRIEST"), db)
    assert(face.health.heal.shown and face.health.heal.value == secret)
    assert(face.health.heal.over.shown and face.health.heal.over.value == secret, "overheal bar gets the same amount")
    local mine = F.Units.frames.player
    fire("UNIT_HEAL_PREDICTION", "player")
    assert(mine.health.heal.value == secret)
    db.heals = false
    F.Paint(face, F.Read("party1", "PRIEST"), db)
    fire("UNIT_HEAL_PREDICTION", "player")
    assert(not face.health.heal.shown and not mine.health.heal.shown)
    assert(not face.health.heal.over.shown and not mine.health.heal.over.shown)
    db.heals = true
    F.Paint(face, { name = "A", hp = 1, hpMax = 2, heals = 1, dead = true }, db)
    assert(not face.health.heal.shown)
    issecretvalue, UnitGetIncomingHeals = nil, nil
end)
test("/pillbox heals says what the game tells me, for half a minute, hidden amounts and all", function()
    local oldTime, oldTimer, oldChat, oldExists = GetTime, C_Timer, DEFAULT_CHAT_FRAME, UnitExists
    local now, said, later = 100, {}, {}
    GetTime = function() return now end
    C_Timer = { After = function(wait, fn) later[#later + 1] = { wait, fn } end }
    DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) said[#said + 1] = m end }
    UnitExists = function() return true end
    local secret = {}
    issecretvalue = function(v) return v == secret end
    UnitGetIncomingHeals = function(u) if u == "player" then return secret end return 0 end
    local function has(text) for _, m in ipairs(said) do if m:find(text, 1, true) then return true end end return false end
    fire("UNIT_HEAL_PREDICTION", "player")
    assert(#said == 0, "quiet until asked")
    SlashCmdList.PILLBOXUF("heals")
    assert(has("heals setting: on") and has("hidden from addons") and has("missing 50"))
    fire("UNIT_HEAL_PREDICTION", "party1")
    fire("UNIT_HEAL_PREDICTION", "nameplate3")
    assert(has("heal notice, party1: 0"))
    later[1][2]()
    assert(has("sent 1 heal notices"), said[#said])
    later = {}
    fire("UNIT_SPELLCAST_START", "player")
    later[1][2]()
    assert(has("mid-cast, target: 0"))
    now = 200
    local count = #said
    fire("UNIT_HEAL_PREDICTION", "player")
    assert(#said == count, "quiet after the half minute")
    GetTime, C_Timer, DEFAULT_CHAT_FRAME, UnitExists = oldTime, oldTimer, oldChat, oldExists
    issecretvalue, UnitGetIncomingHeals = nil, nil
end)
test("/pillbox healtest draws a sample overheal, then puts it back", function()
    local oldTimer, back = C_Timer, nil
    C_Timer = { After = function(_, fn) back = fn end }
    local mine = F.Units.frames.player
    mine.health.heal.shown = false
    SlashCmdList.PILLBOXUF("healtest")
    assert(mine.health.value == 75 and mine.health.heal.shown and mine.health.heal.value == 50)
    back()
    assert(not mine.health.heal.shown)
    C_Timer = oldTimer
end)
test("the heal bar sits above the health bar's backing, and the squares' words above the heal bar", function()
    local face = F.MakeFace(Thing())
    assert(face.health.heal.frameLevel == face.health:GetFrameLevel() + 1, tostring(face.health.heal.frameLevel))
    local mine = F.Units.frames.player
    assert(mine.health.heal.frameLevel == mine.health:GetFrameLevel() + 1)
end)
test("missing class buffs: only what the group can cast, and nothing when the names are hidden", function()
    local present = { PRIEST = true, MAGE = true }
    auras.party1 = { { icon = 1, name = "Power Word: Fortitude" } }
    local out = F.Missing("party1", "PRIEST", present)
    assert(out and #out == 1, "only Intellect is missing")
    assert(F.Missing("party1", "WARRIOR", present) == nil, "a warrior needs no Intellect")
    auras.party1 = {}
    assert(#F.Missing("party1", "PRIEST", present) == 2)
    local secret = {}
    issecretvalue = function(v) return v == secret end
    auras.party1 = { { icon = 1, name = secret } }
    assert(F.Missing("party1", "PRIEST", present) == nil)
    issecretvalue, auras.party1 = nil, nil
    local db, face = F.DB(), F.MakeFace(Thing())
    F.SizeFace(face, { width = 72, height = 42, mana = true })
    local d = { name = "A", hp = 1, hpMax = 2, missing = { "a", "b" } }
    local on = { spots = db.spots, missingBuffs = true }
    F.Paint(face, d, on); assert(face.missing[1].shown and face.missing[2].shown and not face.missing[3].shown)
    on.missingBuffs = false; F.Paint(face, d, on); assert(not face.missing[1].shown)
    on.missingBuffs, d.dead = true, true; F.Paint(face, d, on); assert(not face.missing[1].shown)
end)
test("target cast bar, combo points and the pet frame: off until ticked", function()
    local db = F.DB()
    assert(F.DEFAULTS.targetCast == false and F.DEFAULTS.combo == false and F.DEFAULTS.pet == false and F.DEFAULTS.missingBuffs == false)
    assert(not F.Units.frames.pet)
    local keepExists, keepTime = UnitExists, GetTime
    UnitExists = function() return true end
    GetTime = function() return 10 end
    UnitCastingInfo = function(u) if u == "target" then return "Fireball", nil, nil, 9000, 12000 end end
    GetComboPoints = function() return 3 end
    C_PetInfo = { GetPetHappiness = function() return 3 end }
    F.Apply()
    local tgt = F.Units.frames.target
    fire("UNIT_SPELLCAST_START", "target"); fire("UNIT_COMBO_POINTS", "player")
    assert(not tgt.cast.shown or tgt.cast.name.text ~= "Fireball")
    assert(not tgt.combo[1].shown)
    db.targetCast, db.combo, db.pet = true, true, true
    ComboFrame = Thing()
    F.Apply()
    fire("UNIT_SPELLCAST_START", "target"); fire("UNIT_COMBO_POINTS", "player")
    assert(tgt.cast.shown and tgt.cast.name.text == "Fireball")
    assert(tgt.combo[3].shown and not tgt.combo[4].shown)
    assert(not ComboFrame.shown)
    local pet = F.Units.frames.pet
    assert(pet and pet.attrs.unit == "pet")
    fire("UNIT_PET", "player")
    assert(pet.mood.shown)
    C_PetInfo = { GetPetHappiness = function() return nil end }
    fire("UNIT_HAPPINESS", "pet")
    assert(not pet.mood.shown)
    db.targetCast, db.combo, db.pet = false, false, false
    F.Apply()
    assert(not pet.shown and not tgt.combo[1].shown and not tgt.cast.shown)
    UnitExists, GetTime, UnitCastingInfo, GetComboPoints, C_PetInfo, ComboFrame = keepExists, keepTime, nil, nil, nil, nil
end)
test("a res on the way: off until ticked, only on the dead", function()
    local db = F.DB()
    assert(F.DEFAULTS.resComing == false and F.DEFAULTS.energyTick == false)
    local dead = true
    UnitIsDeadOrGhost = function() return dead end
    UnitHasIncomingResurrection = function() return true end
    local face = F.MakeFace(Thing())
    local mine = F.Units.frames.player
    F.Paint(face, F.Read("party1", "PRIEST"), db)
    fire("INCOMING_RESURRECT_CHANGED", "player")
    assert(face.state.text == "dead" and mine.hpText.text == "dead")
    db.resComing = true
    F.Paint(face, F.Read("party1", "PRIEST"), db)
    fire("INCOMING_RESURRECT_CHANGED", "player")
    assert(face.state.text == "res coming" and face.spot.center.shown and mine.hpText.text == "res coming")
    dead = false
    F.Paint(face, F.Read("party1", "PRIEST"), db)
    assert(face.state.text == "" and not face.spot.center.shown)
    db.resComing = false
    UnitIsDeadOrGhost, UnitHasIncomingResurrection = nil, nil
end)
test("the options open and every command runs", function()
    F.ToggleOptions()
    for _, c in ipairs({ "lock", "lock", "reset", "check", "test 10", "test off", "" }) do SlashCmdList.PILLBOXUF(c) end
    fire("UNIT_AURA", "party1"); fire("GROUP_ROSTER_UPDATE"); fire("PLAYER_REGEN_ENABLED")
    made["PillboxUFAnchor"].scripts.OnUpdate(nil, 1)
end)

test("player frame: portrait, bars and rested reach", function()
    assert(F.RestedReach(40, 30, 100) == 70 and F.RestedReach(90, 30, 100) == 100)
    assert(F.RestedReach(10, 0, 100) == nil and F.RestedReach(10, nil, 100) == nil)
    local portraits = 0
    SetPortraitTexture = function() portraits = portraits + 1 end
    UnitPowerType = function() return 0, "MANA" end
    UnitPower, UnitPowerMax = function() return 30 end, function() return 60 end
    UnitXP, UnitXPMax, UnitLevel, GetMaxPlayerLevel = function() return 5 end, function() return 10 end, function() return 12 end, function() return 60 end
    UnitExists = function() return true end
    fire("PLAYER_LOGIN")
    local p = F.Units.frames.player
    assert(p and p.attrs.unit == "player" and ClickCastFrames[p])
    assert(p.model.shown and not p.flat.shown)
    assert(p.health.value == 50 and p.power.value == 30 and p.xp.value == 5 and p.hpText.text == 50)
    F.DB().player3d = false; F.Apply()
    assert(p.flat.shown and not p.model.shown and portraits > 0)
    -- the experience can ride round the portrait instead of the strip
    F.DB().playerXPRing = true; F.Apply()
    assert(p.xpRing and p.xpRing.shown and not p.xp.shown)
    assert(p.xpRing.shown and not p.xp.shown and p.xpRing.fill.cd)
    F.DB().playerXPRing = false; F.Apply()
    assert(p.xp.shown and not p.xpRing.shown)
    GetMaxPlayerLevel = function() return 12 end
    fire("PLAYER_LEVEL_UP")
    assert(not p.xp.shown and p.power.height == 18)
    F.DB().player = false; F.Apply()
    assert(not p.shown)
    F.DB().player, F.DB().player3d = true, true; F.Apply()
    fire("UNIT_HEALTH", "player"); fire("UNIT_AURA", "player")
end)

test("target and its target come and go with the unit, and stay up while being arranged", function()
    if not F.OptionsOpen() then F.ToggleOptions() end
    local f = F.Units.frames
    assert(f.target.attrs.unit == "target" and f.targettarget.attrs.unit == "targettarget")
    local n = #watched
    F.DB().locked = true; F.Apply()
    assert(#watched >= n + 2)
    F.DB().locked = false; UnitExists = function() return false end; F.Apply()
    assert(f.target.shown and f.target.name.text == "Target" and f.targettarget.name.text == "Target of target")
    F.DB().locked, UnitExists = true, function() return true end
    F.DB().targettarget = false; F.Apply()
    assert(not f.targettarget.shown)
    F.DB().targettarget = true; F.Apply()
    auras.target = { { icon = 7 } }
    fire("PLAYER_TARGET_CHANGED"); fire("UNIT_TARGET", "target"); fire("UNIT_AURA", "target")
    assert(f.target.rows[1][1].shown and not f.target.rows[1][2].shown)
    f.targettarget.scripts.OnUpdate(f.targettarget, 1)
end)

test("levels and colours of a target", function()
    assert(F.LevelText(24) == "24" and F.LevelText(-1) == "??" and F.LevelText(30, "elite") == "30+")
    assert(F.LevelText(-1, "worldboss") == "boss" and F.LevelText(nil) == "")
-- the crest on a frame: elites gold, rares silver, bosses (world bosses, and skull-level elites) red
assert(F.DecoKind("elite", 30) == "elite" and F.DecoKind("rareelite", 30) == "rare" and F.DecoKind("rare", 20) == "rare")
assert(F.DecoKind("worldboss", -1) == "boss" and F.DecoKind("elite", -1) == "boss" and F.DecoKind("normal", 20) == nil and F.DecoKind(nil, nil) == nil)
    UnitIsPlayer, UnitReaction = function() return false end, function() return 2 end
    local r, g = F.UnitColor("target")
    assert(r > g)
    UnitReaction = function() return 5 end
    r, g = F.UnitColor("target")
    assert(g > r)
    UnitIsTapDenied = function() return true end
    r, g = F.UnitColor("target")
    assert(r == g)
    UnitIsTapDenied, UnitIsPlayer, UnitReaction = nil, nil, nil
end)

test("class coloured bars can be switched off, on both kinds of frame", function()
    RAID_CLASS_COLORS = { PRIEST = { r = 1, g = 1, b = 1 } }
    local db = F.DB()
    local face, got = F.MakeFace(Thing()), nil
    face.health.SetStatusBarColor = function(_, r) got = r end
    F.Paint(face, { name = "A", class = "PRIEST", hp = 1, hpMax = 2 }, db); assert(got == 0.75)
    assert(F.UnitColor("player") == 1)
    db.classColor = false
    F.Paint(face, { name = "A", class = "PRIEST", hp = 1, hpMax = 2 }, db); assert(got < 0.3)
    assert(F.UnitColor("player") == 0.35)
    db.classColor, RAID_CLASS_COLORS = true, nil
end)

test("my buffs sit above my frame and my debuffs stack above them, clear of the action bars", function()
    local p = F.Units.frames.player
    assert(p.rows[1][1].ring.point[1] == "BOTTOMLEFT" and p.rows[1][1].ring.point[3] == "TOPLEFT")
    assert(p.rows[2][1].ring.point[1] == "BOTTOMLEFT" and p.rows[2][1].ring.point[3] == "TOPLEFT")
    assert(p.rows[1][1].ring.point[5] == 1 and p.rows[2][1].ring.point[5] > p.rows[1][1].ring.point[5])
    auras.player = { { icon = 3 } }
    F.DB().playerDebuffs = false; F.Apply()
    assert(p.rows[1][1].shown and not p.rows[2][1].shown)
    F.DB().playerDebuffs = true; F.Apply()
    assert(p.rows[2][1].shown)
    auras.player = nil
end)

test("a clock sweep on timed auras, none on lasting ones, and never sums on hidden times", function()
    local p = F.Units.frames.player
    auras.player = { { icon = 1, duration = 30, expirationTime = 100 }, { icon = 2, duration = 0, expirationTime = 0 } }
    fire("UNIT_AURA", "player")
    local one, two = p.rows[1][1].sweep, p.rows[1][2].sweep
    assert(one.shown and one.cd[1] == 70 and one.cd[2] == 30)
    assert(not two.shown)
    local secret = setmetatable({}, { __sub = function() error("subtracted") end })
    issecretvalue = function(v) return v == secret end
    auras.player = { { icon = 1, duration = secret, expirationTime = secret } }
    fire("UNIT_AURA", "player")
    assert(not one.shown)
    issecretvalue, auras.player = nil, nil
end)

test("my buff icons can be right-clicked off, and only mine", function()
    local p = F.Units.frames.player
    local b = p.rows[1][3].cancel
    assert(b.attrs.type2 == "cancelaura" and b.attrs.unit == "player" and b.attrs.index == 3 and b.attrs.filter == "HELPFUL")
    assert(p.rows[2][1].cancel == nil and F.Units.frames.target.rows[2][1].cancel == nil)
    F.DB().playerBuffs = false; F.Apply(); assert(not b.shown)
    F.DB().playerBuffs = true; F.Apply(); assert(b.shown)
end)

test("hovering an icon shows that aura's tooltip, and an empty spot shows nothing", function()
    local asked = {}
    GameTooltip = Thing()
    GameTooltip.SetUnitAura = function(_, unit, i, filter) asked[#asked + 1] = unit .. " " .. i .. " " .. filter end
    local p, tgt = F.Units.frames.player, F.Units.frames.target
    auras.player, auras.target = { { icon = 1 } }, { { icon = 2 } }
    fire("UNIT_AURA", "player"); fire("UNIT_AURA", "target")
    local mine = p.rows[1][1].cancel
    mine.scripts.OnEnter(mine)
    local theirs = tgt.rows[1][1].hover
    assert(theirs.shown and not tgt.rows[1][2].hover.shown)
    theirs.scripts.OnEnter(theirs)
    local empty = p.rows[1][2].cancel
    empty.scripts.OnEnter(empty)
    assert(#asked == 2 and asked[1] == "player 1 HELPFUL" and asked[2] == "target 1 HARMFUL")
    GameTooltip, auras.player, auras.target = nil, nil, nil
end)

test("enemy buffs I can dispel get the big places, and clicking one casts my dispel at the target", function()
    UnitClass = function() return "Shaman", "SHAMAN" end
    local knows = false
    C_Spell = { GetSpellInfo = function(x) if x == 370 or (x == "Purge" and knows) then return { name = "Purge" } end end }
    UnitCanAttack = function() return true end
    assert(F.StripSpell() == nil)
    knows = true
    assert(F.StripSpell().name == "Purge")
    F.Apply()
    local tgt = F.Units.frames.target
    local cast = tgt.strip[1].cast
    assert(cast.shown and cast.attrs.type1 == "macro" and cast.attrs.macrotext == "/cast [@target,harm,nodead] Purge")
    auras.target = { { icon = 1 }, { icon = 2, dispelName = "Magic" }, { icon = 3 } }
    fire("UNIT_AURA", "target")
    local buffs = tgt.rows[2]
    assert(tgt.strip[1].shown and tgt.strip[1].index == 2 and not tgt.strip[2].shown)
    assert(buffs[1].index == 1 and buffs[2].index == 3 and not buffs[3].shown)
    -- a friend's buffs are left in the ordinary row
    UnitCanAttack = function() return false end
    fire("UNIT_AURA", "target")
    assert(not tgt.strip[1].shown and buffs[2].index == 2)
    -- a class with no such spell has no big places to click
    UnitClass = function() return "Warrior", "WARRIOR" end
    F.Apply()
    assert(not cast.shown)
    UnitClass = function() return "Priest", "PRIEST" end
    C_Spell, UnitCanAttack, auras.target = nil, nil, nil
end)

test("frames are dragged by themselves unless locked or in combat, and empty targets only show while arranging", function()
    local db = F.DB()
    assert(F.DEFAULTS.locked == false)
    local p, tgt = F.Units.frames.player, F.Units.frames.target
    local moved = 0
    p.StartMoving = function() moved = moved + 1 end
    p.GetLeft, p.GetTop = function() return 110 end, function() return 90 end
    UIParent.GetCenter = function() return 100, 100 end
    db.locked = false
    p.scripts.OnDragStart(p); p.scripts.OnDragStop(p)
    assert(moved == 1 and db.playerX == 10 and db.playerY == -10)
    db.locked = true; p.scripts.OnDragStart(p); assert(moved == 1)
    db.locked, inCombat = false, true; p.scripts.OnDragStart(p); assert(moved == 1)
    inCombat = false
    -- the raid squares drag the whole grid
    local square, anchor = made["PillboxUF_raid3"], made["PillboxUFAnchor"]
    local grid = 0
    anchor.StartMoving = function() grid = grid + 1 end
    square.scripts.OnDragStart(square)
    assert(grid == 1)
    anchor.moving = false
    UnitExists = function() return false end
    if not F.OptionsOpen() then F.ToggleOptions() end
    F.Apply(); assert(tgt.shown and tgt.name.text == "Target")
    F.ToggleOptions(); local n = #watched; F.Apply()
    assert(not F.OptionsOpen() and #watched >= n + 2)
    UnitExists = function() return true end
end)

test("every unit frame has buffs above and debuffs under, and its own tick box swaps them", function()
    local db = F.DB()
    local function Side(frame, filter)
        for r, row in ipairs(frame.spec.rows) do
            if row.filter == filter then return frame.rows[r][1].ring.point[1] == "BOTTOMLEFT" and "above" or "under" end
        end
    end
    for key, flip in pairs({ player = "playerFlip", target = "targetFlip", targettarget = "totFlip" }) do
        local f = F.Units.frames[key]
        F.Apply()
        assert(Side(f, "HELPFUL") == "above" and Side(f, "HARMFUL") == (key == "player" and "above" or "under"), key)
        db[flip] = true; F.Apply()
        assert(Side(f, "HELPFUL") == "under" and Side(f, "HARMFUL") == "above", key .. " reversed")
        db[flip] = false; F.Apply()
    end
    -- the cancel buttons move with their icons, and the big dispel places sit above whatever row is above
    local p, tgt = F.Units.frames.player, F.Units.frames.target
    db.playerFlip = true; F.Apply()
    assert(p.rows[1][1].cancel.point[1] == "TOPLEFT")
    db.playerFlip = false
    assert(tgt.strip[1].ring.point[5] == 26)
    db.targetBuffs = false; F.Apply()
    assert(tgt.strip[1].ring.point[5] == 2)
    db.targetBuffs = true; F.Apply()
    auras.targettarget = { { icon = 9 } }
    F.Units.frames.targettarget.scripts.OnUpdate(F.Units.frames.targettarget, 1)
    assert(F.Units.frames.targettarget.rows[1][1].shown)
    auras.targettarget = nil
end)

test("the mana tick: five seconds after spending, then every two", function()
    local at, phase = F.TickSpot(100, 99, nil)
    assert(phase == "wait" and math.abs(at - 0.2) < 1e-9)
    at, phase = F.TickSpot(105, 99, nil)
    assert(phase == "tick" and math.abs(at - 0.5) < 1e-9)
    at, phase = F.TickSpot(107.5, nil, 107)
    assert(phase == "tick" and math.abs(at - 0.25) < 1e-9)
    assert(F.TickSpot(5, nil, nil) == nil)

    local now = 200
    GetTime = function() return now end
    UnitPowerType = function() return 0, "MANA" end
    local have = 30
    UnitPower, UnitPowerMax = function() return have end, function() return 60 end
    C_Spell = { GetSpellPowerCost = function(id) return { { type = id == 1 and 0 or 3, cost = 20 } } end }
    local p = F.Units.frames.player
    local function draw() p.tickLayer.scripts.OnUpdate(p.tickLayer, 0.1) end
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 2); draw(); assert(not p.tick.shown, "an energy spell starts nothing")
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 1); now = 202.5; draw()
    assert(p.tick.shown and p.tick.point[4] > 30 and p.tick.point[4] < 206)
    now = 208; draw(); assert(p.tick.shown)
    have = 60; draw(); assert(not p.tick.shown, "full mana")
    have = 30; F.DB().playerTick = false; draw(); assert(not p.tick.shown)
    F.DB().playerTick = true
    UnitPowerType = function() return 1, "RAGE" end; draw(); assert(not p.tick.shown, "no mana, no spark")
    UnitPowerType, C_Spell = function() return 0, "MANA" end, nil
    GetTime = function() return 0 end
end)

test("the energy tick: every two seconds from the last gain, and only when ticked", function()
    local db = F.DB()
    local keepType, keepTime = UnitPowerType, GetTime
    local now, have = 300, 40
    GetTime = function() return now end
    UnitPowerType = function() return 3, "ENERGY" end
    UnitPower, UnitPowerMax = function() return have end, function() return 100 end
    local p = F.Units.frames.player
    local function draw() p.tickLayer.scripts.OnUpdate(p.tickLayer, 0.1) end
    fire("UNIT_DISPLAYPOWER", "player")
    fire("UNIT_POWER_FREQUENT", "player")
    have = 60; fire("UNIT_POWER_FREQUENT", "player")
    now = 301; draw(); assert(not p.tick.shown, "off until ticked")
    db.energyTick = true; draw(); assert(p.tick.shown)
    local early = p.tick.point[4]
    now = 303.5; draw(); assert(p.tick.point[4] > early - 100 and p.tick.shown)
    have = 100; now = 305; draw(); assert(p.tick.shown, "energy ticks on with a full bar")
    db.energyTick = false; draw(); assert(not p.tick.shown)
    UnitPowerType, GetTime = keepType, keepTime
end)
test("zzz only while resting with rested experience still to gain", function()
    assert(F.Gaining(true, 10, 60, 0, 100) and F.Gaining(true, 10, 60, nil, 100))
    assert(not F.Gaining(false, 10, 60, 0, 100) and not F.Gaining(nil))
    assert(not F.Gaining(true, 60, 60, 0, 100))
    assert(not F.Gaining(true, 10, 60, 150, 100))
    local resting = true
    IsResting = function() return resting end
    GetMaxPlayerLevel, UnitLevel, GetXPExhaustion = function() return 60 end, function() return 12 end, function() return 0 end
    local p = F.Units.frames.player
    fire("PLAYER_UPDATE_RESTING"); assert(p.zzz.shown)
    resting = false; fire("PLAYER_UPDATE_RESTING"); assert(not p.zzz.shown)
    resting = true; F.DB().playerResting = false; fire("PLAYER_UPDATE_RESTING"); assert(not p.zzz.shown)
    F.DB().playerResting, IsResting = true, nil
end)

test("the game's own frames are hidden unless unticked, also for settings saved before that", function()
    assert(F.DEFAULTS.hideGame and F.DEFAULTS.hideGamePlayer and F.DEFAULTS.hideGameTarget)
    local keep = PillboxUFDB
    PillboxUFDB, F.db = { hideGame = false, hideGamePlayer = false, hideGameTarget = false }, nil
    local db = F.DB()
    assert(db.hideGame and db.hideGamePlayer and db.hideGameTarget and db.hideDefaulted)
    -- unticked after that, it stays unticked
    db.hideGamePlayer, F.db = false, nil
    assert(F.DB().hideGamePlayer == false)
    PillboxUFDB, F.db = keep, nil
    F.DB()
end)

test("cast bar over the mana bar: a cast fills, a channel drains, and the game's own bar is put away", function()
    local now = 10
    GetTime = function() return now end
    local casting, channel
    UnitCastingInfo = function() if casting then return "Frostbolt", "", "", 10000, 12500 end end
    UnitChannelInfo = function() if channel then return "Drain Life", "", "", 10000, 15000 end end
    local gone = 0
    PlayerCastingBarFrame = { UnregisterAllEvents = function() gone = gone + 1 end, Hide = function() end }
    F.Apply()
    assert(gone == 1)
    local cast = F.Units.frames.player.cast
    casting = true; fire("UNIT_SPELLCAST_START", "player")
    assert(cast.shown and cast.name.text == "Frostbolt" and cast.value == 0)
    now = 11; cast.scripts.OnUpdate(cast, 0.1)
    assert(cast.value == 1 and cast.time.text == "1.5")
    fire("UNIT_SPELLCAST_START", "target"); assert(cast.shown)
    casting = false; fire("UNIT_SPELLCAST_STOP", "player"); assert(not cast.shown)
    channel = true; fire("UNIT_SPELLCAST_CHANNEL_START", "player")
    assert(cast.shown and cast.value == 4)
    now = 15.1; cast.scripts.OnUpdate(cast, 0.1); assert(not cast.shown)
    now = 10; F.DB().playerCast = false; fire("UNIT_SPELLCAST_CHANNEL_UPDATE", "player"); assert(not cast.shown)
    F.DB().playerCast = true
    UnitCastingInfo, UnitChannelInfo, PlayerCastingBarFrame = nil, nil, nil
    GetTime = function() return 0 end
end)

test("a gray box shows where the grid goes while the options are open and unlocked, and drags it", function()
    local db = F.DB()
    local p = db.sizes[F.editing]
    p.width, p.height, p.spacing, p.horizontal = 72, 42, 3, false
    local w, h = F.Footprint(8, p); assert(w == 8 * 75 - 3 and h == 5 * 45 - 3)
    w, h = F.Footprint(1, p); assert(w == 72 and h == 5 * 45 - 3)
    p.horizontal = true
    w, h = F.Footprint(8, p); assert(w == 5 * 75 - 3 and h == 8 * 45 - 3)
    w, h = F.Footprint(1, p); assert(w == 5 * 75 - 3 and h == 42)
    p.horizontal, db.locked = false, false
    if not F.OptionsOpen() then F.ToggleOptions() end
    F.Apply()
    local box = made["PillboxUFPlacer"]
    assert(box and box.shown)
    local grid = 0
    made["PillboxUFAnchor"].StartMoving = function() grid = grid + 1 end
    box.scripts.OnDragStart(box); assert(grid == 1)
    made["PillboxUFAnchor"].moving = false
    db.locked = true; F.Apply(); assert(not box.shown)
    db.locked = false; F.Apply(); assert(box.shown)
    F.ToggleOptions(); F.Apply(); assert(not box.shown)
end)

test("one saved size becomes all three, and each is then its own", function()
    local keep = PillboxUFDB
    PillboxUFDB, F.db = { width = 100, height = 50, spacing = 2, horizontal = true, x = 11, y = 22 }, nil
    local db = F.DB()
    for _, size in ipairs(F.SIZES) do
        local p = db.sizes[size]
        assert(p.width == 100 and p.height == 50 and p.spacing == 2 and p.horizontal == true and p.x == 11 and p.y == 22)
    end
    assert(db.width == nil and db.x == nil)
    db.sizes[10].width = 120
    assert(F.Cfg(10).width == 120 and F.Cfg(40).width == 100 and F.Cfg(10).mana == db.mana)
    PillboxUFDB, F.db = nil, nil
    db = F.DB()
    assert(db.sizes[10].width == 90 and db.sizes[25].width == 72 and db.sizes[40].width == 64)
    PillboxUFDB, F.db = keep, nil
    F.DB()
end)

test("the raid's size picks the layout: the zone first, then the head count", function()
    assert(F.Bracket(0) == 10 and F.Bracket(10) == 10 and F.Bracket(11) == 25 and F.Bracket(25) == 25 and F.Bracket(26) == 40)
    local count, kind, most = 4, "none", 0
    GetNumGroupMembers = function() return count end
    GetInstanceInfo = function() return "Place", kind, 1, "", most end
    assert(F.GroupSize() == 10)
    count = 18; assert(F.GroupSize() == 25)
    count = 33; assert(F.GroupSize() == 40)
    count, kind, most = 6, "raid", 40; assert(F.GroupSize() == 40)
    most = 20; assert(F.GroupSize() == 25)
    kind = "party"; assert(F.GroupSize() == 10)

    if F.OptionsOpen() then F.ToggleOptions() end
    F.SetTest(0)
    local db = F.DB()
    db.sizes[10].width, db.sizes[40].width = 90, 64
    local b = made["PillboxUF_raid1"]
    local width
    b.SetSize = function(_, w) width = w end
    count, kind = 8, "none"; fire("GROUP_ROSTER_UPDATE"); assert(width == 90)
    count = 40; fire("GROUP_ROSTER_UPDATE"); assert(width == 64)
    -- the options start on my group's size, can switch, and give way to the group again when closed
    F.ToggleOptions(); assert(F.editing == 40)
    F.EditSize(10); assert(width == 90)
    F.ToggleOptions(); F.Apply(); assert(width == 64)
    b.SetSize, GetNumGroupMembers, GetInstanceInfo = nil, nil, nil
end)

test("dragging the grid remembers the place for the size on show only", function()
    local db = F.DB()
    db.locked = false
    F.SetTest(10)
    local anchor = made["PillboxUFAnchor"]
    anchor.StartMoving = function() end
    anchor.GetLeft, anchor.GetTop = function() return 40 end, function() return 60 end
    UIParent.GetCenter = function() return 0, 0 end
    local b = made["PillboxUF_player"]
    local x40 = db.sizes[40].x
    b.scripts.OnDragStart(b); b.scripts.OnDragStop(b)
    assert(db.sizes[10].x == 40 and db.sizes[10].y == 60 and db.sizes[40].x == x40)
    SlashCmdList.PILLBOXUF("reset")
    assert(db.sizes[10].x == F.DEFAULTS.sizes[10].x)
    anchor.GetLeft, anchor.GetTop, UIParent.GetCenter = nil, nil, nil
    F.SetTest(0)
end)
test("Pillbox UF has its own page in the game's options, showing the same controls", function()
    local panel = made["PillboxUF_OptionsPanel"]
    assert(panel and panel.name == "Pillbox UF")
    if F.OptionsOpen() then F.ToggleOptions() end
    panel:Show(); panel.GetWidth, panel.GetHeight = function() return 656 end, function() return 600 end
    panel.scripts.OnShow(panel)
    assert(F.OptionsOpen())
    panel:Hide(); panel.scripts.OnHide(panel)
    assert(not F.OptionsOpen())
    F.ToggleOptions(); assert(F.OptionsOpen()); F.ToggleOptions()
end)
test("every option says what it does when hovered", function()
    local lines = {}
    GameTooltip = { SetOwner = function() lines = {} end, AddLine = function(_, t) lines[#lines + 1] = t end,
                    Show = function() end, Hide = function() lines = {} end }
    local tipped, real = {}, CreateFrame
    CreateFrame = function(kind, name, ...)
        local f = real(kind, name, ...)
        if kind == "CheckButton" or kind == "Button" then tipped[#tipped + 1] = { f = f, kind = kind } end
        return f
    end
    local ns2 = {}
    for _, file in ipairs({ "Core", "Face", "Raid", "Units", "Kick", "Mana", "Options" }) do assert(loadfile("PillboxUF/" .. file .. ".lua"))("PillboxUF", ns2) end
    ns2.F.ToggleOptions()
    CreateFrame = real
    local checks = 0
    for _, w in ipairs(tipped) do
        if w.kind == "CheckButton" then
            checks = checks + 1
            assert(w.f.scripts.OnEnter, "a box with no help")
            w.f.scripts.OnEnter(w.f)
            assert(#lines == 2 and #lines[2] > 10, "no text: " .. tostring(lines[1]))
            w.f.scripts.OnLeave(w.f)
        end
    end
    assert(checks >= 25, "only " .. checks .. " boxes")
    GameTooltip = nil
end)
test("inside Forever Lazy it does nothing until its option is on, and keeps its own settings", function()
    local function Embedded(option, standalone)
        local registered, real = nil, CreateFrame
        CreateFrame = function(kind, name, ...)
            local f = real(kind, name, ...)
            if not registered and not name then registered = f end
            return f
        end
        C_AddOns = { IsAddOnLoaded = function() return standalone end }
        SlashCmdList.PILLBOXUF, made.PillboxUF_OptionsPanel, made.PillboxUFAnchor, ForeverLazyPillboxDB = nil, nil, nil, nil
        local ns2 = { embedded = true, host = { addon = { GetDB = function() return { pillbox = option } end } } }
        for _, file in ipairs({ "Core", "Face", "Raid", "Units", "Kick", "Mana", "Options" }) do assert(loadfile("PillboxUF/" .. file .. ".lua"))("ForeverLazy", ns2) end
        CreateFrame = real
        registered.scripts.OnEvent(registered, "PLAYER_LOGIN")
        registered.scripts.OnEvent(registered, "GROUP_ROSTER_UPDATE")
        C_AddOns = nil
        return ns2.F
    end
    local keepSlash, keepDB = SlashCmdList.PILLBOXUF, PillboxUFDB
    for _, case in ipairs({ { nil, false }, { true, true } }) do
        local f = Embedded(case[1], case[2])
        assert(f.running == false)
        assert(not SlashCmdList.PILLBOXUF and not made.PillboxUF_OptionsPanel and not made.PillboxUFAnchor and not ForeverLazyPillboxDB)
    end
    local f = Embedded(true, false)
    assert(f.running and SlashCmdList.PILLBOXUF and made.PillboxUF_OptionsPanel and made.PillboxUFAnchor)
    assert(ForeverLazyPillboxDB and ForeverLazyPillboxDB.sizes and PillboxUFDB == keepDB)
    -- settings that are not read yet at login are asked for again as the world comes up
    local late, db = nil, nil
    local ns3 = { embedded = true, host = { addon = { GetDB = function() return db end } } }
    local real = CreateFrame
    CreateFrame = function(kind, name, ...) local fr = real(kind, name, ...); if not late and not name then late = fr end return fr end
    SlashCmdList.PILLBOXUF = nil
    for _, file in ipairs({ "Core", "Face", "Raid", "Units", "Kick", "Mana", "Options" }) do assert(loadfile("PillboxUF/" .. file .. ".lua"))("ForeverLazy", ns3) end
    CreateFrame = real
    late.scripts.OnEvent(late, "PLAYER_LOGIN"); assert(ns3.F.running == nil and not SlashCmdList.PILLBOXUF)
    db = { pillbox = true }
    late.scripts.OnEvent(late, "PLAYER_ENTERING_WORLD"); assert(ns3.F.running and SlashCmdList.PILLBOXUF)
    SlashCmdList.PILLBOXUF = keepSlash
end)
test("skins: Classic to start, every pick has its pictures, and Classic puts the plain rim back", function()
    assert(F.DEFAULTS.skin == "classic")
    assert(F.NextSkin("classic") == "capsule" and F.NextSkin("classic", true) == "glass" and F.NextSkin("arcane") == "glass" and F.NextSkin("glass") == "classic")
    assert(F.SkinName("glass") == "Glass")
    assert(F.SkinName("nonsense") == "Classic")
    for _, s in ipairs(F.SKINS) do
        for _, part in ipairs(s.key == "classic" and {} or { "body", "over", "cap" }) do
            local file = io.open("PillboxUF/media/skin_" .. s.key .. "_" .. part .. ".tga", "rb")
            assert(file, s.key .. " " .. part)
            file:close()
        end
    end
    local db = F.DB()
    local was = db.skin
    db.skin = "royal"
    F.Units.Apply()
    local f = assert(F.Units.frames.player)
    assert(f.skin and f.skin.body.shown and f.skin.cap.shown and not f.rim.shown)
    db.skin = "classic"
    F.Units.Apply()
    assert(not f.skin.body.shown and not f.skin.cap.shown and f.rim.shown)
    db.skin = was
end)
test("a lively portrait gestures, rests again, and lies down when dead", function()
    local played, dead = {}, false
    UnitIsDeadOrGhost = function() return dead end
    local model = { IsShown = function() return true end, SetAnimation = function(_, id) played[#played + 1] = id end,
        HasAnimation = function() return true end }
    local f = { model = model, spec = { unit = "player", key = "player" } }
    F.Liven(f, 0)
    assert(#played == 0, "not straight away")
    F.Liven(f, 8)
    assert(#played == 1 and played[1] ~= 0)
    F.Liven(f, 11)
    assert(played[2] == 0, "back to standing")
    dead = true
    F.Liven(f, 12)
    F.Liven(f, 40)
    assert(played[3] == 6 and #played == 3, "dead, and stays so")
    dead = false
    F.Liven(f, 41)
    assert(played[4] == 0)
    F.DB().playerLively = false
    F.Liven(f, 100)
    F.Liven(f, 200)
    assert(not f.life and played[#played] == 0)
    F.DB().playerLively = true
    UnitIsDeadOrGhost = nil
end)
test("on a flight path the mana bar fills with the ride, and the mouse-over says what is up", function()
    local mine = F.Units.frames.player
    local cast = mine.cast
    local oldTime, oldTip = GetTime, GameTooltip
    local clock = 1000
    GetTime = function() return clock end
    local lines = {}
    GameTooltip = { SetOwner = function(_, o) lines.owner = o end, SetText = function(_, t) lines[#lines + 1] = t end,
                    AddLine = function(_, t) lines[#lines + 1] = t end, Show = function() end, Hide = function() end, GetOwner = function() return lines.owner end }
    ForeverLazyFlightStatus = function() return { start = 940, total = 120, origin = "Stormwind", dest = "Ironforge" } end
    fire("UNIT_SPELLCAST_START", "player")
    assert(cast.flight and cast.shown, "the ride did not take the bar")
    assert(cast.name.text == "Flying to Ironforge", tostring(cast.name.text))
    cast.scripts.OnUpdate(cast, 0)
    assert(cast.value == 60 and cast.time.text == "1:00", tostring(cast.value) .. " " .. tostring(cast.time.text))
    local lv = F.CellLevels(0.5, 0)
    assert(lv[6] == 1 and lv[7] ~= 1 and lv[8] == 0 and lv[1] == 1 and lv[12] == 0, "half way: six cells lit, the seventh going")
    local sweep = F.CellLevels(nil, 0)
    local lit = 0; for i = 1, 12 do if sweep[i] == 1 then lit = lit + 1 end end
    assert(lit == 1, "one bright cell sweeps on a new route")
    cast.scripts.OnEnter(cast)
    assert(lines[1] == "Flying to Ironforge" and lines[2] == "From Stormwind" and lines[3] == "Time left: 1:00", table.concat(lines, " | "))
    -- a route never flown: no length to fill by, so it says so
    ForeverLazyFlightStatus = function() return { start = 990, dest = "Darnassus" } end
    fire("UNIT_SPELLCAST_START", "player")
    cast.scripts.OnUpdate(cast, 0)
    assert(cast.time.text == "0:10" and cast.cells and #cast.cells == 12 and cast.cells[1].shown, "a new route counts up, with a light sweeping")
    lines = { owner = cast }
    cast.scripts.OnEnter(cast)
    assert(table.concat(lines, "|"):find("This route is new", 1, true), table.concat(lines, " | "))
    -- landed
    ForeverLazyFlightStatus = function() return nil end
    fire("UNIT_SPELLCAST_START", "player")
    assert(not cast.flight and not cast.shown and cast.alpha == 1, "the bar did not go back")
    -- switched off
    ForeverLazyFlightStatus = function() return { start = 940, total = 120 } end
    F.DB().playerFlight = false
    fire("UNIT_SPELLCAST_START", "player")
    assert(not cast.flight, "switched off but it took the bar")
    F.DB().playerFlight = true
    ForeverLazyFlightStatus, GetTime, GameTooltip = nil, oldTime, oldTip
    fire("UNIT_SPELLCAST_START", "player")
end)
test("Pillbox on its own times the ride, with no Forever Lazy", function()
    local mine = F.Units.frames.player
    local cast = mine.cast
    local oldTime = GetTime
    local clock = 2000
    GetTime = function() return clock end
    ForeverLazyFlightStatus = nil
    UnitOnTaxi = function() return true end
    F.RideStep()
    clock = 2010
    fire("UNIT_SPELLCAST_START", "player")
    assert(cast.flight and cast.shown and cast.name.text == "Flying", tostring(cast.name.text))
    cast.scripts.OnUpdate(cast, 0)
    assert(cast.time.text == "0:10", "a route not known counts up: " .. tostring(cast.time.text))
    UnitOnTaxi = function() return false end
    F.RideStep(); clock = 2020; F.RideStep(); clock = 2030; F.RideStep()
    fire("UNIT_SPELLCAST_START", "player")
    assert(not cast.flight and not cast.shown, "the ride is over, the bar goes back")
    UnitOnTaxi, GetTime = nil, oldTime
end)
test("dispel buttons: my removals, what they take off, and the room a party needs", function()
    local had = { C_Spell, UnitClass }
    C_Spell = { GetSpellInfo = function(x) return { name = type(x) == "number" and ("spell" .. x) or x, iconID = 1 } end }
    UnitClass = function() return "Druid", "DRUID" end
    local cures = F.Cures()
    assert(#cures == 2 and cures[1].name == "spell2782" and cures[2].kinds.Poison, "curse first, poison second")
    auras.party2 = { { icon = 5, dispelName = "Magic" }, { icon = 6, dispelName = "Poison" } }
    local pick = F.CurePick("party2", cures)
    assert(pick.icon == 6 and pick.which == 2, "magic is left alone, poison wants the second")
    auras.party2 = {}
    assert(F.CurePick("party2", cures) == nil)
    F.cures = cures
    assert(F.CureRoom({ cureButtons = true }) == 30 and F.CureRoom({ cureButtons = false }) == 0)
    local set = {}
    F.ArmSquare({ SetAttribute = function(_, k, v) set[k] = v end }, true)
    assert(set["ctrl-type2"] == "spell" and set["ctrl-spell2"] == "spell2782" and set["shift-spell2"] == "spell2893", "Ctrl + right-click casts")
    assert(set.type2 == nil and set.spell2 == nil, "plain right-click is left to the menu")
    -- in a fight the game draws the debuff: each removal gets a slot filtered to what it takes off
    local made, slots, hadFrame = nil, {}, CreateFrame
    CreateFrame = function()
        made = { SetAllPoints = function() end, EnableMouse = function() end, Show = function() end,
            SetEnabled = function() end, SetUnit = function(self, u) self.unit = u end,
            AddAuraSlot = function(_, key, filter, o) slots[key] = o.candidateFilters.includeDispelTypes end }
        return made
    end
    local button = { GetAttribute = function() return "party2" end }
    F.CureWatch(button)
    CreateFrame = hadFrame
    assert(button.watch == made and made.unit == "party2", "the button gets the game's own watcher")
    assert(slots.PillboxCure1.Curse and not slots.PillboxCure1.Poison and slots.PillboxCure2.Poison, "a slot per removal")
    C_Spell, UnitClass, F.cures, auras.party2 = had[1], had[2], nil, nil
end)
test("level-up arrow: only when the finished quests are enough", function()
    assert(F.LevelReady(900, 1000, 100) and F.LevelReady(900, 1000, 500))
    assert(not F.LevelReady(900, 1000, 99) and not F.LevelReady(900, 1000, 0) and not F.LevelReady(nil, 1000, 500))
end)
print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end
