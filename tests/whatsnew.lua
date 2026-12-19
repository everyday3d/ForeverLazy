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
print("2 passed, 0 failed")