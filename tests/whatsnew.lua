-- after an update each addon says what changed, once. Also: a note in every .toc, for the version it is.
local dirs = { "ForeverLazy", "LazyRider", "Bagtastic", "LazyShaman", "PillboxUF", "Tipple", "BragBook", "Pallyative", "TrueNorth", "Cubbyhole", "Deepster" }
for _, d in ipairs(dirs) do
    local f = assert(io.open(d .. "/" .. d .. ".toc", "rb")); local toc = f:read("*a"); f:close()
    local version, noted = toc:match("## Version:%s*(%S+)"), toc:match("## X%-Whats%-New:%s*(%S+) |")
    assert(version == noted, d .. ": write the X-Whats-New line for " .. version)
    assert(toc:match("## SavedVariables:[^\r\n]*" .. d .. "Seen"), d .. " does not save " .. d .. "Seen")
end
print("ok    every addon has a note for its version")

local said, onEvent = {}, nil
local meta = { Version = "0.7", Title = "Brag Book", ["X-Whats-New"] = "0.7 | blah blah | more" }
GetAddOnMetadata = function(_, k) return meta[k] end
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) said[#said + 1] = m end }
CreateFrame = function() return { RegisterEvent = function() end, SetScript = function(_, _, f) onEvent = f end } end
assert(loadfile("ForeverLazy/Debug.lua"))("BragBook", {})
onEvent(nil, "PLAYER_LOGIN")
assert(#said == 2 and said[1]:find("Brag Book v0.7 - What's new|r - blah blah", 1, true), said[1])
onEvent(nil, "PLAYER_LOGIN"); assert(#said == 2, "only once")
meta.Version = "0.8"; onEvent(nil, "PLAYER_LOGIN"); assert(#said == 2, "an old note says nothing")
print("ok    what's new is said once after an update")
local same = io.open("ForeverLazy/Debug.lua", "rb"):read("*a")
for _, d in ipairs({ "LazyRider", "Bagtastic", "LazyShaman", "PillboxUF", "Tipple", "BragBook", "Pallyative", "TrueNorth", "Cubbyhole", "Deepster", "Skillbench" }) do
    local f = assert(io.open(d .. "/" .. d .. ".toc", "rb")); local toc = f:read("*a"); f:close()
    assert(toc:find("WhatsNew.lua\r?\nDebug.lua"), d .. ": WhatsNew.lua should be listed before Debug.lua")
    local ns = {}
    assert(loadfile(d .. "/WhatsNew.lua"))(d, ns)
    local version = toc:match("## Version:%s*(%S+)")
    assert(ns.NewsData and ns.NewsData[1] and ns.NewsData[1].version == version, d .. ": run tools/make_whatsnew.ps1 (WhatsNew.lua is not at " .. tostring(version) .. ")")
    assert(io.open(d .. "/Debug.lua", "rb"):read("*a") == same, d .. ": Debug.lua is not the same as ForeverLazy's")
end
do   -- Glass Skin has its own repo next door
    local gs = "C:/claude/GlassSkin-repo/GlassSkin/"
    local f = io.open(gs .. "GlassSkin.toc", "rb")
    if f then
        local toc = f:read("*a"); f:close()
        assert(toc:find("WhatsNew.lua\r?\nDebug.lua"), "GlassSkin: WhatsNew.lua should be listed before Debug.lua")
        local ns = {}
        assert(loadfile(gs .. "WhatsNew.lua"))("GlassSkin", ns)
        assert(ns.NewsData[1].version == toc:match("## Version:%s*(%S+)"), "GlassSkin: run tools/make_whatsnew.ps1")
        assert(io.open(gs .. "Debug.lua", "rb"):read("*a") == same, "GlassSkin: Debug.lua is not the same as ForeverLazy's")
    end
end
print("ok    every addon's What's new words are there, and they all share one Debug.lua")do
    -- two addons, one window: both are in the list, the updated one is picked first, "new" opens the shared window
    local function Stub() return setmetatable({}, { __index = function() return function(self) return self end end }) end
    local made, events = {}, {}
    _G.LazyFamilyNews = nil
    UIParent, UISpecialFrames, STANDARD_TEXT_FONT = Stub(), {}, "x.ttf"
    SlashCmdList = { TIPPLE = function() end, DEEPSTER = function() end }
    C_Timer = nil
    local function Latest(a) local n = {}; assert(loadfile(a .. "/WhatsNew.lua"))(a, n); return n.NewsData[1].version end
    local tv = Latest("Tipple")
    local metas = { Tipple = { Version = tv, Title = "Tipple", IconTexture = "Interface/AddOns/Tipple/media/icon", ["X-Whats-New"] = tv .. " | x" },
                    Deepster = { Version = "0.0.1", Title = "Deepster", IconTexture = "Interface/AddOns/Deepster/media/icon", ["X-Whats-New"] = "0.0.0 | old" } }
    GetAddOnMetadata = function(a, k) return metas[a] and metas[a][k] end
    CreateFrame = function(_, name)
        local f = Stub()
        f.SetScript = function(self, what, fn) if what == "OnEvent" then events[#events + 1] = fn end end
        if name then made[name] = (made[name] or 0) + 1 end
        return f
    end
    for _, a in ipairs({ "Tipple", "Deepster" }) do
        _G[a .. "Seen"] = nil
        local ns = {}
        assert(loadfile(a .. "/WhatsNew.lua"))(a, ns)
        assert(loadfile("ForeverLazy/Debug.lua"))(a, ns)
        events[#events](nil, "PLAYER_LOGIN")
    end
    local News = _G.LazyFamilyNews
    assert(News and News.list.Tipple and News.list.Deepster, "both addons are in the list")
    assert(News.list.Tipple.new and not News.list.Deepster.new, "only the updated one is marked new")
    assert(News.list.Tipple.logo:find("Tipple"), "logo comes from the .toc")
    assert(News.Open("Deepster", 1) and made["LazyFamily_WhatsNew"] == 1, "one window")
    assert(News.Open() and made["LazyFamily_WhatsNew"] == 1, "still the same window")
    SlashCmdList.TIPPLE("new"); assert(made["LazyFamily_WhatsNew"] == 1)
end
print("ok    two addons share one What's new window, the updated one first")print("4 passed, 0 failed")