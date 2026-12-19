-- Heyo inside Forever Lazy (ForeverLazy\Heyo\*.lua, made by tools\sync_heyo.ps1): the whole Heyo test runs again against
-- those copies, loaded the way the .toc loads them with Forever Lazy's own namespace as the host.
local f = assert(io.open("tests/heyo.lua", "rb")); local src = f:read("*a"); f:close()
local function Swap(from, to)
    local s, e = src:find(from, 1, true)
    assert(s, "tests/heyo.lua changed: not found: " .. from)
    src = src:sub(1, s - 1) .. to .. src:sub(e + 1)
end
Swap("local ns = {}\n", "local HOST = { addon = { HeyoOff = function() return nil end } }\nHOST.Heyo = { embedded = true, host = HOST }\nlocal ns = HOST.Heyo\n")
Swap('local function Load(file) assert(loadfile("Heyo/" .. file))("Heyo", ns) end',
     'local function Load(file) assert(loadfile("ForeverLazy/Heyo/" .. file))("ForeverLazy", HOST) end')
-- the pictures live in ForeverLazy\media\heyo, and Forever Lazy has its own What's new window, so Heyo's does not open by itself
while true do
    local s, e = src:find("AddOns\\\\Heyo\\\\media", 1, true)
    if not s then break end
    src = src:sub(1, s - 1) .. "AddOns\\\\ForeverLazy\\\\media\\\\heyo" .. src:sub(e + 1)
end
Swap("assert(HeyoDB.seen == list[1].version)", "assert(HeyoDB.seen == nil)")
local chunk = assert(load(src, "@tests/heyo.lua"))
chunk()
