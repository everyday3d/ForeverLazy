-- LazyRider on its own, and staying quiet beside Forever Lazy (no game needed): lua tests/lazyrider.lua
local function Load(withForeverLazy)
    local said, frames = {}, {}
    LazyRiderDB, SlashCmdList = nil, {}
    CreateFrame = function()
        local f = setmetatable({ scripts = {} }, { __index = function() return function() end end })
        f.SetScript = function(self, n, fn) self.scripts[n] = fn end
        frames[#frames + 1] = f
        return f
    end
    UIParent = {}
    DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) said[#said + 1] = m end }
    C_AddOns = { IsAddOnLoaded = function(n) return n == "ForeverLazy" and withForeverLazy or false end }
    C_Timer = { After = function() end }
    UnitName = function() return "Me" end
    local ns = {}
    for _, file in ipairs({ "LazyRider/Core.lua", "ForeverLazy/Carrot.lua", "LazyRider/ClassMount.lua", "ForeverLazy/UpdateCheck.lua", "LazyRider/Options.lua" }) do
        assert(loadfile(file))("LazyRider", ns)
    end
    for _, f in ipairs(frames) do if f.scripts.OnEvent then f.scripts.OnEvent(f, "ADDON_LOADED", "LazyRider") end end
    return ns.addon, function(t) for _, m in ipairs(said) do if m:find(t, 1, true) then return true end end return false end
end
local addon, heard = Load(false)
SlashCmdList.LAZYRIDER("off"); assert(addon.GetDB().autoCarrot == false)
SlashCmdList.LAZYRIDER("on"); assert(addon.GetDB().autoCarrot == true)
SlashCmdList.LAZYRIDER("what"); assert(heard("/rider opens your riding set"))
addon, heard = Load(true)
SlashCmdList.LAZYRIDER("off")
assert(addon.GetDB().autoCarrot == nil and heard("staying out of the way"))
addon = Load(false)
GetRealZoneText, GetZoneText, GetSubZoneText = function() return "Elwynn" end, function() return "Elwynn" end, function() return "" end
local why = table.concat(addon.RideWhy(), "\n")
assert(why:find("not mounted") and why:find("Carrot on a Stick: you are not carrying it"), why)
IsMounted, InCombatLockdown = function() return true end, function() return true end
why = table.concat(addon.RideWhy(), "\n")
assert(why:find("you are mounted") and why:find("in combat"), why)
print("2 passed, 0 failed")
