-- A green "Update available" arrow at the top of the bag window. An addon cannot ask CurseForge anything, so Bagtastic learns of a
-- newer version from other players who have one: only the version number travels, as a hidden message to my group and guild.
--   /bt version      which one I am running       /bt arrow      show or hide a sample of the arrow
local ADDON, ns = ...
local addon = ns.addon
if addon.bagsQuiet then return end          -- beside Forever Lazy, which has its own version note
local Print = addon.Print

local PREFIX = "BAGTASTICVER"

local function MyVersion()
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    return get and get(ADDON, "Version") or "0"
end

-- 1 when a is newer than b, -1 when older, 0 when the same
local function Compare(a, b)
    local pa, pb = {}, {}
    for n in tostring(a):gmatch("%d+") do pa[#pa + 1] = tonumber(n) end
    for n in tostring(b):gmatch("%d+") do pb[#pb + 1] = tonumber(n) end
    for i = 1, math.max(#pa, #pb) do
        local x, y = pa[i] or 0, pb[i] or 0
        if x ~= y then return x > y and 1 or -1 end
    end
    return 0
end

local sample = false
local function Newer() return addon.newerVersion or (sample and "9.9.9") or nil end

-- BagWindow.lua calls this each time it draws my bags
function addon.DecorateBagWindow(frame)
    local newer = Newer()
    local b = frame.lbUpdate
    if not newer then
        if b then b:Hide() end
        return
    end
    if not b then
        b = CreateFrame("Button", nil, frame)
        b:SetSize(122, 18)
        b:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -30, -6)
        local arrow = b:CreateTexture(nil, "ARTWORK")
        arrow:SetTexture("Interface\\AddOns\\" .. ADDON .. "\\media\\update")
        arrow:SetSize(16, 16)
        arrow:SetPoint("LEFT")
        local text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        text:SetPoint("LEFT", arrow, "RIGHT", 3, 0)
        text:SetText("Update available")
        text:SetTextColor(0.3, 1, 0.35)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Bagtastic " .. tostring(Newer()) .. " is out", 0.3, 1, 0.35)
            GameTooltip:AddLine("You have " .. MyVersion() .. ". Update it in the CurseForge app. Click to put the web address in chat.", 1, 1, 1, true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:SetScript("OnClick", function() Print("curseforge.com/wow/addons/bagtastic") end)
        frame.lbUpdate = b
    end
    b:Show()
end

local function Redraw() if addon.BankWindowRefresh then pcall(addon.BankWindowRefresh) end end

local lastSaid = {}
local function Say(channel)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
    local now = GetTime()
    if lastSaid[channel] and now - lastSaid[channel] < 60 then return end
    lastSaid[channel] = now
    pcall(C_ChatInfo.SendAddonMessage, PREFIX, MyVersion(), channel)
end

local function GroupChannel()
    if IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if IsInRaid and IsInRaid() then return "RAID" end
    if IsInGroup and IsInGroup() then return "PARTY" end
end

local function Heard(prefix, message, channel)
    local secret = issecretvalue or function() return false end
    if secret(prefix) or prefix ~= PREFIX or secret(message) or type(message) ~= "string" then return end
    if #message > 20 or not message:match("^%d+%.%d+%.%d+$") then return end
    local c = Compare(message, MyVersion())
    if c > 0 then
        if not addon.newerVersion or Compare(message, addon.newerVersion) > 0 then
            addon.newerVersion = message
            Redraw()
        end
    elseif c < 0 and (channel == "GUILD" or channel == "PARTY" or channel == "RAID" or channel == "INSTANCE_CHAT") then
        Say(channel)          -- they are behind: let them hear mine
    end
end

if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(PREFIX) end

local pending
local function Soon(wait, guild)
    if pending or not C_Timer then return end
    pending = true
    C_Timer.After(wait, function()
        pending = false
        if guild and IsInGuild and IsInGuild() then Say("GUILD") end
        local channel = GroupChannel()
        if channel then Say(channel) end
    end)
end

local events = CreateFrame("Frame")
for _, e in ipairs({ "CHAT_MSG_ADDON", "GROUP_ROSTER_UPDATE", "PLAYER_LOGIN" }) do pcall(events.RegisterEvent, events, e) end
events:SetScript("OnEvent", function(_, event, prefix, message, channel)
    if event == "CHAT_MSG_ADDON" then Heard(prefix, message, channel)
    elseif event == "PLAYER_LOGIN" then Soon(15, true)
    else Soon(8) end
end)

local prev = addon.HandleExtraCommand
function addon:HandleExtraCommand(cmd, rest)
    if cmd == "version" then
        Print("version " .. MyVersion() .. (addon.newerVersion and (". " .. addon.newerVersion .. " is out: curseforge.com/wow/addons/bagtastic") or ""))
        return true
    elseif cmd == "arrow" then
        sample = not sample
        Print(sample and "sample update arrow on: open your bags to see it (/bt arrow again hides it)" or "sample update arrow off")
        Redraw()
        return true
    end
    if prev then return prev(self, cmd, rest) end
end
