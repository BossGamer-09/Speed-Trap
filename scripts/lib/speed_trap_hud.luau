--!nonstrict
-- Speed Trap on screen: the speed-limit sign by the minimap and the radar detector.
local U = require("speed_trap_util")
local C = U.C

local M = {}

-- ------------------------------------------------------------------ speed limit sign
-- A small speed-limit sign drawn on screen next to the minimap, the way navigation apps show one:
-- it doesn't show your speed, it changes colour instead. White while you're within the limit,
-- orange once you're over it, red once you're fast enough for a ticket.
-- US-style rectangle in mph; a round European sign when the game is set to metric.
-- The sign is a picture of our own (vise.gameui.picture_rgba), drawn each frame with the same VISE
-- sprite native Leonida Exchange uses for its on-screen money counter.
local Canvas = require("speed_trap_canvas")

local SPRITE = "0x9F47B86CD5A28148"
local SPRITE_SIG = "u64,u32,f32,f32,f32,f32,f32,i32,i32,i32,i32,f32,f32,f32,f32->"
local PW, PH = 128, 160

local sign = { want = nil, seen_at = -1, aspect = 16 / 9, aspect_at = -99, broken = false }
local pictures = {} -- name -> { key, hash }

local WHITE, BLACK = Canvas.rgb(255, 255, 255), Canvas.rgb(0, 0, 0)
local ORANGE, RED = Canvas.rgb(255, 150, 20), Canvas.rgb(220, 30, 30)
local RING = Canvas.rgb(200, 20, 20)

local function paint(number, state, zone, round)
    local c = Canvas.new(PW, PH)
    c:clear(0) -- transparent
    local fill = if state == "red" then RED elseif state == "orange" then ORANGE else WHITE
    local ink = if state == "red" then WHITE else BLACK
    local s = tostring(number)
    if round then
        c:disc(64, 64, 63, if state == "ok" then RING else WHITE)
        c:disc(64, 64, 52, fill)
        local scale = if #s >= 3 then 5 else 7
        local h = 7 * scale
        c:center(64 - h / 2, s, scale, ink)
        if zone then
            c:rect(14, 132, 100, 26, Canvas.rgb(255, 210, 0))
            c:center(138, if zone == "school" then "SCHOOL" else "WORK", 2, BLACK)
        end
    else
        c:rect(0, 0, PW, PH, BLACK)
        c:rect(4, 4, PW - 8, PH - 8, fill)
        c:frame(10, 10, PW - 20, PH - 20, 3, ink)
        local top = if zone == "school" then "SCHOOL" elseif zone == "work" then "WORK" else "SPEED"
        local bottom = if zone then "ZONE" else "LIMIT"
        c:center(22, top, 3, ink)
        c:center(48, bottom, 3, ink)
        local scale = if #s >= 3 then 5 else 8
        c:center(80 + (56 - 7 * scale) / 2, s, scale, ink)
    end
    return c
end

local function picture(number, state, zone, round)
    local name = string.format("st_sign_%s_%s_%s_%s", if round then "r" else "us", number, state, zone or "none")
    local p = pictures[name]
    if p then
        return p
    end
    local c = paint(number, state, zone, round)
    local ok, key = pcall(vise.gameui.picture_rgba, name, PW, PH, c.pixels)
    if not ok or type(key) ~= "string" then
        U.log("sign picture refused: " .. tostring(key))
        sign.broken = true
        return nil
    end
    p = { key = key, hash = vise.joaat(name) }
    pictures[name] = p
    return p
end

-- Called while driving on a road: what the sign should show this frame.
function M.sign(limit, mph, zone, orange_from, red_from)
    if C.hud_sign == "off" then
        return
    end
    local over = mph - limit
    local state = if over >= red_from then "red" elseif over >= orange_from then "orange" else "ok"
    local round = U.metric()
    local number = if round then math.floor(limit * 1.609344 / 5 + 0.5) * 5 else math.floor(limit + 0.5)
    local key = tostring(number) .. "/" .. tostring(zone)
    if key ~= sign.key then
        sign.key, sign.changed_at = key, U.clock
    end
    sign.want = { number = number, state = state, zone = zone, round = round }
    sign.seen_at = U.clock
end

function M.reset_sign()
    sign.want, sign.key = nil, nil
end

-- Every frame: draws the sign if one was asked for in the last half second.
-- smart: only for a few seconds after the limit changes, and while you're over it.
-- pulse: a red sign gently grows and shrinks.
-- preview: draw a sample sign even when you're not driving (for moving it on screen).
function M.draw(x, y, size, smart, pulse, preview)
    local w = sign.want
    if preview then
        w = { number = if U.metric() then 70 else 45, state = "ok", zone = nil, round = U.metric() }
        smart, pulse = false, false
    elseif not w or sign.broken or U.clock - sign.seen_at > 0.5 then
        return
    end
    if smart and w.state == "ok" and U.clock - (sign.changed_at or -99) > (C.sign_show_seconds or 6) then
        return
    end
    if pulse and w.state == "red" then
        size *= 1 + 0.08 * math.sin(U.clock * 2 * math.pi * 1.6)
    end
    if U.clock - sign.aspect_at > 5 then
        sign.aspect_at = U.clock
        local ok, r = pcall(vise.native.call, "GRAPHICS::GET_SCREEN_ASPECT_RATIO", "->f32")
        if ok and type(r) == "number" and r >= 1 and r <= 5 then
            sign.aspect = r
        end
    end
    -- Remembered on the sign state, so a frame with no change does no string work.
    local p = w.pic
    if not p then
        p = picture(w.number, w.state, w.zone, w.round)
        w.pic = p
    end
    if not p then
        return
    end
    local h = size
    local wd = size * (PW / PH) / sign.aspect
    local ok, why = pcall(vise.native.call, SPRITE, SPRITE_SIG, p.key, p.hash, x, y, wd, h, 0,
        255, 255, 255, 255, 0, 0, 1, 1)
    if not ok then
        sign.broken = true
        U.log("sign drawing unavailable: " .. tostring(why))
    end
end

function M.unload_sign()
    for _, p in pairs(pictures) do
        pcall(vise.gameui.picture_release, p.key)
    end
    table.clear(pictures)
end

-- ------------------------------------------------------------------ radar detector

local det = {
    owned = U.load("detector_owned", false),
    on = U.load("detector_on", true),
    beep_at = 0,
}

function M.detector_owned()
    return det.owned
end
function M.detector_on()
    return det.owned and det.on
end
function M.set_detector_on(v)
    det.on = v
    U.save("detector_on", v)
end
function M.give_detector(v)
    det.owned = v
    U.save("detector_owned", v)
end

-- `nearest` is the distance to the closest radar unit (nil if none), `range` is the radar's range.
-- sound: the alert file to play (by band and strength), or nil for the plain beep.
function M.detector_tick(nearest, range, at, has_display, sound, reach)
    if not M.detector_on() or nearest == nil then
        return
    end
    reach = reach or range * C.detector_range_multiplier
    if nearest > reach then
        return
    end
    -- Beeps faster the closer you are.
    local gap = 0.25 + 1.75 * math.clamp((nearest - range * 0.5) / (reach - range * 0.5), 0, 1)
    if U.clock < det.beep_at then
        return
    end
    det.beep_at = U.clock + gap
    U.sound(sound or "speed_trap/radar_beep.wav", at, C.detector_volume)
    if gap > 1.5 and not has_display then
        U.banner("RADAR DETECTOR: police radar ahead", 1.5)
    end
end

-- ------------------------------------------------------------------ ticket messages

return M
