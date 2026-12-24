--!nonstrict
-- Speed Trap radar detector display: a dash unit drawn on screen while you own the detector, it's on
-- and you're driving. Your speed sits in a box (red during an alert); an arrow points to the radar
-- (front, rear, left or right of your car); the band and frequency show; and a 10-bar meter fills as
-- you get closer. Original design. Drawn as several small pictures, so nothing is redrawn per frame.
local U = require("speed_trap_util")
local C = U.C
local Canvas = require("speed_trap_canvas")

local M = {}

local SPRITE = "0x9F47B86CD5A28148"
local SPRITE_SIG = "u64,u32,f32,f32,f32,f32,f32,i32,i32,i32,i32,f32,f32,f32,f32->"
local BW, BH = 640, 176          -- the unit, in design pixels: screen on the left, wordmark on the right

local rgb = Canvas.rgb
local BODY, BEZEL, EDGE = rgb(22, 22, 25), rgb(34, 34, 38), rgb(10, 10, 12)
local SCREEN, BUTTON, BUTTON_TEXT = rgb(4, 4, 6), rgb(28, 28, 32), rgb(150, 205, 235)
local UNLIT = rgb(40, 40, 46)
local RED, AMBER, DIM, WHITE = rgb(225, 30, 30), rgb(255, 170, 30), rgb(70, 70, 78), rgb(245, 245, 245)
local BAR_COLORS = {
    rgb(120, 200, 90), rgb(150, 205, 80), rgb(190, 205, 60), rgb(225, 200, 45), rgb(245, 180, 40),
    rgb(250, 150, 35), rgb(250, 115, 35), rgb(245, 80, 35), rgb(235, 50, 35), rgb(225, 30, 30),
}

-- Bands: most patrol cars run K band, some Ka. Picked per car, so one car always shows the same.
local BANDS = {
    { band = "K", freq = "24.150GHZ" },
    { band = "KA", freq = "34.700GHZ" },
    { band = "KA", freq = "35.500GHZ" },
}

local pictures, broken = {}, false
local function picture(name, w, h, paint)
    local p = pictures[name]
    if p then
        return p
    end
    local c = Canvas.new(w, h)
    c:clear(0)
    paint(c)
    local ok, key = pcall(vise.gameui.picture_rgba, "st_rd_" .. name, w, h, c.pixels)
    if not ok or type(key) ~= "string" then
        U.log("detector picture refused: " .. tostring(key))
        broken = true
        return nil
    end
    p = { key = key, hash = vise.joaat("st_rd_" .. name), w = w, h = h }
    pictures[name] = p
    return p
end

-- ------------------------------------------------------------------ pictures

local function body(c)
    c:rect(0, 8, BW, BH - 8, EDGE)
    c:rect(4, 10, BW - 8, BH - 14, BODY)
    c:rect(16, 4, BW - 32, 8, BEZEL)          -- top lip
    c:rect(28, 18, 420, 112, EDGE)            -- screen surround
    c:rect(32, 22, 412, 104, SCREEN)
    -- Buttons under the screen.
    for i, label in ipairs({ "MUTE", "MENU", "CITY" }) do
        local x = 32 + (i - 1) * 140
        c:rect(x, 138, 132, 28, BUTTON)
        c:rect(x, 138, 132, 2, BEZEL)
        c:text(x + (132 - Canvas.text_width(label, 2)) / 2, 146, label, 2, BUTTON_TEXT)
    end
    -- Wordmark on the right-hand side.
    c:rect(456, 18, 2, 148, EDGE)
    local mark = "BG-RADAR"
    local mw = Canvas.text_width(mark, 3)
    c:text(458 + (BW - 466 - mw) / 2, 74, mark, 3, rgb(120, 120, 128))
end

local function speed_box(color)
    return function(c)
        c:frame(0, 0, 96, 88, 4, color)
    end
end

local function digit(d)
    return function(c)
        c:text(0, 0, tostring(d), 5, WHITE)
    end
end

