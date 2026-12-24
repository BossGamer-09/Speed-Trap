--!nonstrict
-- Speed Trap violations besides speeding: red lights, driving on the pavement, the wrong way on a
-- freeway, weaving, and driving drunk. Each check only notices the act; the main script decides
-- whether a cop or camera saw it.
local U = require("speed_trap_util")
local C = U.C

local M = {}
local sin, cos, rad = math.sin, math.cos, math.rad

local state = {
    red_cool = 0, pave = 0, pave_cool = 0, wrong = 0, wrong_cool = 0,
    weave_flips = {}, weave_sign = 0, weave_cool = 0, last_heading = nil,
    shake = 0, drunk = false,
}

-- ------------------------------------------------------------------ red lights
-- A car beside or just ahead of you, facing your way, is waiting at a red light, and you go through
-- at speed: you ran it.
local red_scan_at = 0
local function red_light(mine, p, hdg, mps)
    if state.red_cool > 0 or mps < C.red_light_min_speed_mps or not U.guess_ready("stopped_at_lights") then
        return false
    end
    if U.clock < red_scan_at then
        return false
    end
    red_scan_at = U.clock + 0.3
    -- Cars driven by people within 12 m of you.
    for _, ped in ipairs(U.peds_near(p, 12, 16)) do
        local v = U.driven_by(ped)
        if v and v ~= mine then
            local ok, waiting = U.guess("stopped_at_lights", "h->b", v)
            if ok and waiting == true then
                local vh = U.heading(v)
                if vh and U.angle(vh, hdg) < 35 then
                    state.red_cool = C.red_light_cooldown_seconds
                    return true
                end
            end
        end
    end
    return false
end

-- ------------------------------------------------------------------ drunk

-- The drinking mods (The Big W) shake the gameplay camera while you're tipsy. A long, steady shake
-- while you drive counts as drunk. Other scripts can also say so: vise.events "speedtrap.drunk.v1"
-- with { drunk = true/false }.
local told_drunk = nil
local events = vise.events
if events and events.on then
    pcall(events.on, "speedtrap.drunk.v1", function(data)
        if type(data) == "table" and type(data.drunk) == "boolean" then
            told_drunk = data.drunk
        end
    end)
end

local function drunk_tick(dt)
    if told_drunk ~= nil then
        state.drunk = told_drunk
        return
    end
    if not C.detect_drunk then
        state.drunk = false
        return
    end
    local ok, shaking = U.guess("cam_shaking", "->b")
    if ok and shaking == true then
        state.shake = math.min(state.shake + dt, 60)
    else
        state.shake = math.max(0, state.shake - dt * 2)
    end
    state.drunk = state.shake >= C.drunk_shake_seconds
end

function M.drunk()
    return state.drunk
end

-- ------------------------------------------------------------------ the check

-- Returns a list of kinds noticed this tick: "red_light", "pavement", "wrong_way", "weaving".
-- road: { on_road, class }, node/node_heading: the closest road node.
function M.tick(dt, mine, p, road, node, node_heading)
    local found = {}
    drunk_tick(dt)
    state.red_cool = math.max(0, state.red_cool - dt)
    state.pave_cool = math.max(0, state.pave_cool - dt)
    state.wrong_cool = math.max(0, state.wrong_cool - dt)
    state.weave_cool = math.max(0, state.weave_cool - dt)

    local mps = U.speed(mine)
    local hdg = U.heading(mine)
    if not hdg then
        return found
    end

    if C.red_lights and red_light(mine, p, hdg, mps) then
        table.insert(found, "red_light")
    end

    -- Off the road but right beside one, at speed: the pavement.
    if C.pavement and node and not road.on_road and mps > C.pavement_min_speed_mps and U.dist2d(node, p) < 18 then
        state.pave += dt
        if state.pave >= 1.5 and state.pave_cool <= 0 then
            state.pave, state.pave_cool = 0, 20
            table.insert(found, "pavement")
        end
    else
        state.pave = 0
    end

    -- Freeways are split by direction, so the node heading is the traffic's direction.
    if C.wrong_way and node_heading and road.on_road and road.class == "freeway" and mps > 10
        and U.angle(node_heading, hdg) > 150 then
        state.wrong += dt
        if state.wrong >= 2.5 and state.wrong_cool <= 0 then
            state.wrong, state.wrong_cool = 0, 30
            table.insert(found, "wrong_way")
        end
    else
        state.wrong = 0
    end

    -- Weaving: sharp left-right-left steering at speed.
    if C.weaving and state.last_heading and dt > 0 then
        local d = ((hdg - state.last_heading + 540) % 360) - 180
        local rate = d / dt
        if mps > C.weave_min_speed_mps and math.abs(rate) > C.weave_turn_rate then
            local sign = if rate > 0 then 1 else -1
            if sign ~= state.weave_sign then
                state.weave_sign = sign
                table.insert(state.weave_flips, U.clock)
            end
        end
        while #state.weave_flips > 0 and U.clock - state.weave_flips[1] > C.weave_window_seconds do
            table.remove(state.weave_flips, 1)
        end
        if #state.weave_flips >= C.weave_flips and state.weave_cool <= 0 then
            state.weave_flips, state.weave_cool = {}, 25
            table.insert(found, "weaving")
        end
    end
    state.last_heading = hdg
    return found
end

function M.reset()
    state.last_heading = nil
    state.weave_flips = {}
    state.pave, state.wrong = 0, 0
end

return M
