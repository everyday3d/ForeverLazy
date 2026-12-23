-- old settings from our separate addons: asked first, then imported or left at defaults
local here = arg[0]:match("^(.*)[/\\]") or "."
local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("ok   " .. name) else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local function Copy(v)
    if type(v) ~= "table" then return v end
    local o = {}
    for k, x in pairs(v) do o[k] = Copy(x) end
    return o
end

-- world: which separate addons exist / are on; db is BoxerUI's saved data; own is BoxerUI.lua's GabbyDB
local function Login(world, db, own)
    _G.GabbyDB, _G.TippleDB = nil, nil
    if world.on.Gabby then _G.GabbyDB = { font = "mine" } end
    local reloads, popups = 0, {}
    C_AddOns = {
        IsAddOnLoaded = function(n) return world.on[n] == true end,
        DoesAddOnExist = function(n) return world.there[n] == true end,
        EnableAddOn = function(n) world.on[n] = true end,
        DisableAddOn = function(n) world.on[n] = false end,
    }
    local timers = {}
    C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
    ReloadUI = function() reloads = reloads + 1 end
    StaticPopupDialogs = {}
    StaticPopup_Show = function(which) popups[#popups + 1] = which end
    local boot
    CreateFrame = function() return { RegisterEvent = function() end, UnregisterAllEvents = function() end, SetScript = function(_, _, fn) boot = fn end } end
    local B = {
        DB = function() return db end, CopyTable = Copy, TakeBackup = function() end, Print = function() end,
        MODULES = { { key = "gabby", name = "Gabby", addon = "Gabby", built = true } },
        SCOPES = { { key = "gabby", vars = { "GabbyDB" } } },
        ModuleStandalone = function(n) return world.on[n] == true end,
    }
    assert(loadfile(here .. "/../BoxerUI/Import.lua"))("BoxerUI", { B = B })
    _G.GabbyDB = own and Copy(own) or _G.GabbyDB           -- BoxerUI's saved copy is read over the top
    local running = world.on.Gabby
    B.ImportAtLoad()
    -- what Profiles.Migrate does
    db.migrated = db.migrated or {}
    if db.choice ~= "default" and not running and db.carry and db.carry.GabbyDB and not db.migrated.GabbyDB then
        _G.GabbyDB = Copy(db.carry.GabbyDB); db.migrated.GabbyDB = true
    end
    boot({ UnregisterAllEvents = function() end })
    for _, fn in ipairs(timers) do fn() end
    return B, popups, function() return reloads end
end

test("a running separate addon keeps its own settings, and it asks", function()
    local world, db = { on = { Gabby = true }, there = { Gabby = true } }, {}
    local B, popups = Login(world, db, { font = "boxer" })
    assert(GabbyDB.font == "mine" and popups[1] == "BOXERUI_IMPORT")
end)
test("Import mine: the old settings arrive after the reload", function()
    local world, db = { on = { Gabby = true }, there = { Gabby = true } }, {}
    local B, _, reloads = Login(world, db)
    StaticPopupDialogs.BOXERUI_IMPORT.OnAccept()
    assert(not world.on.Gabby and reloads() == 1)
    local _, popups = Login(world, db, { font = "mine" })
    assert(GabbyDB.font == "mine" and #popups == 0)
end)
test("Use defaults: nothing of the old comes over", function()
    local world, db = { on = { Gabby = true }, there = { Gabby = true } }, {}
    Login(world, db)
    StaticPopupDialogs.BOXERUI_IMPORT.OnCancel(nil, nil, "clicked")
    local _, popups = Login(world, db, { font = "mine" })      -- the logout wrote the shared table into BoxerUI.lua too
    assert(GabbyDB == nil and #popups == 0, tostring(GabbyDB))
end)
test("a switched-off one is switched on, read and switched off again", function()
    local world, db = { on = {}, there = { Gabby = true } }, {}
    local _, popups, reloads = Login(world, db)
    assert(popups[1] == "BOXERUI_IMPORT")
    StaticPopupDialogs.BOXERUI_IMPORT.OnAccept()
    assert(world.on.Gabby and reloads() == 1)
    local _, after = Login(world, db, { font = "boxer" })
    assert(not world.on.Gabby and after[1] == "BOXERUI_IMPORTED")
    Login(world, db, { font = "mine" })
    assert(GabbyDB.font == "mine")
end)
test("turning BoxerUI off gives back the ones ticked, and Questie's tracker", function()
    local world = { on = { Gabby = true }, there = { Gabby = true } }
    local db = { backup = { original = { vars = { QuestieConfig = { profiles = { p = { TrackerWidth = 200 } } } } } } }
    local B = Login(world, db)
    StaticPopupDialogs.BOXERUI_IMPORT.OnAccept()
    assert(not world.on.Gabby and B.GiveBackList()[1].addon == "Gabby")
    _G.QuestieConfig = { profiles = { p = { TrackerWidth = 400 } } }
    B.GiveBack({})
    assert(not world.on.Gabby and QuestieConfig.profiles.p.TrackerWidth == 200)
    db.off = { Gabby = true }
    B.GiveBack({ Gabby = true })
    assert(world.on.Gabby and db.choice == nil)
    local _, popups = Login(world, db)
    assert(popups[1] == "BOXERUI_IMPORT", "coming back, it asks again")
end)
test("nothing installed: no questions", function()
    local _, popups = Login({ on = {}, there = {} }, {})
    assert(#popups == 0)
end)
print(passed .. " passed, " .. failed .. " failed")
os.exit(failed == 0 and 0 or 1)