local function label(text, scale, color)
    return function(c)
        c:text(0, 0, text, scale, color)
    end
end

-- A thick arrow pointing up, built from rows (head) and a shaft.
local function arrow_up(c)
    for row = 0, 27 do
        local half = row + 1
        c:rect(28 - half, row, half * 2, 1, RED)
    end
    c:rect(16, 28, 24, 44, RED)
end
local function arrow(dir)
    if dir == "up" then
        return 56, 72, arrow_up
    elseif dir == "down" then
        return 56, 72, function(c)
            for row = 0, 27 do
                local half = row + 1
                c:rect(28 - half, 71 - row, half * 2, 1, RED)
            end
            c:rect(16, 0, 24, 44, RED)
        end
    elseif dir == "left" then
        return 72, 56, function(c)
            for col = 0, 27 do
                local half = col + 1
                c:rect(col, 28 - half, 1, half * 2, RED)
            end
            c:rect(28, 16, 44, 24, RED)
        end
    end
    return 72, 56, function(c)
        for col = 0, 27 do
            local half = col + 1
            c:rect(71 - col, 28 - half, 1, half * 2, RED)
        end
        c:rect(0, 16, 44, 24, RED)
    end
end

local function bars(lit)
    return function(c)
        for i = 1, 10 do
            -- One row of LEDs: a solid block each, lit from the left as the signal grows.
            local x = (i - 1) * 18
            c:rect(x, 0, 14, 12, if i <= lit then BAR_COLORS[i] else UNLIT)
        end
    end
end

-- ------------------------------------------------------------------ state

local alert = nil       -- { dir, strength (0..1), band, seen_at }
local seen_at = -99     -- last time the display was asked for (driving with the detector on)
local speed_mph = 0

-- Bands by agency: sheriffs K, city and state police Ka (two Ka frequencies, picked per car).
local by_car, logged_models = {}, {}
local function band_for(cop)
    local cached = by_car[cop.veh]
    if cached then
        return cached
    end
    local who = U.officer(cop.driver)
    local sheriff = who ~= nil and who.agency == "sheriff"
    if who and not logged_models[who.name] then
        logged_models[who.name] = true
        U.log(string.format("detector: officer %s (%s) -> %s band", who.name, who.code, if sheriff then "K" else "Ka"))
    end
    local band = if sheriff then BANDS[1] elseif vise.joaat(tostring(cop.veh)) % 2 == 0 then BANDS[2] else BANDS[3]
    by_car[cop.veh] = band
    return band
end

