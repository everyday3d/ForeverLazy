-- Smart search in the bags (no game needed): lua tests/bagsearch.lua
local src = assert(io.open("ForeverLazy/BagWindow.lua", "r")):read("*a")
local chunk = assert(src:match("(local QUALITY_WORDS.-)\n%-%- Everything below"))
local addon = {}
local items = {
    [1] = { "Band of the Hand", 3, "Armor", "Miscellaneous", "INVTYPE_FINGER", 2 },
    [2] = { "Roasted Boar Meat", 1, "Consumable", "Food & Drink", "", 0 },
}
local env = setmetatable({ addon = addon, GetItemInfo = function(id)
    local i = items[id]
    return i[1], nil, i[2], 1, 1, i[3], i[4], 1, i[5], 0, 0, 0, 0, i[6]
end }, { __index = _G })
local Tags = assert(load(chunk .. "\nreturn Tags", "search", "t", env))()
local function hit(words, id, more, cat)
    local info = { itemID = id }
    for k, v in pairs(more or {}) do info[k] = v end
    return addon.BagSearchHit(words, items[id][1], Tags(info, cat or ""))
end
local passed = 0
local function check(cond, what) assert(cond, what); passed = passed + 1 end
check(hit("boar", 2), "part of a name")
check(hit("rare", 1), "quality")
check(hit("blue ring", 1), "two words")
check(hit("boe", 1), "binds when equipped")
check(not hit("boe", 1, { isBound = true }), "bound already")
check(hit("soulbound", 1, { isBound = true }), "soulbound")
check(hit("food", 2), "what it is")
check(hit("quest", 2, nil, "Quest"), "its section")
check(not hit("epic", 1), "another quality")
check(not hit("common", 1), "not that quality")
check(not hit("rare sword", 1), "every word must fit")
check(not hit("ar", 2) == false, "two letters still search names")
-- what is found moves to the top, the rest follows
do
    local part = assert(src:match("%-%- SEARCH LAYOUT:.-%-%- SEARCH LAYOUT END"))
    local headers, hidden = {}, 0
    local function Region() return setmetatable({ text = {} }, { __index = function() return function() end end }) end
    local function Header(i)
        if not headers[i] then
            local h = Region()
            h.text.SetText = function(_, t) h.label = t end
            headers[i] = h
        end
        return headers[i]
    end
    local bag = {}
    local stub = setmetatable({ addon = bag, Header = Header, HideHeaders = function() end, frame = { body = {} },
        SZ = 37, GAP = 4, L = function(s) return s end, CategoryOf = function(e) return e.cat end,
        Matches = function(info) return info ~= nil and info.want == true end }, { __index = _G })
    assert(load(part, "layout", "t", stub))()
    local function Slot(info, cat)
        local b = Region()
        b.flBorder = Region()
        b.SetPoint = function(self, _, _, _, x, y) self.x, self.y = x, y end
        b.Hide = function() hidden = hidden + 1 end
        return { b = b, info = info, cat = cat }
    end
    local plain, wanted, empty = Slot({}, "food"), Slot({ want = true }, "armor"), Slot(nil)
    local height = bag.BagSearchLayout({ plain, wanted, empty }, 4)
    check(wanted.b.y == -18 and wanted.b.x == 0, "the match is first")
    check(plain.b.y < wanted.b.y and empty.b.y == plain.b.y, "the rest follows")
    check(headers[1].label == "Found (1)" and headers[1].search, "its heading")
    check(height > -plain.b.y, "tall enough")
    bag.BagSearchLayout({ plain, empty }, 4)
    check(headers[1].label == "Nothing found", "says so")
    bag.BagSearchLayout({ plain, wanted }, 4, "armor")
    check(hidden == 1, "one kind picked keeps to it")
end
print(passed .. " passed")