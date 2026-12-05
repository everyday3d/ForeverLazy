-- /lazy lag: what Forever Lazy's heavier jobs cost, so a report of stuttering can name the one that does it. It counts all
-- the time; the numbers are only shown when asked for.
--   /lazy lag          show the report          /lazy lag reset     start counting again
local ADDON, ns = ...
local L = ns.L
local addon = ns.addon

local Clock = debugprofilestop or function() return 0 end       -- milliseconds
local SLOW = 10             -- a job over this many milliseconds is one you might feel
local STUTTER = 0.1         -- a frame over this many seconds is a stutter

local jobs, since = {}, nil
local inFrame = 0           -- my milliseconds in the frame being drawn
local frames = { stutters = 0, mine = 0, worst = 0 }
local depth = 0             -- a job inside a job counts once towards the frame

local function Done(what, start, ...)
    depth = depth - 1
    local ms = Clock() - start
    local j = jobs[what]
    if not j then j = { runs = 0, total = 0, worst = 0, slow = 0 }; jobs[what] = j end
    j.runs, j.total = j.runs + 1, j.total + ms
    if ms > j.worst then j.worst = ms end
    if ms >= SLOW then j.slow = j.slow + 1 end
    if depth == 0 then inFrame = inFrame + ms end
    return ...
end

-- run fn(...) and note how long it took
local function Call(what, fn, ...)
    depth = depth + 1
    local start = Clock()
    return Done(what, start, fn(...))
end
function addon.Timed(what, fn, ...)
    local before = depth
    local out = { pcall(Call, what, fn, ...) }
    depth = before          -- a job that failed still ends
    if not out[1] then error(out[2], 0) end
    return unpack(out, 2, table.maxn and table.maxn(out) or #out)
end

function addon.LagReset()
    jobs, inFrame, depth = {}, 0, 0
    frames = { stutters = 0, mine = 0, worst = 0 }
    since = GetTime and GetTime() or 0
end

function addon.LagFrame(elapsed)
    if elapsed >= STUTTER then
        frames.stutters = frames.stutters + 1
        if inFrame >= 20 then frames.mine = frames.mine + 1 end
        if elapsed > frames.worst then frames.worst = elapsed end
    end
    inFrame = 0
end

-- the game's own count for the whole addon, where this client has one
local function GameSays(lines)
    local p, metric = C_AddOnProfiler, Enum and Enum.AddOnProfilerMetric
    if not (p and p.GetAddOnMetric and metric) then return end
    local function Get(name)
        local ok, v = pcall(p.GetAddOnMetric, ADDON, metric[name])
        return ok and type(v) == "number" and v or nil
    end
    local average, peak = Get("RecentAverageTime"), Get("PeakTime")
    if average and peak then
        lines[#lines + 1] = string.format("The game's own count for Forever Lazy: %.2f ms a frame lately, %.1f ms at the worst.", average, peak)
    end
    local five, fifty = Get("CountTimeOver5Ms"), Get("CountTimeOver50Ms")
    if five and fifty then lines[#lines + 1] = string.format("Frames where it took over 5 ms: %d, over 50 ms: %d.", five, fifty) end
end

function addon.LagReport()
    local now = GetTime and GetTime() or 0
    local lines = { string.format("Forever Lazy %s, counted over %d minutes.", tostring(addon.version or ""), math.floor((now - (since or now)) / 60)) }
    lines[#lines + 1] = string.format("Stutters (a frame over %d ms): %d, the worst %d ms. Forever Lazy was busy in %d of them.",
        STUTTER * 1000, frames.stutters, math.floor(frames.worst * 1000), frames.mine)
    GameSays(lines)
    lines[#lines + 1] = ""
    local list = {}
    for what, j in pairs(jobs) do list[#list + 1] = { what = what, j = j } end
    table.sort(list, function(a, b) return a.j.worst > b.j.worst end)
    for _, e in ipairs(list) do
        lines[#lines + 1] = string.format("%s: worst %.1f ms, average %.1f ms, %d runs, %d over %d ms",
            e.what, e.j.worst, e.j.total / e.j.runs, e.j.runs, e.j.slow, SLOW)
    end
    if #list == 0 then lines[#lines + 1] = "Nothing timed yet." end
    return lines
end

local watch = CreateFrame("Frame")
watch:RegisterEvent("PLAYER_LOGIN")
watch:SetScript("OnUpdate", function(_, elapsed) addon.LagFrame(elapsed) end)
watch:SetScript("OnEvent", function()
    -- by now every file has had its say about these, so what is timed is what runs
    for name, what in pairs({ PlanRoute = "planning the route", PurgeDungeonStops = "plan tidy-up", Recompute = "arrow targets", RefreshPins = "route pins" }) do
        local fn = addon[name]
        if type(fn) == "function" then addon[name] = function(...) return addon.Timed(what, fn, ...) end end
    end
    addon.LagReset()
end)

local prev = addon.HandleExtraCommand
function addon:HandleExtraCommand(cmd, rest)
    if (cmd or ""):lower() == "lag" then
        if ((rest or ""):lower():gsub("%s", "")) == "reset" then
            addon.LagReset()
            addon.Print(L("counting again from now (/lazy lag shows it)"))
        elseif addon.ReportWindow then
            addon.ReportWindow(L("Forever Lazy: what costs time"), addon.LagReport())
        else
            for _, line in ipairs(addon.LagReport()) do addon.Print(line) end
        end
        return true
    end
    if prev then return prev(self, cmd, rest) end
end

-- reached the end of the file without an error (used by /lazy check)
do local ns2 = select(2, ...); if ns2 and ns2.addon then ns2.addon.loaded = ns2.addon.loaded or {}; ns2.addon.loaded["Perf.lua"] = true end end
