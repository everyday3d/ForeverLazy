-- Auto-accept: friends and guildmates each on their own tick. Run: lua tests\boxerui_autoinvite.lua
local failed, passed = 0, 0
local function check(name, ok) if ok then passed = passed + 1 else failed = failed + 1; print("FAIL " .. name) end end

local ev = {}
function CreateFrame() return { SetScript = function(_, _, f) ev.fn = f end, RegisterEvent = function() end } end
C_FriendList = { IsFriend = function(g) return g == "friend" end }
C_BattleNet = { GetGameAccountInfoByGUID = function(g) if g == "bnet" then return {} end end }
function IsGuildMember(g) return g == "guildie" end
local accepted = 0
function AcceptGroup() accepted = accepted + 1 end
StaticPopup1 = { which = "PARTY_INVITE" }
local hidden
function StaticPopup_Hide() hidden = StaticPopup1.inviteAccepted == 1 end

local db = {}
local ns = { B = { DB = function() return db end, Print = function() end } }
local B = ns.B
assert(loadfile("BoxerUI/AutoInvite.lua"))("BoxerUI", ns)
local function invite(g) accepted = 0; ev.fn(nil, "PARTY_INVITE_REQUEST", "Pal", false, false, false, true, false, g); return accepted == 1 end

check("both off to start with", not invite("friend") and not invite("guildie"))
B.SetInviteFriends(true)
check("friend taken", invite("friend")); check("box closed without declining", hidden)
check("Battle.net friend taken", invite("bnet")); check("guildmate left when only friends", not invite("guildie"))
check("stranger left", not invite("stranger")); check("no guid left", not invite(nil))
B.SetInviteFriends(false); B.SetInviteGuild(true)
check("guildmate taken", invite("guildie")); check("friend left when only guild", not invite("friend"))
B.SetInviteFriends(true)
check("both", invite("friend") and invite("guildie"))

print(passed .. " passed, " .. failed .. " failed")
if failed > 0 then os.exit(1) end