-- Called from the radar scan (4 times a second) while driving with the detector on.
-- cop: the nearest radar car ({ veh, at, d }) or nil; reach: how far the detector picks up radar.
function M.update(cop, range, reach, me, p, mph)
    seen_at = U.clock
    speed_mph = mph
    if not cop or not cop.at or cop.d > reach then
        alert = nil
        return
    end
    -- Where the radar is relative to your car, from the game itself: x = to your right, y = ahead.
    -- (Doesn't depend on how this game counts headings.) Falls back to the heading if that fails.
    local ok, rx, ry = pcall(vise.native.call, "ENTITY::GET_OFFSET_FROM_ENTITY_GIVEN_WORLD_COORDS", "h,v3->v3",
        me, cop.at.x, cop.at.y, cop.at.z)
    local how = "offset"
    if not ok or type(rx) ~= "number" or type(ry) ~= "number" then
        how = "heading"
        local h = math.rad(U.heading(me) or 0)
        local dx, dy = cop.at.x - p.x, cop.at.y - p.y
        -- Forward (-sin h, cos h) and right (cos h, sin h) for GTA headings (0 north, counter-clockwise).
        rx = dx * math.cos(h) + dy * math.sin(h)
        ry = -dx * math.sin(h) + dy * math.cos(h)
    end
    local rel = math.deg(math.atan2(rx, ry))        -- -180..180: 0 ahead, positive = to your right
    local dir = if math.abs(rel) <= 50 then "up" elseif math.abs(rel) >= 130 then "down"
        elseif rel > 0 then "right" else "left"
    if not alert or alert.dir ~= dir then
        U.log(string.format("detector arrow %s (%s: right %.0f m, ahead %.0f m, %.0f deg, %.0f m away)",
            dir, how, rx, ry, rel, cop.d))
    end
    local near = range * 0.35
    local strength = math.clamp(1 - (cop.d - near) / math.max(1, reach - near), 0.05, 1)
    -- Strength rises at once but falls gently (at most 0.1 per update), so it fades as you pull away.
    if alert and alert.veh == cop.veh and strength < alert.strength then
        strength = math.max(strength, alert.strength - 0.1)
    end
    alert = { dir = dir, strength = strength, band = band_for(cop), seen_at = U.clock, veh = cop.veh }
end

-- The alert sound for the current signal: speed_trap/alert_<k|ka>_<1..3>.wav (1 weak .. 3 strong).
function M.alert_sound()
    if not alert or U.clock - alert.seen_at > 0.6 then
        return nil
    end
    local level = if alert.strength < 0.4 then 1 elseif alert.strength < 0.75 then 2 else 3
    return string.format("speed_trap/alert_%s_%d.wav", string.lower(alert.band.band), level)
end

-- ------------------------------------------------------------------ drawing

local aspect, aspect_at = 16 / 9, -99
local function put(p, px, py, cx, cy, unit)
    if not p then
        return
    end
    local ux = unit / aspect
    local x = cx + (px + p.w / 2 - BW / 2) * ux
    local y = cy + (py + p.h / 2 - BH / 2) * unit
    local ok, why = pcall(vise.native.call, SPRITE, SPRITE_SIG, p.key, p.hash, x, y, p.w * ux, p.h * unit, 0,
        255, 255, 255, 255, 0, 0, 1, 1)
    if not ok then
        broken = true
        U.log("detector drawing unavailable: " .. tostring(why))
    end
end

-- Picture names, made once so drawing each frame doesn't build new strings.
local DIGIT, DIGIT_NAME, LED_NAME = {}, {}, {}
for i = 0, 9 do
    DIGIT[i], DIGIT_NAME[i] = tostring(i), "d" .. i
end
for i = 0, 10 do
    LED_NAME[i] = "led" .. i
end
local ARROW_NAME = { up = "arrow_up", down = "arrow_down", left = "arrow_left", right = "arrow_right" }
local BAND_NAME, FREQ_NAME = {}, {}
for _, b in ipairs(BANDS) do
    BAND_NAME[b.band], FREQ_NAME[b.freq] = "band_" .. b.band, "freq_" .. b.freq
end

-- Every frame. (x, y): centre of the unit on screen (0..1); size: its height as a share of the screen.
-- preview: draw it with a sample alert even when you're not driving (for moving it on screen).
local SAMPLE = { dir = "up", strength = 0.7, band = BANDS[1] }
-- Pictures built ahead of time, one per frame, so the first alert doesn't build them all at once.
local warm_list = nil
local function warm_one()
    if not warm_list then
        warm_list = {
            function() return pictures.body or picture("body", BW, BH, body) end,
            function() return pictures.box_dim or picture("box_dim", 96, 88, speed_box(DIM)) end,
            function() return pictures.box_red or picture("box_red", 96, 88, speed_box(RED)) end,
            function() return pictures.ready or picture("ready", Canvas.text_width("READY", 4), 28, label("READY", 4, DIM)) end,
        }
        for i = 0, 9 do
            table.insert(warm_list, function() return pictures[DIGIT_NAME[i]] or picture(DIGIT_NAME[i], 25, 35, digit(DIGIT[i])) end)
        end
        for i = 0, 10 do
            table.insert(warm_list, function() return pictures[LED_NAME[i]] or picture(LED_NAME[i], 176, 12, bars(i)) end)
        end
        for dir, an in pairs(ARROW_NAME) do
            table.insert(warm_list, function()
                if pictures[an] then return pictures[an] end
                local w, h, paint = arrow(dir)
                return picture(an, w, h, paint)
            end)
        end
    end
    local f = table.remove(warm_list)
    if f then
        f()
    end
end

function M.draw(x, y, size, preview)
    if broken then
        return
    end
    if seen_at > -99 and (warm_list == nil or #warm_list > 0) then   -- only once the detector is in use
        warm_one()
    end
    if not preview and U.clock - seen_at > 0.6 then
        return
    end
    if U.clock - aspect_at > 5 then
        aspect_at = U.clock
        local ok, r = pcall(vise.native.call, "GRAPHICS::GET_SCREEN_ASPECT_RATIO", "->f32")
        if ok and type(r) == "number" and r >= 1 and r <= 5 then
            aspect = r
        end
    end
    local unit = size / BH
    local a = if preview then SAMPLE elseif alert and U.clock - alert.seen_at < 0.6 then alert else nil
    put(pictures.body or picture("body", BW, BH, body), 0, 0, x, y, unit)

    -- Your speed.
    local metric = U.metric()
    local n = math.clamp(math.floor((if metric then speed_mph * 1.609344 else speed_mph) + 0.5), 0, 999)
    local box = if a then "box_red" else "box_dim"
    put(pictures[box] or picture(box, 96, 88, speed_box(if a then RED else DIM)), 44, 30, x, y, unit)
    local count = if n >= 100 then 3 elseif n >= 10 then 2 else 1
    local dw = 30                                   -- one digit at scale 5, with its gap
    local left = 44 + (96 - (count * dw - 5)) / 2
    for i = 1, count do
        local d = math.floor(n / 10 ^ (count - i)) % 10
        local pd = pictures[DIGIT_NAME[d]] or picture(DIGIT_NAME[d], 25, 35, digit(DIGIT[d]))
        put(pd, left + (i - 1) * dw, 40, x, y, unit)
    end
    local u = if metric then "KMH" else "MPH"
    local un = if metric then "uKMH" else "uMPH"
    local uw = Canvas.text_width(u, 2)
    put(pictures[un] or picture(un, uw, 14, label(u, 2, WHITE)), 44 + (96 - uw) / 2, 96, x, y, unit)

    if not a then
        put(pictures.ready or picture("ready", Canvas.text_width("READY", 4), 28, label("READY", 4, DIM)), 250, 60, x, y, unit)
        put(pictures[LED_NAME[0]] or picture(LED_NAME[0], 176, 12, bars(0)), 250, 106, x, y, unit)
        return
    end
    -- Strong signals flash the arrow.
    local show_arrow = a.strength < 0.8 or (U.clock * 4) % 1 < 0.6
    if show_arrow then
        local an = ARROW_NAME[a.dir]
        local pa = pictures[an]
        if not pa then
            local w, h, paint = arrow(a.dir)
            pa = picture(an, w, h, paint)
        end
        if pa then
            put(pa, 158 + (72 - pa.w) / 2, 30 + (88 - pa.h) / 2, x, y, unit)
        end
    end
    local bn, fn = BAND_NAME[a.band.band], FREQ_NAME[a.band.freq]
    put(pictures[bn] or picture(bn, Canvas.text_width(a.band.band, 5), 35, label(a.band.band, 5, RED)), 250, 30, x, y, unit)
    put(pictures[fn] or picture(fn, Canvas.text_width(a.band.freq, 3), 21, label(a.band.freq, 3, AMBER)), 250, 76, x, y, unit)
    local lit = math.clamp(math.ceil(a.strength * 10), 1, 10)
    put(pictures[LED_NAME[lit]] or picture(LED_NAME[lit], 176, 12, bars(lit)), 250, 106, x, y, unit)
end

-- Forget the current alert (used by the Fix stuck stop reset).
function M.reset()
    alert = nil
    table.clear(by_car)
end

function M.unload()
    for _, p in pairs(pictures) do
        pcall(vise.gameui.picture_release, p.key)
    end
    table.clear(pictures)
    table.clear(by_car)
end

return M
