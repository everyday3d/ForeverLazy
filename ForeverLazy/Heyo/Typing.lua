-- Made from Heyo\Typing.lua by tools/sync_heyo.ps1: change it there, not here.
-- Heyo: who is typing. Two small rules, kept apart from the game so they can be tested.
-- Sending: tell the other player's Heyo "T1" while I type (at most every few seconds) and "T0" when I stop, send or clear.
-- Receiving: someone counts as typing for a few seconds after their last "T1".
local HOST, host = ...
host.Heyo = host.Heyo or { embedded = true, host = host }
local ns = host.Heyo
local ADDON = "Heyo"

local Typing = {}
ns.Typing = Typing

Typing.PREFIX = "Heyo"
Typing.REPEAT = 3        -- seconds between "still typing" messages
Typing.HOLD = 5          -- seconds someone stays "typing" after their last message

-- who is typing to me
function Typing.Note(state, key, on, now)
    state.heard = state.heard or {}
    state.heard[key] = on and (now + Typing.HOLD) or nil
end
function Typing.Is(state, key, now)
    local untilT = state.heard and state.heard[key]
    return untilT ~= nil and now < untilT
end

-- what to send to someone, given whether I have text in the box now ("T1", "T0" or nil for nothing)
function Typing.Out(state, key, hasText, now)
    state.sent = state.sent or {}
    local s = state.sent[key]
    if hasText then
        if not s or now - s >= Typing.REPEAT then state.sent[key] = now; return "T1" end
        return nil
    end
    if s then state.sent[key] = nil; return "T0" end
    return nil
end
