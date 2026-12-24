--!nonstrict
-- Speed Trap witnesses: people on foot or in other cars near you may call the police when you speed
-- or drive recklessly past them. A call comes in after a short delay and turns into a mailed bill,
-- a lookout for your car, or (for reckless driving) a wanted star.
local U = require("speed_trap_util")
local C = U.C

local M = {}

local told = {}      -- ped handle -> clock until which it won't call again
local calls = {}     -- pending calls: { at, kind, mph, limit, over }
local scan_at, cool = 0, 0

-- Living people near p (not the player).
local function people_near(p, radius, me)
    local out = {}
    for _, ped in ipairs(U.peds_near(p, radius, 48)) do
        if ped ~= me
            and U.N("PED::IS_PED_HUMAN", "h->b", ped) == true
            and U.N("PED::IS_PED_A_PLAYER", "h->b", ped) ~= true
            and U.N("PED::IS_PED_DEAD_OR_DYING", "h,b->b", ped, true) ~= true then
            table.insert(out, ped)
        end
    end
    return out
end

-- kind: "speeding" or "reckless" (nil when you're driving fine). Returns a call that has come in, or nil.
function M.tick(dt, p, me, kind, mph, limit, over)
    cool = math.max(0, cool - dt)
    -- Calls that have come in.
    for i, call in ipairs(calls) do
        if U.clock >= call.at then
            table.remove(calls, i)
            cool = C.witness_cooldown_seconds   -- counted from when the call comes in
            return call
        end
    end
    if not C.witnesses or not kind or cool > 0 or #calls > 0 or U.clock < scan_at then
        return nil
    end
    scan_at = U.clock + 0.5
    local chance = if kind == "reckless" then C.witness_reckless_chance else C.witness_speeding_chance
    if U.is_night() then
        chance *= C.witness_night_factor
    end
    local people = people_near(p, C.witness_radius_m, me)
    for _, ped in ipairs(people) do
        if (told[ped] or 0) < U.clock then
            told[ped] = U.clock + 60
            if math.random() < chance then
                cool = C.witness_cooldown_seconds
                local delay = C.witness_delay_min + math.random() * (C.witness_delay_max - C.witness_delay_min)
                table.insert(calls, { at = U.clock + delay, kind = kind, mph = mph, limit = limit, over = over,
                    where = { x = p.x, y = p.y, z = p.z } })
                U.dbg(string.format("a witness is calling it in (%s), %d people nearby", kind, #people))
                return nil
            end
        end
    end
    -- Forget people long gone.
    for ped, untilc in pairs(told) do
        if untilc < U.clock then
            told[ped] = nil
        end
    end
    return nil
end

function M.clear()
    calls = {}
end

return M
