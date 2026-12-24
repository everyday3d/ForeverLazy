-- What every character holds (no game needed): lua tests/bagmoney.lua
local src = io.open("ForeverLazy/Inventory.lua", "rb"):read("*a")
local code = src:match("%-%- MONEY BEGIN(.-)%-%- MONEY END")
assert(code, "the money code is not between the MONEY markers")
local addon, inv = {}, {}
local me = "Tank-Hanks"
assert(load("local addon, Store, Key, Me = ...\n" .. code))(addon, function() return inv end, function() return me end,
    function() inv[me] = inv[me] or { name = "Tank", class = "WARRIOR" }; return inv[me] end)
GetMoney = function() return 500 end
inv["Alt-Hanks"] = { name = "Alt", money = 90000 }
inv["Poor-Hanks"] = { name = "Poor", money = 3 }
inv["Old-Hanks"] = { name = "Old" }                  -- not logged in since: listed, nothing added
local rows, total = addon.MoneyRows()
assert(#rows == 4 and rows[4].name == "Old" and rows[4].money == nil, "waiting ones last")
assert(rows[1].name == "Tank" and rows[1].money == 500, "me first")
assert(rows[2].name == "Alt" and rows[3].name == "Poor", "then the richest")
assert(total == 90503, tostring(total))
inv["Alt-"] = { name = "Alt", money = 80000, moneyTime = 5 }          -- the same Alt, saved without the realm, earlier
inv["Alt-Hanks"].moneyTime = 9
inv["Tank-"] = { name = "Tank", money = 400 }                        -- an old copy of me
rows, total = addon.MoneyRows()
assert(#rows == 4 and total == 90503, "nobody counted twice: " .. #rows .. " " .. total)
inv["Alt-Other"] = { name = "Alt", money = 10, moneyTime = 1 }          -- a namesake on another realm is someone else
rows, total = addon.MoneyRows()
assert(#rows == 5 and total == 90513, "namesakes: " .. #rows .. " " .. total)
print("1 passed, 0 failed")