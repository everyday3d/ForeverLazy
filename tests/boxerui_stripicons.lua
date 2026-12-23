-- the three added strip icons: settings, friends online, durability warning
local frames = {}
local function Make(name)
    local o = { scripts = {}, shown = true }
    local methods = {
        SetScript = function(self, w, f) self.scripts[w] = f end,
        CreateTexture = function() return Make() end, CreateFontString = function() return Make() end,
        SetText = function(self, s) self.value = s end,
        SetShown = function(self, v) self.shown = v and true or false end,
    }
    return setmetatable(o, { __index = function(_, k)
        if methods[k] then return methods[k] end
        if type(k) == "string" and k:match("^%u") then return function() end end
    end })
end
function CreateFrame(_, name) local f = Make(name); if name then frames[name] = f; _G[name] = f end; return f end
UIParent = Make(); GameTooltip = Make()
local wear = 100
function GetInventoryItemDurability(slot) if slot == 5 then return wear, 100 end end
C_FriendList = { GetNumFriends = function() return 2 end,
    GetFriendInfoByIndex = function(i) return { name = "F" .. i, connected = i == 1 } end }
function BNGetNumFriends() return 3, 2 end
C_BattleNet = { GetFriendAccountInfo = function(i) return { accountName = "B" .. i } end }

local f = assert(io.open("BoxerUI/StatusMenu.lua", "rb")); local text = f:read("*a"); f:close()
local from = assert(text:find("-- strip extras:", 1, true))
local to = assert(text:find("-- end strip extras", 1, true))
local toggled = 0
local B = { Toggle = function() toggled = toggled + 1 end }
local load_ = loadstring or load
assert(load_("local B, ADDON = ...\n" .. text:sub(from, to - 1)))(B, "BoxerUI")
B.BuildStripExtras()

frames.BoxerUISettingsButton.scripts.OnClick()
assert(toggled == 1, "FAIL settings click")
assert(frames.BoxerUIFriendsButton.note.value == "3", "FAIL friends count " .. tostring(frames.BoxerUIFriendsButton.note.value))
assert(not frames.BoxerUIDurabilityButton.shown, "FAIL durability shows on good gear")
wear = 20
frames.BoxerUIDurabilityButton.scripts.OnEvent()
assert(frames.BoxerUIDurabilityButton.shown and frames.BoxerUIDurabilityButton.note.value == "20%", "FAIL durability warning")
for _, b in pairs(frames) do b.scripts.OnEnter(b) end
print("ok    strip icons")
