-- At the bank the bags are open and the bank sits beside them (no game needed): lua tests/bankbeside.lua
local src = io.open("ForeverLazy/BagWindow.lua", "rb"):read("*a"):gsub("\r", "")
local block = assert(src:match("%-%- BANKSIDE BEGIN(.-)%-%- BANKSIDE END"))
local shown, left, point = false, 700, nil
local m = { GetLeft = function() return left end }
local bf = { GetWidth = function() return 466 end, ClearAllPoints = function() end, SetPoint = function(_, a, to, b, x) point = a .. " " .. b .. " " .. x; assert(to == m) end }
local view = {}
local main = { Shown = function() return shown end, View = function() return view end, Open = function() shown = true end, Frame = function() return m end }
local bank = { Frame = function() return bf end }
local at = true
local env = setmetatable({}, { __index = _G })
local code = "local main, bankWin, Takeover = ...\n" .. block:gsub("atBank", "AtBank()") .. "\nreturn BankBeside"
env.AtBank = function() return at end
local BankBeside = assert(load(code, "bankside", "t", env))(main, bank, function() return true end)
BankBeside()
assert(shown and point == "BOTTOMRIGHT BOTTOMLEFT -12", "bags opened, bank on their left")
left = 100; BankBeside()
assert(point == "BOTTOMLEFT BOTTOMRIGHT 12", "no room on the left: bank on their right")
shown, at = false, false; BankBeside()
assert(not shown, "away from the bank nothing happens")
print("1 passed, 0 failed")