-- the shared debug command: every copy is the same file, it answers "debug", and it leaves other words alone
local dirs = { "LazyRider", "Bagtastic", "LazyShaman", "PillboxUF", "Tipple", "BragBook", "Pallyative", "TrueNorth", "Cubbyhole", "Deepster", "Skillbench", "Heyo", "Gabby" }
local function Read(path) local f = assert(io.open(path, "rb")); local s = f:read("*a"); f:close(); return s end
local master = Read("ForeverLazy/Debug.lua"):gsub("\r", "")
for _, d in ipairs(dirs) do assert(Read(d .. "/Debug.lua"):gsub("\r", "") == master, d .. "/Debug.lua differs") end
print("ok    every addon has the same Debug.lua")

local function Run(addonName, key, ns)
    local said, passed, onEvent, handler = {}, {}, nil, function() end
    DEFAULT_CHAT_FRAME = { AddMessage = function(_, line) said[#said + 1] = line end }
    SlashCmdList = { [key] = function(msg) passed[#passed + 1] = msg end }
    geterrorhandler = function() return handler end
    seterrorhandler = function(f) handler = f end
    CreateFrame = function() return { RegisterEvent = function() end, SetScript = function(_, _, f) onEvent = f end } end
    assert(loadfile("ForeverLazy/Debug.lua"))(addonName, ns or {})
    onEvent(nil, "PLAYER_LOGIN")
    handler("Interface/AddOns/" .. addonName .. "/Core.lua:3: broke")
    handler("Interface/AddOns/SomethingElse/Core.lua:3: not mine")
    return said, passed, SlashCmdList[key]
end

local said, passed, cmd = Run("LazyRider", "LAZYRIDER", { addon = { RideWhy = function() return { "you are not mounted" } end } })
cmd(" Why ")
local all = table.concat(said, "\n")
assert(all:find("not mounted") and all:find("broke") and not all:find("not mine") and #passed == 0)
cmd("off"); assert(passed[1] == "off")
print("ok    /rider why reports the reason and its own errors only")

said, passed, cmd = Run("Bagtastic", "BAGTASTIC")
cmd("debug"); assert(#said > 0 and passed[1] == "debug")
print("ok    an addon's own debug still runs")

said, passed, cmd = Run("ForeverLazy", "FOREVERLAZY")
cmd("why"); assert(#said == 0 and passed[1] == "why")
print("ok    Forever Lazy keeps its own why")
print("4 passed, 0 failed")