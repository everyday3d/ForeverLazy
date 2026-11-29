-- Every button that uses an item or casts a spell must answer a click whatever the game's "use on key down" setting is
-- (no game needed): lua tests/secureclicks.lua
local failed, checked = 0, 0
for _, name in ipairs({ "Blessings", "Fishing", "GearAdvisor", "HuntPanel", "Paladin", "Shaman", "Tracker" }) do
    local f = assert(io.open("ForeverLazy/" .. name .. ".lua", "rb"))
    local text = f:read("a"):gsub("\r\n", "\n")
    f:close()
    local lines = {}
    for line in (text .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end
    for i, line in ipairs(lines) do
        -- a "key to listen for" button in the options is an ordinary button, not a secure one
        if line:find('RegisterForClicks("AnyUp"', 1, true) and not line:find("^%s*button:") then
            checked = checked + 1
            local ok = line:find('"AnyDown"', 1, true) and table.concat(lines, "\n", i, math.min(#lines, i + 4)):find('"useOnKeyDown", false', 1, true)
            if not ok then failed = failed + 1; print("FAIL  " .. name .. ".lua:" .. i .. " " .. line) end
        end
    end
end
assert(checked >= 7, "buttons found: " .. checked)
print(string.format("%d buttons checked, %d failed", checked, failed))
os.exit(failed == 0 and 0 or 1)