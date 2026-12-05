-- A step already done is not pointed at again (no game needed): lua tests/stepsdone.lua
local source = io.open("ForeverLazy/Extras.lua"):read("a"):gsub("\r\n", "\n")
local load_ = loadstring or load
local function Take(name)
    local body = source:match("\n(local function " .. name .. "%(.-\nend)\n")
    assert(body, name .. " not found")
    return body
end
local StillToDo = assert(load_(Take("MatchesOpen") .. "\n" .. Take("StillToDo") .. "\nreturn StillToDo"))()

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
local names = { "Mountain Lion", "Black Bear" }
local function nameOf(i) return names[i] end

test("the creature of the step still open is the one", function()
    local out = StillToDo({ 1, 2 }, nameOf, { "black bear slain: 2/8" }, { "mountain lion slain: 8/8" })
    assert(#out == 1 and out[1] == 2)
end)
test("kill done, items left: the creature killed enough of is not pointed at", function()
    assert(#StillToDo({ 1 }, nameOf, { "bear tongue: 0/5" }, {}) == 1, "a shared word keeps it")
    assert(#StillToDo({ 1 }, nameOf, { "ancient tablet: 0/1" }, { "mountain lion slain: 8/8" }) == 0)
end)
test("wording that matches nothing keeps them all", function()
    assert(#StillToDo({ 1, 2 }, nameOf, { "scout the camp" }, {}) == 2)
end)

local DonePlaces, NotDoneByPlace = assert(load_(Take("DonePlaces") .. "\n" .. Take("NotDoneByPlace") .. "\nreturn DonePlaces, NotDoneByPlace"))()
local log = {}
C_QuestLog = { GetQuestObjectives = function() return log end }
local obj = { nil, { { 577959 }, { 577960 } } }                     -- Strange Pylons
local te = { "Temple pylon found", { [16651] = {} } }
local function Pylon() return "Shen'dralar Pylon" end
local function Log(w, e, t)
    log = { { text = "Western pylon found", finished = w }, { text = "Eastern pylon found", finished = e }, { text = "Temple pylon found", finished = t } }
end

test("Strange Pylons: the temple is dropped once found, both others stay", function()
    Log(false, false, true)
    local done = DonePlaces(92914, obj, te)
    assert(done.spot)
    assert(#NotDoneByPlace({ 577959, 577960 }, Pylon, done, 0) == 2)
end)
test("Strange Pylons: of two pylons with one name, the one found is dropped", function()
    Log(true, false, true)
    local out = NotDoneByPlace({ 577959, 577960 }, Pylon, DonePlaces(92914, obj, te), 0)
    assert(#out == 1 and out[1] == 577960)
    Log(false, false, false)
    assert(not DonePlaces(92914, obj, te).spot)
end)

print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end