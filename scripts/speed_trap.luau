--!nonstrict
-- Speed Trap v2.6.1 - traffic law for GTA VI single player.
-- Runs on VISE 0.9.7 (Luau) for build 1.0.2.1. Settings: scripts/lib/speed_trap_config.luau and the
-- "Speed Trap" window in the VISE menu (F10).
--
--   * Police run radar (more reach on freeways, fewer at night, stricter in rain).
--   * Warnings for 1-5 mph over, tickets above that, reckless driving at 40+ over.
--   * Traffic stops (lights, pull over, officer, sobriety test) or bills taken from your bank.
--   * Licence points, suspensions, repeat-offender fines, warrants for unpaid tickets, known cars.
--   * School and work zones, speed and red-light cameras, toll points and toll roads.
--   * Red lights, pavement driving, wrong way, weaving, drunk driving.
--   * Witnesses who call your driving in: a patrol car is sent and police look out for your car
--     (witnesses never fine you). Paused during missions and cutscenes.
--   * A grace period after a citation, so the next cop down the road doesn't ticket you again.
--   * Speed-limit sign by the minimap (white / orange / red), radar detector (illegal), unmarked cars.
--   * Parked radar units on freeway shoulders (optional); lookout search area on the map.
--   * Notices as the game's notice card, ticket history, contesting tickets, traffic school, insurance.
--   * "Traffic Court" phone app (page 2 of the phone home screen): licence, tickets, notices, road,
--     zones, shop and options. Record notices arriving together are merged into one card per sender.
-- Natives are only called from vise.on_tick; menu buttons queue a request for the next tick.
-- Files: lib/speed_trap_*.luau (config, util, record, zones, violations, hud, witness, canvas,
-- screen, phone). Uses lib/game_ui.luau for hints when it is installed (optional).

local VERSION = "2.6.1"

local function need(name)
    local ok, m = pcall(require, name)
    if not ok or type(m) ~= "table" then
        vise.log("[SpeedTrap] ERROR: could not load scripts/lib/" .. name .. ".luau: " .. tostring(m))
        return nil
    end
    return m
end
local U = need("speed_trap_util")
local R = U and need("speed_trap_record")
local Z = R and need("speed_trap_zones")
local V = Z and need("speed_trap_violations")
local HUD = V and need("speed_trap_hud")
if not HUD then
    return
end
-- The phone app is optional: the rest works without it.
local PhoneApp = need("speed_trap_phone")
local Witness = need("speed_trap_witness")
local Radar = need("speed_trap_radar")   -- the detector's dash display (optional)

local C, H = U.C, U.H
local N, guess, log, dbg = U.N, U.guess, U.log, U.dbg
local valid, exists, pos, dist = U.valid, U.exists, U.pos, U.dist
local speed_text, money = U.speed_text, U.money

local BANK, WALLET = 0x545AA73A, 0x96F2DE61
local DRIVER_SEAT = -1
local WANDER_STYLE = 1065091
local SCAN_STEP = 0.25
local floor, sin, cos, rad, random = math.floor, math.sin, math.cos, math.rad, math.random

-- ------------------------------------------------------------------ settings and stats

local opt = {
    enabled = U.load("enabled", C.enabled ~= false),
    stop_chance = U.load("stop_chance", C.traffic_stop_chance),
    ticket_from = U.load("ticket_from", C.ticket_from_mph),
    spawn_units = U.load("spawn_units", C.spawn_radar_units == true),
    sign_x = U.load("sign2_x", C.sign_x),
    sign_y = U.load("sign2_y", C.sign_y),
    sign_size = U.load("sign2_size", C.sign_size),
    sign_smart = U.load("sign_smart", C.sign_smart == true),
    sign_on = U.load("sign_on", C.hud_sign ~= "off"),
    units = U.load("units", 0),
    notices = U.load("notice_mode", 0),
    detector_display = U.load("detector_display", C.detector_display ~= false),
    detector_x = U.load("detector_x", C.detector_x),
    detector_y = U.load("detector_y", C.detector_y),
    detector_size = U.load("detector_size", C.detector_size),
    sign_pulse = U.load("sign_pulse", C.sign_pulse ~= false),
    witness_dispatch = U.load("witness_dispatch", C.witness_dispatch ~= false),
    wanted = U.load("wanted_stars", C.wanted_stars ~= false),
}
local stats = {
    tickets = U.load("tickets", 0),
    stops = U.load("stops", 0),
    bills = U.load("bills", 0),
    warnings = U.load("warnings", 0),
    paid = U.load("paid", 0),
    tolls = U.load("tolls", 0),
    evaded = U.load("evaded", 0),
    worst_over = U.load("worst_over", 0),
}
local owed_evade = U.load("owed_evade", 0)

local function save_stats()
    for k, v in pairs(stats) do
        U.save(k, v)
    end
    U.save("owed_evade", owed_evade)
end

-- ------------------------------------------------------------------ money

-- Takes `amount` from the bank, or from cash before the story opens a bank account. What can't be
-- taken goes on the unpaid balance (and may bring a warrant).
local function charge(amount)
    local n = floor(amount + 0.5)
    if n <= 0 then
        return true, "nothing"
    end
    local ok, balance = pcall(vise.native.call, "VISE::_ADD_CASH", "u32,i64->i64", BANK, -n)
    if ok and type(balance) == "number" and balance >= 0 then
        log(string.format("charged %d to the bank, balance %d", n, balance))
        return true, "bank"
    end
    if ok and balance ~= -1 then
        log("ambiguous bank reply " .. tostring(balance) .. ": not retried")
        return true, "bank"
    end
    local okw, cash = pcall(vise.native.call, "VISE::_ADD_CASH", "u32,i64->i64", WALLET, -n)
    if okw and type(cash) == "number" and cash >= 0 then
        log(string.format("charged %d in cash, cash %d", n, cash))
        return true, "cash"
    end
    R.add_unpaid(n)
    log(string.format("could not charge %d (bank %s, cash %s): unpaid", n, tostring(balance), tostring(cash)))
    return false, "unpaid"
end

-- Pays money back into the bank (a dismissed ticket).
local function credit(amount)
    local n = floor(amount + 0.5)
    if n <= 0 then
        return true
    end
    local ok, balance = pcall(vise.native.call, "VISE::_ADD_CASH", "u32,i64->i64", BANK, n)
    log(string.format("refunded %d to the bank: %s", n, tostring(balance)))
    return ok
end

local function pay_text(where, fine)
    if where == "bank" then
        return money(fine) .. " was charged to your bank account."
    elseif where == "cash" then
        return money(fine) .. " was taken from your cash (no bank account yet)."
    end
    return money(fine) .. " was added to your unpaid tickets."
end

local unpaid_retry = 60
local function retry_unpaid(dt)
    -- With a warrant out, only a stop (or the menu) collects.
    if R.unpaid() <= 0 or R.warrant() then
        return
    end
    unpaid_retry -= dt
    if unpaid_retry > 0 then
        return
    end
    unpaid_retry = 120
    local owed = R.clear_unpaid()
    local ok = charge(owed)
    if ok then
        stats.paid += owed
        save_stats()
        U.text("Leonida Traffic Court", money(owed) .. " unpaid tickets taken from your account.")
    end
end

-- ------------------------------------------------------------------ fines

local SPEED_KINDS = { speeding = true, reckless = true, school = true, work = true, camera = true }

-- off: { kind, over, zone, extras = { kind... } }
local function fine_for(off)
    local f = 0
    if SPEED_KINDS[off.kind] and (off.over or 0) > 0 then
        f += C.fine_base + off.over * C.fine_per_mph_over
        if off.over >= C.reckless_from_mph then
            f *= C.reckless_multiplier
        end
    end
    if off.kind ~= "camera" then
        f += C.fines[off.kind] or 0
    end
    for _, k in ipairs(off.extras or {}) do
        f += C.fines[k] or 0
    end
    f *= Z.fine_multiplier(off.zone)
    f *= R.repeat_multiplier()
    f += owed_evade
    return math.min(C.fine_cap, floor(f / 5 + 0.5) * 5)
end

-- The licence-points kind for an offence: zone speeding has its own.
local function record_kind(off)
    if off.kind == "speeding" and (off.zone == "school" or off.zone == "work") then
        return off.zone
    end
    return off.kind
end

local function describe(off)
    local s = R.label(record_kind(off))
    if off.mph and off.limit and SPEED_KINDS[off.kind] then
        s ..= string.format(": %s in a %s zone", speed_text(off.mph), speed_text(off.limit))
    end
    return s
end

local function note_over(off)
    if off.over and off.over > stats.worst_over then
        stats.worst_over = floor(off.over)
    end
end

-- ------------------------------------------------------------------ the road under you

local road = {
    base = C.default_limit_mph, limit = C.default_limit_mph, class = "unknown", name = nil, zone = nil,
    at = -99, on_road = false, node = nil, node_heading = nil,
}

local function read_label(hash)
    if hash == nil or hash == 0 then
        return nil
    end
    local b = buffer.create(128)
    local len = N("VISE::_GET_TEXT_LABEL", "u32,buf,i32->i32", U.u32(hash), b, 127)
    if type(len) ~= "number" or len <= 0 then
        return nil
    end
    return buffer.readstring(b, 0, math.min(len, 127))
end

local function class_of(name)
    if not name then
        return nil
    end
    local s = " " .. string.lower(name) .. " "
    for _, rule in ipairs(C.road_keywords) do
        for _, w in ipairs(rule.words) do
            if string.find(s, w, 1, true) then
                return rule.class
            end
        end
    end
    return "city"
end

-- Whole multiples of 5 between 15 and 85 are read as mph; other values as metres per second.
local function native_limit(p)
    local ok, v = guess("road_speed_limit", "v3->f32", p.x, p.y, p.z)
    if not ok or type(v) ~= "number" or v ~= v then
        return nil
    end
    dbg(string.format("road speed limit raw %.3f", v))
    if v >= 15 and v <= 85 and math.abs(v - floor(v / 5 + 0.5) * 5) < 0.01 then
        return v
    end
    if v >= 4 and v <= 45 then
        return floor(v * U.MPS_TO_MPH / 5 + 0.5) * 5
    end
    return nil
end

local function update_road(p)
    if U.clock - road.at < 0.5 then
        return
    end
    road.at = U.clock
    local node, nh = U.closest_node(p)
    road.node, road.node_heading = node, nh
    road.on_road = node ~= nil and math.abs(node.z - p.z) < 6 and N("PATH::IS_POINT_ON_ROAD", "v3->b", p.x, p.y, p.z) ~= false
    if not road.on_road then
        return
    end
    local name = nil
    local hs, hc = buffer.create(4), buffer.create(4)
    if guess("street_name", "v3,buf,buf->", p.x, p.y, p.z, hs, hc) then
        name = read_label(buffer.readu32(hs, 0))
    end
    local class = class_of(name) or road.class
    local limit = native_limit(p)
    if limit == nil then
        limit = C.limits_mph[class] or C.default_limit_mph
    elseif limit >= 60 and name == nil then
        class = "freeway"
    end
    if name ~= road.name then
        dbg(string.format("road %s -> class %s, limit %d", tostring(name), class, limit))
    end
    road.name, road.class, road.base = name, class, limit
    road.zone, road.limit = Z.limit_at(p, limit)
end

-- cached: true in the menu, which must not call natives.
local function ticket_threshold(cached)
    local t = opt.ticket_from
    if (if cached then U.wet_now else U.is_wet()) then
        t -= C.wet_ticket_drop_mph
    end
    return math.max(C.warn_from_mph, t)
end

-- ------------------------------------------------------------------ police

local cop_groups = nil
local function is_cop(ped)
    if not exists(ped) or ped == H.player_ped() then
        return false
    end
    local ok, yes = guess("is_ped_a_cop", "h->b", ped)
    if ok and yes == true then
        return true
    end
    if cop_groups == nil then
        cop_groups = {}
        for _, g in ipairs(C.police_groups) do
            cop_groups[U.u32(vise.joaat(g))] = true
        end
    end
    local group = N("PED::GET_PED_RELATIONSHIP_GROUP_HASH", "h->u32", ped)
    return group ~= nil and cop_groups[U.u32(group)] == true
end

local seen = {}       -- vehicle -> { at, cop, driver }
local radar_roll = {} -- vehicle -> whether this unit runs radar (some don't at night)
local units = {}      -- parked radar units we made: { veh, at }

local function unit_of(veh)
    for _, u in ipairs(units) do
        if u.veh == veh then
            return u
        end
    end
    return nil
end

-- Unmarked cars: a share of police cars (and of our parked units) the radar detector can't see.
local unmarked_roll = {}
local function unmarked(v)
    if unmarked_roll[v] == nil then
        local u = unit_of(v)
        unmarked_roll[v] = if u then u.unmarked == true else random() < C.unmarked_share
    end
    return unmarked_roll[v]
end

local rolls_reset_at = 600
-- This car's speed gear: "off", "constant", "instant" or "laser" (see radar_setups in the config).
local function radar_mode(v, driver)
    if U.clock > rolls_reset_at then
        rolls_reset_at = U.clock + 600
        table.clear(radar_roll)
        table.clear(unmarked_roll)
    end
    local mode = radar_roll[v]
    if mode then
        return mode
    end
    if unit_of(v) then
        mode = "constant"                               -- the mod's own radar units
    else
        local who = U.officer(driver)
        local shares = (C.radar_setups or {})[who and who.agency or "police"]
            or { off = 0.3, constant = 0.35, instant = 0.25, laser = 0.1 }
        local r, acc = random(), 0
        mode = "off"
        for _, m in ipairs({ "constant", "instant", "laser", "off" }) do
            acc += shares[m] or 0
            if r < acc then
                mode = m
                break
            end
        end
        if mode ~= "off" and U.is_night() and random() >= C.night_radar_share then
            mode = "off"
        end
        if (mode == "constant" or mode == "instant") and road.class == "freeway" and random() < (C.freeway_laser_share or 0) then
            mode = "laser"
        end
        log(string.format("patrol car radar: %s (%s)", mode, if who then who.agency .. " " .. who.code else "unknown officer"))
    end
    radar_roll[v] = mode
    return mode
end

-- Can the radar detector hear this car right now? Constant-on always; instant-on only during a burst
-- (fired at other traffic now and then, or at you); laser and no-radar cars never.
local burst_until = {}
local function on_air(cop, range, firing_at_you)
    if cop.unmarked or not cop.radar then
        return false
    end
    local mode = cop.mode
    if mode == "constant" then
        return true
    elseif mode ~= "instant" then
        return false
    end
    if (burst_until[cop.veh] or 0) > U.clock then
        return true
    end
    -- Officers fire at traffic around them now and then (heard wherever you are in reach), and hold
    -- the trigger longer while tracking you.
    local fire = firing_at_you or random() < (C.instant_burst_chance_per_second or 0.08) * SCAN_STEP
    if fire then
        local b = if firing_at_you then (C.instant_track_seconds or { 6, 10 }) else (C.instant_burst_seconds or { 1.2, 2.5 })
        burst_until[cop.veh] = U.clock + b[1] + random() * (b[2] - b[1])
        return true
    end
    return false
end

-- Police cars within `range` of p: { veh, driver?, at, d, radar }.
-- Found through people: every ped near you is checked once in a while for being a cop, and a cop
-- in a driver's seat is a police car. (GET_CLOSEST_VEHICLE with wide searches crashed the game.)
-- Patrol cars the detector has picked up: followed by their own position until out of reach.
local tracked = {}       -- vehicle -> driver
local sweep_at = 0.0
-- Police cars near p, nearest first. near: the radius scanned every call. far (optional): the
-- detector's reach, swept for new cars once a second; cars found are then tracked cheaply.
local function police_near(p, range, mine, far)
    local found, list = {}, {}
    local limit = math.max(range, far or 0)
    local function add(v, driver)
        if not valid(v) or found[v] or v == mine then
            return
        end
        found[v] = true
        local vp = pos(v)
        local d = vp and dist(vp, p)
        if far and tracked[v] and (not d or d > limit * 1.1) then
            tracked[v] = nil
        end
        if d and d <= limit then
            local mode = radar_mode(v, driver)
            table.insert(list, { veh = v, driver = driver, at = vp, d = d, radar = mode ~= "off", mode = mode, unmarked = unmarked(v) })
        end
    end
    local radius, cap = range, 64
    if far and far > range and U.clock >= sweep_at then
        sweep_at = U.clock + 1.0
        radius, cap = far, 120
    end
    for _, ped in ipairs(U.peds_near(p, radius, cap)) do
        local s = seen[ped]
        if s == nil or U.clock - s.at > 4 then
            s = { at = U.clock, cop = is_cop(ped) }
            seen[ped] = s
        end
        if s.cop then
            local v = U.driven_by(ped)
            if v then
                add(v, ped)
                if far and v ~= mine then
                    tracked[v] = ped
                end
            end
        end
    end
    if far then
        -- A car stays on the detector while it exists and is in reach, even if its officer gets out
        -- (radar keeps running in a parked patrol car).
        for v, driver in pairs(tracked) do
            if valid(v) then
                add(v, driver)
            else
                tracked[v] = nil
            end
        end
    end
    for _, u in ipairs(units) do
        add(u.veh, nil)
    end
    -- Forget peds not seen for a while.
    for ped, s in pairs(seen) do
        if U.clock - s.at > 30 then
            seen[ped] = nil
        end
    end
    table.sort(list, function(a, b) return a.d < b.d end)
    return list
end

local function sees(cop_veh, mine)
    local ok, yes = guess("line_of_sight", "h,h,i32->b", cop_veh, mine, 17)
    if not ok then
        return true
    end
    return yes ~= false
end

local function manned(cop)
    return cop.driver ~= nil and N("PED::IS_PED_SITTING_IN_VEHICLE", "h,h->b", cop.driver, cop.veh) == true
end

local function siren(veh, on)
    if valid(veh) then
        guess("siren", "h,b->", veh, on)
    end
end

-- Wanted stars. PLAYER::VI_RAISE_PLAYER_WANTED_LEVEL (not in VISE's name list, so called by hash) sets
-- the level exactly, and GET/CLEAR_PLAYER_WANTED_LEVEL take the player's ped. All three tested in free
-- roam on 2026-12-23: 0 -> 1, 0 -> 2, 2 -> 1, clear -> 0.
local RAISE_WANTED = "0x88C97E5E37D82C5F"
local wanted_check = nil   -- { at, why, before }: logs the level a second after it was set
local st_stars = 0   -- the level Speed Trap last set; 0 when the stars aren't ours
local function wanted_level()
    local okw, level = H.get_wanted_level(H.player_ped())
    return if okw and type(level) == "number" then level else 0
end

-- Raises the wanted level to `level` stars (never lowers it).
local function wanted(level, why)
    if level <= 0 or not opt.wanted then
        return
    end
    local before = wanted_level()
    if before >= level then
        log(string.format("wanted (%s): already %d stars", tostring(why), before))
        return
    end
    local ok, err = pcall(vise.native.call, RAISE_WANTED, "h,i32->", H.player_ped(), math.min(level, 5))
    if not ok then
        log(string.format("wanted (%s): refused: %s", tostring(why), tostring(err)))
        return
    end
    -- The game shows the new level from the next frame on, so it is checked a second later.
    st_stars = math.min(level, 5)
    wanted_check = { at = U.clock + 1, why = why, before = before }
end

-- Clears the stars once you've dealt with the police (pulled over and took the ticket), when Speed
-- Trap started this wanted level. The game often adds a star on its own while police chase you, so
-- the whole level is cleared, not only the stars Speed Trap gave.
local function clear_wanted(why)
    if st_stars <= 0 then
        return
    end
    local level = wanted_level()
    if level > 0 then
        N("PLAYER::CLEAR_PLAYER_WANTED_LEVEL", "h->", H.player_ped())
        log(string.format("wanted cleared (%s): was %d, now %d", why, level, wanted_level()))
    end
    st_stars = 0
end

-- ------------------------------------------------------------------ outcomes

local cooldown, warn_cooldown = 0.0, 0.0
-- After a citation other police leave you alone for a while, unless you go much faster than you were
-- cited for or do something else serious (reckless driving, warrant, suspended licence, DUI).
local grace_until, grace_over = -1, 0
local function start_grace(off)
    grace_until = U.clock + C.ticket_grace_seconds
    grace_over = math.max(0, off.over or 0)
end
local function in_grace(off)
    if U.clock >= grace_until or off.force then
        return false
    end
    local k = off.kind
    if k == "reckless" or k == "warrant" or k == "suspended" or k == "dui" or k == "evading" then
        return false
    end
    return (off.over or 0) < grace_over + C.ticket_grace_extra_mph
end
local stop = nil
local my_model = nil

local function mail(off, who)
    start_grace(off)
    off.zone = off.zone or road.zone
    local fine = fine_for(off) + C.mail_bill_fee
    owed_evade = 0
    local paid, where = charge(fine)
    if paid then
        stats.paid += fine
    end
    stats.tickets += 1
    stats.bills += 1
    note_over(off)
    local pts = R.add({ kind = record_kind(off), fine = fine, mph = off.mph, limit = off.limit, over = off.over,
        where = road.name, how = who, paid = where }, my_model)
    save_stats()
    cooldown = C.cooldown_seconds
    U.sound("speed_trap/ticket.wav", pos(H.player_ped()))
    U.text("Leonida Traffic Court", string.format("%s caught you. %s. %s%s", who, describe(off), pay_text(where, fine),
        if pts > 0 then string.format(" +%d points.", pts) else ""))
    log(string.format("bill: %s, fine %d (%s), %d points", record_kind(off), fine, where, pts))
end

local function warning(off, how)
    stats.warnings += 1
    R.add({ kind = "warning", fine = 0, mph = off.mph, limit = off.limit, over = off.over, where = road.name, how = how }, my_model)
    save_stats()
    warn_cooldown = C.warning_cooldown_seconds
    U.text("Leonida Police", string.format("WARNING: %s. No fine this time.", describe(off)))
    log("warning: " .. describe(off))
end

local function reckless(off, cop)
    off.kind = "reckless"
    mail(off, if cop then "A police officer" else "Highway Patrol")
    wanted(C.reckless_wanted_level, "reckless stop")
end

-- A map blip on the patrol car pulling you over, moved with it every frame (the same coords blip and
-- SET_BLIP_COORDS RydeME used; a blip tied to the entity would need guessed arguments).
local OFFICER_STYLE = 0x1857A152   -- BLIP_STYLE_OBJECTIVE
local officer_blip = nil
local function remove_officer_blip()
    if officer_blip then
        local b = buffer.create(4)
        buffer.writei32(b, 0, officer_blip)
        N("MAP::REMOVE_BLIP", "buf->", b)
        officer_blip = nil
    end
end
local function update_officer_blip(veh)
    if not C.officer_blip then
        return
    end
    local q = pos(veh)
    if not q then
        return
    end
    if officer_blip then
        if N("MAP::SET_BLIP_COORDS", "i32,v3->b", officer_blip, q.x, q.y, q.z) ~= false then
            return
        end
        officer_blip = nil
    end
    local id = N("MAP::BLIP_ADD_FOR_COORDS", "u32,v3->i32", OFFICER_STYLE, q.x, q.y, q.z)
    if type(id) == "number" and id ~= 0 then
        officer_blip = id
    end
end

local function begin_stop(cop, off)
    off.zone = off.zone or road.zone
    stop = { veh = cop.veh, driver = cop.driver, off = off, phase = "lights", t = 0.0, still = 0.0, chasing = false }
    siren(cop.veh, true)
    stop.chasing = guess("chase", "h,h->", cop.driver, H.player_ped())
    N("PED::SET_PED_KEEP_TASK", "h,b->", cop.driver, true)
    N("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", cop.driver, true)
    cooldown = C.cooldown_seconds
    local why = if off.kind == "warrant" then "There's a warrant out for you."
        elseif off.kind == "suspended" then "Your licence is suspended."
        elseif off.kind == "known" then "Your car matches a plate on file."
        elseif off.kind == "dui" then "You're driving erratically."
        else describe(off) .. "."
    U.notify("Police", why .. " Pull over now.", 6)
    log(string.format("stop begins: %s, chase %s", off.kind, tostring(stop.chasing)))
end

local function release_cop(s)
    siren(s.veh, false)
    if exists(s.driver) then
        N("TASK::CLEAR_PED_TASKS", "h,b->", s.driver, false)
        N("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", s.driver, false)
        N("PED::SET_PED_KEEP_TASK", "h,b->", s.driver, false)
        if exists(s.veh) then
            if N("PED::IS_PED_SITTING_IN_VEHICLE", "h,h->b", s.driver, s.veh) == true then
                N("TASK::TASK_VEHICLE_DRIVE_WANDER", "h,h,f32,i32,b->", s.driver, s.veh, 20.0, WANDER_STYLE, false)
            else
                N("TASK::TASK_ENTER_VEHICLE", "h,h,i32,i32,f32,i32->", s.driver, s.veh, 20000, DRIVER_SEAT, 1.0, 0)
            end
        end
    end
end

local function end_stop(why)
    remove_officer_blip()
    if stop then
        release_cop(stop)
        log("stop ends: " .. why)
    end
    stop = nil
end

local function evade()
    stats.evaded += 1
    owed_evade += C.fines.evading
    R.add({ kind = "evading", fine = 0, where = road.name, how = "stop" }, my_model)
    save_stats()
    end_stop("evaded")
    wanted(C.evade_wanted_level, "evading")
    U.text("Leonida Police", "You fled an officer. " .. money(C.fines.evading) .. " fine, and police know your car.")
    cooldown = C.cooldown_seconds
end

local MOOD_KINDS = { speeding = true, weaving = true, red_light = true }

local function write_ticket(s)
    local off = s.off
    start_grace(off)
    off.extras = off.extras or {}
    local notes = {}
    -- What the officer finds at the window.
    if HUD.detector_on() then
        table.insert(off.extras, "detector")
        if random() < C.detector_confiscate_chance then
            HUD.give_detector(false)
            table.insert(notes, "Your radar detector was confiscated.")
        else
            table.insert(notes, "Radar detector fine added.")
        end
    end
    if R.suspended() and off.kind ~= "suspended" then
        table.insert(off.extras, "suspended")
    end
    if s.failed_test and off.kind ~= "dui" then
        table.insert(off.extras, "dui")
    end
    local owed = 0
    if R.warrant() or off.kind == "warrant" then
        owed = R.clear_unpaid()
        if off.kind ~= "warrant" then
            table.insert(off.extras, "warrant_fee")
        else
            off.extras_fee = C.fines.warrant_fee
        end
    end

    -- A known car with nothing else wrong: the plate check comes back clean.
    if off.kind == "known" and #off.extras == 0 and owed == 0 then
        R.cool_car(my_model)
        U.text("Leonida Police", "Checks out. You're free to go.")
        return
    end
    if off.kind == "known" then
        off.kind = off.extras[1]
        table.remove(off.extras, 1)
    end

    -- Officer mood.
    if MOOD_KINDS[off.kind] and #off.extras == 0 and owed == 0 and (off.over or 0) < C.reckless_from_mph then
        local chance = C.let_off_chance - R.points() * C.let_off_per_point
        if R.clean() then
            chance += C.let_off_clean_bonus
        end
        if random() < chance then
            stats.stops += 1
            stats.warnings += 1
            R.add({ kind = "warning", fine = 0, mph = off.mph, limit = off.limit, over = off.over, where = road.name, how = "stop" }, my_model)
            save_stats()
            U.text("Leonida Police", "WARNING: " .. describe(off) .. ". Let off this time.")
            log("let off with a warning")
            return
        end
    end

    local fine = fine_for(off) + owed + (off.extras_fee or 0)
    owed_evade = 0
    local paid, where = charge(fine)
    if paid then
        stats.paid += fine
    end
    stats.tickets += 1
    stats.stops += 1
    note_over(off)
    local pts = R.add({ kind = record_kind(off), fine = fine, mph = off.mph, limit = off.limit, over = off.over,
        where = road.name, how = "stop", paid = where, extras = table.concat(off.extras, ", ") }, my_model)
    for _, k in ipairs(off.extras) do
        if k ~= "warrant_fee" and k ~= "detector" then
            pts += R.add({ kind = k, fine = 0, where = road.name, how = "stop" }, my_model)
        end
    end
    save_stats()
    if off.kind == "warrant" or owed > 0 then
        table.insert(notes, money(owed) .. " in unpaid tickets was collected. The warrant is cleared.")
    end
    U.sound("speed_trap/ticket.wav", pos(H.player_ped()))
    local body = string.format("%s. Fine: %s. %s", describe(off), money(fine),
        if where == "unpaid" then "It's added to your unpaid tickets." else "It's been charged to your account.")
    if pts > 0 then
        body ..= string.format(" +%d points (%d total).", pts, R.points())
    end
    if #notes > 0 then
        body ..= " " .. table.concat(notes, " ")
    end
    U.text("Leonida Traffic Court", "CITATION: " .. body)
    log(string.format("ticket: %s +%s, fine %d (%s), %d points", off.kind, table.concat(off.extras, "/"), fine, where, pts))
end

-- Set further down, once the lookout and its map circle exist.
local dispatch_arrived = function() end

local function tick_stop(dt, player, mine, p)
    local s = stop
    s.t += dt
    if not exists(s.veh) or not exists(s.driver) or N("PED::IS_PED_DEAD_OR_DYING", "h,b->b", s.driver, true) == true then
        end_stop("officer gone")
        return
    end
    local cp = pos(s.veh)
    update_officer_blip(s.veh)
    local gap = if cp then dist(cp, p) else 9999
    local speed = if mine then U.speed(mine) else 0
    if s.dispatched then
        -- A patrol car sent by a witness call: on its way, so no evading yet.
        if gap <= C.witness_dispatch_arrive_m then
            s.dispatched, s.t = nil, 0
            dispatch_arrived()
            U.notify("Police", "Patrol car on you. Pull over now.", 5)
            log("dispatched patrol car caught up")
        elseif U.clock > s.dispatched then
            end_stop("dispatched patrol car never caught up")
            return
        else
            s.t = 0
            return
        end
    end
    if s.phase == "lights" then
        if s.chasing and gap > C.evade_distance_m then
            evade()
            return
        end
        s.still = if speed < 1.3 then s.still + dt else 0
        if s.still >= 1.5 then
            if gap > 90 then
                local off = s.off
                end_stop("plate run from a distance")
                if off.kind ~= "known" and off.kind ~= "dui" then
                    mail(off, "A police officer")
                end
                return
            end
            s.phase, s.t = "approach", 0
            U.notify("Police", "Stay in your vehicle. The officer is coming to you.", 4)
        elseif s.t > C.pull_over_seconds then
            evade()
        end
    elseif s.phase == "approach" then
        if speed > 4 then
            evade()
            return
        end
        if s.t > 1.5 and not s.out then
            s.out = true
            N("TASK::CLEAR_PED_TASKS", "h,b->", s.driver, false)
            N("TASK::TASK_LEAVE_VEHICLE", "h,h,i32,u64,u64,u64,i32->", s.driver, s.veh, 0, 0, 0, 0, 0)
        end
        if s.t > 4 then
            N("TASK::TASK_TURN_PED_TO_FACE_ENTITY", "h,h,i32,f32,f32,f32->", s.driver, player, 15000, 0.0, 0.0, 0.0)
            s.t = 0
            if s.off.kind == "dui" or V.drunk() then
                s.phase = "sobriety"
                U.banner("The officer is giving you a sobriety test...", C.sobriety_test_seconds)
            else
                s.phase = "writing"
                U.banner("The officer is writing your ticket...", C.write_ticket_seconds)
            end
        end
    elseif s.phase == "sobriety" then
        if speed > 4 then
            evade()
            return
        end
        if s.t >= C.sobriety_test_seconds then
            s.failed_test = V.drunk()
            if s.off.kind == "dui" and not s.failed_test then
                end_stop("passed sobriety test")
                clear_wanted("passed sobriety test")
                U.notify("Police", "You passed the sobriety test. The officer lets you go.", 5)
                return
            end
            U.notify("Police", if s.failed_test then "You failed the sobriety test." else "You passed the sobriety test.", 4)
            s.phase, s.t = "writing", 0
            U.banner("The officer is writing your ticket...", C.write_ticket_seconds)
        end
    elseif s.phase == "writing" then
        if speed > 4 then
            evade()
            return
        end
        if s.t >= C.write_ticket_seconds then
            write_ticket(s)
            end_stop("done")
            clear_wanted("ticket written")
            cooldown = C.cooldown_seconds
        end
    end
end

-- Something a cop saw: stop or bill (or a warning).
local function offence(off, cop)
    if in_grace(off) then
        return
    end
    if off.kind == "warning" then
        if warn_cooldown <= 0 then
            warning(off, "radar")
        end
        return
    end
    if off.kind == "reckless" then
        reckless(off, cop)
        cooldown = C.cooldown_seconds
        return
    end
    local must_stop = off.force or off.kind == "warrant" or off.kind == "suspended" or off.kind == "dui" or off.kind == "known"
    if off.force then
        -- A lookout stop: only a manned car can make it; a parked unit just keeps watching.
        if cop and manned(cop) then
            begin_stop(cop, off)
        end
        return
    end
    local chance = if road.class == "freeway" then math.max(opt.stop_chance, C.freeway_traffic_stop_chance) else opt.stop_chance
    if cop and manned(cop) and (must_stop or random() < chance) then
        begin_stop(cop, off)
    elseif not must_stop or off.kind == "suspended" or off.kind == "warrant" then
        if off.kind == "warrant" then
            return -- an unmanned unit can't arrest you
        end
        mail(off, if cop and cop.driver then "A police radar unit" else "A parked radar unit")
    end
end

-- ------------------------------------------------------------------ zones: cameras and tolls

local function zone_event(kind, z, mph, limit, over)
    if kind == "camera" then
        U.sound("speed_trap/camera_flash.wav", z)
        U.banner("SPEED CAMERA FLASH", 2)
        mail({ kind = "camera", mph = mph, limit = limit, over = over }, "A speed camera")
    elseif kind == "redlight" then
        U.sound("speed_trap/camera_flash.wav", z)
        U.banner("RED LIGHT CAMERA FLASH", 2)
        mail({ kind = "red_light" }, "A red-light camera")
    elseif kind == "toll" then
        local paid, where = charge(C.toll_point_fee)
        stats.tolls += C.toll_point_fee
        R.add({ kind = "toll", fine = C.toll_point_fee, where = road.name, how = "toll point", paid = where })
        save_stats()
        U.text("Leonida TollPass", money(C.toll_point_fee) .. " toll " .. (if paid then "paid from your account." else "added to your unpaid balance."))
    end
end

local function toll_road(p)
    local name, amount = Z.toll_road(p, road.name)
    if name and amount then
        local paid, where = charge(amount)
        stats.tolls += amount
        R.add({ kind = "toll", fine = amount, where = name, how = "toll road", paid = where })
        save_stats()
        U.text("Leonida TollPass", string.format("%s charged for %s. %s", money(amount), name,
            if paid then "Paid from your account." else "Added to your unpaid balance."))
    end
end

-- ------------------------------------------------------------------ parked freeway radar units
-- An empty police car on the freeway shoulder ahead: it runs radar and mails bills (no officer to
-- stop you). VISE creates the car on a later frame, so it is found afterwards with the same nearby
-- search RydeME uses for its spawns (a wide GET_CLOSEST_VEHICLE crashed the game).

local function model_cars(at, key)
    local out = {}
    for _, v in ipairs(U.vehicles_near(at, 8, 24)) do
        if N("ENTITY::GET_ENTITY_MODEL", "h->u64", v) == key then
            out[v] = true
        end
    end
    return out
end

local unit_timer, unit_wait = 10.0, nil
local unit_check_at = 0

local function delete_vehicle(v)
    if exists(v) then
        N("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", v, true, true)
        N("ENTITY::DELETE_ENTITY", "buf->", U.handle_buffer(v))
    end
end

local function tick_units(dt, p, mine)
    if U.clock < (unit_check_at or 0) then
        return
    end
    unit_check_at = U.clock + 0.25
    dt = 0.25
    for i = #units, 1, -1 do
        local u = units[i]
        local up = exists(u.veh) and pos(u.veh)
        if not up or dist(up, p) > C.radar_unit_despawn_m then
            delete_vehicle(u.veh)
            table.remove(units, i)
        end
    end
    if not opt.spawn_units or road.class ~= "freeway" or stop then
        unit_wait = nil
        return
    end
    local key = U.mkey(C.radar_unit_model)
    if unit_wait then
        local w = unit_wait
        w.s += dt
        if not w.made then
            if w.s > 10 then
                unit_wait = nil
            elseif N("STREAMING::HAS_MODEL_LOADED", "u64->b", key) == true then
                w.before = model_cars(w, key)
                N("VISE::_CREATE_VEHICLE", "u64,v3,f32->i32", key, w.x, w.y, w.z, w.h)
                w.made, w.s = true, 0
            end
            return
        end
        local v = nil
        for car in pairs(model_cars(w, key)) do
            if not w.before[car] then
                v = car
                break
            end
        end
        if v and exists(v) then
            unit_wait = nil
            N("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", key)
            N("VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY", "h,b,i32,b->b", v, true, 0, true)
            N("VEHICLE::SET_VEHICLE_DOORS_LOCKED", "h,i32->", v, 2)
            -- Unmarked: the plain car, without the police preset.
            local plain = random() < C.unmarked_share
            if not plain then
                guess("preset", "h,u32->", v, C.radar_unit_preset)
            end
            table.insert(units, { veh = v, at = U.clock, unmarked = plain })
            log("parked a " .. (if plain then "unmarked " else "") .. "radar unit on the freeway shoulder")
        elseif w.s > 6 then
            unit_wait = nil
        end
        return
    end
    unit_timer -= dt
    if unit_timer > 0 or #units >= C.max_radar_units or not mine then
        return
    end
    unit_timer = C.radar_unit_every_seconds
    local hdg = U.heading(mine)
    if not hdg then
        return
    end
    local a = rad(hdg)
    local fx, fy = -sin(a), cos(a)
    local node, nh = U.closest_node({ x = p.x + fx * C.radar_unit_ahead_m, y = p.y + fy * C.radar_unit_ahead_m, z = p.z })
    if not node then
        return
    end
    local rx, ry = fy, -fx
    N("STREAMING::REQUEST_MODEL", "u64->", key)
    unit_wait = { x = node.x + rx * 7.5, y = node.y + ry * 7.5, z = node.z + 0.5, h = rad(nh or hdg), s = 0, made = false }
end

-- ------------------------------------------------------------------ the main check

local scan_at, hidden_roll = 0.0, 0.0
local lock = {}
local recog = 0.0
local pending = {}    -- violations noticed in the last second: { kind, at }
local requests = {}

local function current_vehicle(player)
    local v = H.current_vehicle(player)
    if not valid(v) then
        return nil
    end
    -- Only the driver's seat counts. The seat-in-use check is a fallback for when the first native fails.
    local driver = N("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", v, DRIVER_SEAT)
    if driver ~= nil then
        return if driver == player then v else nil
    end
    if N("PED::GET_SEAT_PED_IS_USING", "h->i32", player) == DRIVER_SEAT then
        return v
    end
    return nil
end

local last_mph = 0

-- The lookout's search area on the map: a circle round where the witness saw you (a point marker
-- if this game won't make circles). MAP::BLIP_ADD_FOR_COORDS u32 style, v3 is RydeME's; the circle
-- version's arguments are a guess, so it is a guarded native.
local STYLE_PLACE = 0x1857A152
local search_blip = nil
local function remove_search_blip()
    if search_blip then
        local b = buffer.create(4)
        buffer.writei32(b, 0, search_blip)
        N("MAP::REMOVE_BLIP", "buf->", b)
        search_blip = nil
    end
end
local function add_search_blip(at)
    remove_search_blip()
    if not C.lookout_map_area or not at then
        return
    end
    local ok, id = guess("radius_blip", "u32,v3,f32->i32", STYLE_PLACE, at.x, at.y, at.z, C.lookout_area_m)
    if not (ok and type(id) == "number" and id ~= 0) then
        id = N("MAP::BLIP_ADD_FOR_COORDS", "u32,v3->i32", STYLE_PLACE, at.x, at.y, at.z)
    end
    if type(id) == "number" and id ~= 0 then
        search_blip = id
    end
end

-- A witness's call has come in. Witnesses never fine you: they put the police on the lookout for your
-- car. While the lookout lasts, police spot you sooner and from further away, and the one who does
-- pulls you over for what the witness reported. Each call also asks for a wanted star and sends the
-- nearest manned patrol car after you.
local lookout = nil   -- { kind, mph, limit, over, model, until }

dispatch_arrived = function()
    lookout = nil
    remove_search_blip()
end

local function witness_call(call, p, mine)
    add_search_blip(call.where)
    lookout = { kind = call.kind, mph = call.mph, limit = call.limit, over = math.max(0, call.over or 0),
        model = my_model, until_at = U.clock + C.lookout_seconds }
    local stars = if random() < (C.witness_wanted_chance or 1) then C.witness_wanted_level or 1 else 0
    if stars > 0 then
        wanted(stars, "witness " .. call.kind)
    end
    -- The notice card shows about 40 characters, so keep it short.
    U.text("Leonida Police", if call.kind == "reckless" then "Witness reported your reckless driving" else "Witness reported your car speeding")
    log("witness call: " .. call.kind .. ", lookout, " .. stars .. " star(s)")
    -- Dispatch: the nearest manned patrol car comes after you with lights on.
    if opt.witness_dispatch and not stop and p then
        local best = nil
        for _, cop in ipairs(police_near(p, C.witness_dispatch_range_m, mine)) do
            if manned(cop) and (best == nil or cop.d < best.d) then
                best = cop
            end
        end
        if best then
            begin_stop(best, { kind = call.kind, mph = call.mph, limit = call.limit, over = math.max(0, call.over or 0), force = true })
            if stop then
                stop.dispatched = U.clock + C.witness_dispatch_seconds
                log(string.format("witness call: patrol car %.0f m away dispatched", best.d))
            end
        else
            log("witness call: no patrol car within " .. C.witness_dispatch_range_m .. " m, lookout only")
        end
    end
end

local function lookout_active()
    if lookout and (U.clock > lookout.until_at or lookout.model ~= my_model) then
        lookout = nil
        remove_search_blip()
    end
    return lookout
end

-- Logs why an alert ended (once per alert), to tell a car out of reach from one that went quiet.
local alert_veh = nil
local function note_signal(cop, cops, reach)
    if cop then
        alert_veh = cop.veh
        return
    end
    if not alert_veh then
        return
    end
    local last = nil
    for _, c in ipairs(cops) do
        if c.veh == alert_veh then
            last = c
            break
        end
    end
    if last then
        log(string.format("detector: alert ended, car still found %.0f m away (radar %s%s)", last.d, tostring(last.mode),
            if last.unmarked then ", unmarked" else ""))
    else
        log(string.format("detector: alert ended, car out of reach or gone (%s, reach %.0f m)",
            if valid(alert_veh) then "exists" else "gone", reach or 0))
    end
    alert_veh = nil
end

-- The detector's reach for this road, or nil when it's off.
local function detector_reach(range, freeway)
    if not HUD.detector_on() then
        return nil
    end
    return math.max(range * C.detector_range_multiplier, (if freeway then C.freeway_detector_reach_m else C.detector_reach_m) or 0)
end

-- During a chase: only the radar detector (beeps and display), no tickets or witnesses.
local function chase_scan(p, mine)
    if U.clock < scan_at then
        return
    end
    scan_at = U.clock + SCAN_STEP
    local mph = U.speed(mine) * U.MPS_TO_MPH
    local range = if road.class == "freeway" then C.freeway_radar_range_m else C.radar_range_m
    local reach = detector_reach(range, road.class == "freeway")
    local nearest_radar, nearest_cop = nil, nil
    local cops = police_near(p, range, mine, reach)
    for _, cop in ipairs(cops) do
        if on_air(cop, range, false) then
            nearest_radar, nearest_cop = cop.d, cop
            break
        end
    end
    if reach then
        note_signal(nearest_cop, cops, reach)
    end
    if Radar and reach then
        Radar.update(nearest_cop, range, reach, mine, p, mph)
    end
    HUD.detector_tick(nearest_radar, range, p, opt.detector_display and Radar ~= nil, Radar and Radar.alert_sound(), reach)
end

local function check(dt, player, mine, p)
    local mph = U.speed(mine) * U.MPS_TO_MPH
    last_mph = mph
    local limit = road.limit
    local over = if road.on_road then mph - limit else 0
    local threshold = ticket_threshold()
    if road.on_road then
        HUD.sign(limit, mph, road.zone, C.sign_orange_over_mph, threshold)
    end

    -- Violations other than speed.
    local found = V.tick(dt, mine, p, road, road.node, road.node_heading)
    local ran_red = false
    for _, k in ipairs(found) do
        table.insert(pending, { kind = k, at = U.clock })
        if k == "red_light" then
            ran_red = true
        end
    end
    Z.tick(p, over, ran_red, function(kind, z)
        zone_event(kind, z, mph, limit, over)
    end)
    toll_road(p)

    -- People you blast past may call it in.
    if Witness then
        local bad = nil
        for _, k in ipairs(found) do
            if k == "pavement" or k == "wrong_way" or k == "weaving" then
                bad = "reckless"
            end
        end
        if road.on_road and over >= C.reckless_from_mph then
            bad = "reckless"
        elseif not bad and road.on_road and over >= threshold then
            bad = "speeding"
        end
        -- No new witnesses while police already look for your car.
        local call = Witness.tick(dt, p, player, if stop or lookout_active() then nil else bad, mph, limit, over)
        if call then
            witness_call(call, p, mine)
        end
    end

    if cooldown > 0 then
        cooldown -= dt
        pending = {}
        return
    end
    warn_cooldown = math.max(0, warn_cooldown - dt)
    if U.clock < scan_at then
        return
    end
    scan_at = U.clock + SCAN_STEP
    for i = #pending, 1, -1 do
        if U.clock - pending[i].at > 1.0 then
            table.remove(pending, i)
        end
    end

    local freeway = road.class == "freeway"
    local range = if freeway then C.freeway_radar_range_m else C.radar_range_m
    local reach = detector_reach(range, freeway)
    local cops = police_near(p, range, mine, reach)
    local nearest_radar, nearest_cop = nil, nil
    local witness, radar_witness = nil, nil
    local live = {}
    for _, cop in ipairs(cops) do
        local clocking = false
        if cop.d <= range and sees(cop.veh, mine) then
            witness = witness or cop
            if cop.radar and over >= C.warn_from_mph then
                clocking = true
                live[cop.veh] = (lock[cop.veh] or 0) + SCAN_STEP
                if live[cop.veh] >= C.lock_seconds and radar_witness == nil then
                    radar_witness = cop
                end
            end
        end
        -- An instant-on car that's clocking you fires at you: the detector hears it (too late, mostly).
        if nearest_radar == nil and on_air(cop, range, clocking) then
            nearest_radar, nearest_cop = cop.d, cop
        end
    end
    lock = live
    if reach then
        note_signal(nearest_cop, cops, reach)
    end
    if Radar and reach then
        Radar.update(nearest_cop, range, reach, mine, p, mph)
    end
    HUD.detector_tick(nearest_radar, range, p, opt.detector_display and Radar ~= nil, Radar and Radar.alert_sound(), reach)

    -- 1. Recognised: a witness lookout, suspended licence, warrant, or a car on file.
    local look = lookout_active()
    local known = look ~= nil or R.suspended() or R.warrant() or R.car_hot(my_model)
    local reach_known = if look then C.lookout_range_m else C.recognize_range_m
    if known and witness and witness.d <= reach_known then
        recog += SCAN_STEP * (if look then 2 else 1) * (if U.is_night() then 0.6 else 1)
        if recog >= C.recognize_seconds then
            recog = 0
            if look and not R.warrant() then
                lookout = nil
                remove_search_blip()
                offence({ kind = look.kind, mph = look.mph, limit = look.limit, over = look.over, force = true }, witness)
                return
            end
            local kind = if R.warrant() then "warrant" elseif R.suspended() then "suspended" else "known"
            if kind == "known" and random() >= C.known_car_stop_chance then
                cooldown = 30
                return
            end
            offence({ kind = kind, mph = mph, limit = limit, over = over }, witness)
            return
        end
    else
        recog = math.max(0, recog - SCAN_STEP)
    end

    -- 2. Drunk at the wheel.
    if V.drunk() and witness and random() < C.dui_notice_chance_per_second * SCAN_STEP then
        offence({ kind = "dui", mph = mph, limit = limit, over = over }, witness)
        return
    end

    -- 3. Red lights, pavement, wrong way, weaving.
    if witness and #pending > 0 then
        local k = pending[1].kind
        pending = {}
        offence({ kind = k, mph = mph, limit = limit, over = over }, witness)
        return
    end

    -- 4. Speed.
    if radar_witness then
        lock = {}
        local off = { mph = mph, limit = limit, over = over, zone = road.zone }
        if over >= C.reckless_from_mph then
            off.kind = "reckless"
        elseif over >= threshold then
            off.kind = "speeding"
        else
            off.kind = "warning"
        end
        offence(off, radar_witness)
        return
    end

    -- 5. Unseen freeway radar.
    if freeway and #cops == 0 and over >= threshold then
        hidden_roll += SCAN_STEP
        if hidden_roll >= 1 then
            hidden_roll -= 1
            if random() < C.hidden_radar_chance_per_second then
                mail({ kind = if over >= C.reckless_from_mph then "reckless" else "speeding", mph = mph, limit = limit, over = over, zone = road.zone },
                    "Highway Patrol speed enforcement")
            end
        end
    end
end

-- ------------------------------------------------------------------ actions (menu and phone)
-- These call natives, so they run on a tick: the phone app calls them from its tick, the menu queues them.

local function act_pay()
    local owed = R.clear_unpaid()
    if owed <= 0 then
        return "Nothing to pay."
    end
    if charge(owed) then
        stats.paid += owed
        save_stats()
        return money(owed) .. " paid. Thank you."
    end
    return "Payment failed: not enough money. " .. money(owed) .. " is still unpaid."
end

local function act_buy_detector()
    if HUD.detector_owned() then
        return "You already have one."
    end
    local ok, where = charge(C.detector_price)
    if ok then
        HUD.give_detector(true)
        HUD.set_detector_on(true)
        return "Radar detector installed. " .. pay_text(where, C.detector_price)
    end
    return "Purchase failed: " .. money(C.detector_price) .. " added to unpaid."
end

local function player_pos()
    local player = H.player_ped()
    return if valid(player) then pos(player) else nil
end

local function act_add_zone(kind)
    local p = player_pos()
    if not p then
        return "Can't find you."
    end
    return Z.add(kind, p)
end

local function act_remove_zone()
    local p = player_pos()
    if not p then
        return "Can't find you."
    end
    return Z.remove_nearest(p)
end

local function act_toggle_detector()
    HUD.set_detector_on(not HUD.detector_on())
    return "Radar detector " .. (if HUD.detector_on() then "on." else "off.")
end

-- Drops any radar lock, recognition and pending offences without making new tables every frame.
local function forget_scan()
    if next(lock) then
        table.clear(lock)
    end
    if next(pending) then
        table.clear(pending)
    end
    recog = 0
end

local function act_reset_record()
    R.reset()
    for k in pairs(stats) do
        stats[k] = 0
    end
    owed_evade = 0
    save_stats()
    return "Driving record cleared."
end

-- Clean licence: points, suspension, unpaid tickets, warrant, cars on file and owed evasion fines.
local function act_reset_licence()
    R.reset_licence()
    owed_evade = 0
    U.save("owed_evade", owed_evade)
    return "Licence reset: no points, suspension, unpaid tickets or warrant."
end

-- For when something gets stuck: ends any stop, the lookout and our stars, and clears the mod's
-- police cars, markers and detector tracking. The record is kept.
local function act_unstick()
    pcall(end_stop, "reset")
    lookout = nil
    pcall(remove_search_blip)
    pcall(remove_officer_blip)
    if st_stars > 0 then
        pcall(clear_wanted, "reset")
    end
    st_stars, wanted_check = 0, nil
    for _, u in ipairs(units) do
        pcall(delete_vehicle, u.veh)
    end
    table.clear(units)
    table.clear(tracked)
    table.clear(burst_until)
    table.clear(radar_roll)
    forget_scan()
    cooldown = 0
    if Radar then
        pcall(Radar.reset)
    end
    pcall(HUD.reset_sign)
    return "Fixed: stop, lookout, stars and police markers cleared."
end

local function run_reset(kind)
    local msg = if kind == "licence" then act_reset_licence() elseif kind == "unstick" then act_unstick()
        else (act_unstick() and act_reset_record() and "Everything reset: record, tickets, stats and any stop.")
    log("reset: " .. kind)
    U.text("Leonida DMV", msg)
end

-- Court: pay the fee, roll the verdict. Dismissed: fine back (or taken off unpaid), points removed.
local function act_contest(h)
    local chance = R.contest_chance(h)
    if not chance then
        return "This ticket can't be contested."
    end
    local K = C.contest
    local _, where = charge(K.court_fee)
    local won = random() < chance
    R.contest_result(h, won)
    stats.paid += K.court_fee
    if won then
        local fine = h.fine or 0
        local back = if h.paid == "unpaid" then R.reduce_unpaid(fine) else fine
        credit(back)
        stats.paid = math.max(0, stats.paid - back)
        save_stats()
        U.text("Leonida Traffic Court", string.format("DISMISSED: %s ticket. %s refunded, %d point(s) off. Court fee %s.",
            string.lower(R.label(h.kind)), money(fine), h.points or 0, money(K.court_fee)))
        return "Ticket dismissed. " .. money(fine) .. " refunded."
    end
    charge(K.costs_if_lost)
    stats.paid += K.costs_if_lost
    save_stats()
    U.text("Leonida Traffic Court", string.format("UPHELD: %s ticket. Court fee %s plus %s costs.",
        string.lower(R.label(h.kind)), money(K.court_fee), money(K.costs_if_lost)))
    return "Ticket upheld. " .. money(K.court_fee + K.costs_if_lost) .. " in court costs. (" .. tostring(where) .. ")"
end

local function act_school()
    local T = C.traffic_school
    local left = R.school_days_left()
    if left > 0 then
        return string.format("Next traffic school class in %.1f game days.", left)
    end
    if R.points() <= 0 then
        return "No points to take off."
    end
    local ok, where = charge(T.price)
    if not ok then
        return "Payment failed: " .. money(T.price) .. " added to unpaid."
    end
    stats.paid += T.price
    save_stats()
    local off = R.attend_school(T.points)
    return string.format("Traffic school done: %d point(s) off. %s", off, pay_text(where, T.price))
end

-- Weekly insurance premium (checked every few seconds; charged when a new game week starts).
local insurance_at = 0
local function tick_insurance()
    if not C.insurance.enabled or U.clock < insurance_at then
        return
    end
    insurance_at = U.clock + 5
    local due = R.insurance_due()
    if due <= 0 then
        return
    end
    local premium = R.insurance_premium() * due
    local _, where = charge(premium)
    stats.paid += premium
    save_stats()
    U.text("Leonida Mutual", string.format("Insurance %s for %d week(s), %d points. %s",
        money(premium), due, R.points(), pay_text(where, premium)))
end

local function act_toggle_enabled()
    opt.enabled = not opt.enabled
    U.save("enabled", opt.enabled)
    return "Speed Trap is " .. (if opt.enabled then "on." else "off.")
end

-- Settings the phone app's SETTINGS tab can change (the F10 window changes the same values).
-- key: field in opt; store: storage key; bool, or a number from min to max in steps.
local start_move   -- move mode, defined further down
local SETTINGS = {
    { label = "SPEED TRAP", key = "enabled", store = "enabled" },
    { label = "STOP CHANCE", key = "stop_chance", store = "stop_chance", min = 0, max = 1, step = 0.05,
        show = function(v) return string.format("%d%%", floor(v * 100 + 0.5)) end },
    { label = "TICKET FROM", key = "ticket_from", store = "ticket_from", min = 1, max = 25, step = 1,
        show = function(v) return string.format("+%d MPH", v) end },
    { label = "WITNESS PATROL CARS", key = "witness_dispatch", store = "witness_dispatch" },
    { label = "WANTED STARS", key = "wanted", store = "wanted_stars" },
    { label = "PARKED RADAR UNITS", key = "spawn_units", store = "spawn_units" },
    { label = "NOTICES", key = "notices", store = "notice_mode", min = 0, max = 2, step = 1,
        show = function(v) return if v == 1 then "QUIET" elseif v == 2 then "POLICE" else "ALL" end },
    { label = "SPEED SIGN", key = "sign_on", store = "sign_on" },
    { label = "DETECTOR DISPLAY", key = "detector_display", store = "detector_display" },
    { label = "UNITS", key = "units", store = "units", min = 0, max = 2, step = 1,
        show = function(v) return if v == 1 then "MPH" elseif v == 2 then "KM/H" else "GAME" end },
    { label = "SIGN: SMART SHOW", key = "sign_smart", store = "sign_smart" },
    { label = "SIGN: PULSE WHEN RED", key = "sign_pulse", store = "sign_pulse" },
    { label = "MOVE SIGN", action = "sign" },
    { label = "MOVE DETECTOR", action = "detector" },
    { label = "RESET LICENCE", reset = "licence" },
    { label = "FIX STUCK STOP", reset = "unstick" },
    { label = "RESET EVERYTHING", reset = "all" },
}
-- Resets need a second press within 3 seconds (run_reset is above).
local reset_armed, reset_armed_at = nil, -99
local function settings_rows()
    local rows = {}
    for i, st in ipairs(SETTINGS) do
        local v = opt[st.key]
        local armed = st.reset ~= nil and reset_armed == st.reset and U.clock - reset_armed_at < 3
        local text = if st.action then "MOVE" elseif st.reset then (if armed then "A AGAIN" else "RESET")
            elseif st.step then st.show(v) else (if v then "ON" else "OFF")
        rows[i] = { label = st.label, text = text, number = st.step ~= nil, on = v == true, action = st.action ~= nil,
            reset = st.reset ~= nil, armed = armed }
    end
    return rows
end
-- dir: 0 toggles a bool; -1 / +1 steps a number.
local function settings_change(i, dir)
    local st = SETTINGS[i]
    if not st then
        return
    end
    if st.action then
        start_move(st.action)
        return
    end
    if st.reset then
        if reset_armed == st.reset and U.clock - reset_armed_at < 3 then
            reset_armed = nil
            run_reset(st.reset)
        else
            reset_armed, reset_armed_at = st.reset, U.clock
        end
        return
    end
    if st.step then
        if dir == 0 then
            return
        end
        local v = math.clamp(opt[st.key] + dir * st.step, st.min, st.max)
        v = floor(v / st.step + 0.5) * st.step
        opt[st.key] = v
        U.save(st.store, v)
    else
        opt[st.key] = not opt[st.key]
        U.save(st.store, opt[st.key])
    end
end

local phone_app = nil
if PhoneApp then
    local provider = {
        suspension_points = C.suspension_points,
        detector_price = C.detector_price,
        ticket_from = C.ticket_from_mph,
        money = money,
        speed_text = speed_text,
        label = R.label,
        summary = R.summary,
        history = R.history,
        notices = U.get_notices,
        contest_chance = R.contest_chance,
        court_fee = C.contest.court_fee,
        school = function()
            return { price = C.traffic_school.price, points = C.traffic_school.points, days_left = R.school_days_left() }
        end,
        insurance = function()
            return if C.insurance.enabled then R.insurance_premium() else nil
        end,
        stats = function() return stats end,
        enabled = function() return opt.enabled end,
        settings = settings_rows,
        setting_change = settings_change,
        zone_count = function() return #Z.places() end,
        detector = function() return { owned = HUD.detector_owned(), on = HUD.detector_on() } end,
        unit = function() return if U.metric() then "KM/H" else "MPH" end,
        limit_number = function(mph) return if U.metric() then mph * 1.609344 else mph end,
        road = function()
            return { name = road.name, class = road.class, limit = road.limit, zone = road.zone, on = road.on_road,
                mph = last_mph, wet = U.wet_now, night = U.is_night(), drunk = V.drunk() }
        end,
    }
    provider.act = function(name, arg)
        if name == "pay" then return act_pay()
        elseif name == "buy_detector" then return act_buy_detector()
        elseif name == "toggle_detector" then return act_toggle_detector()
        elseif name == "add_zone" then return act_add_zone(arg)
        elseif name == "remove_zone" then return act_remove_zone()
        elseif name == "toggle_enabled" then return act_toggle_enabled()
        elseif name == "contest" then return act_contest(arg)
        elseif name == "school" then return act_school()
        end
        return ""
    end
    phone_app = PhoneApp.new(provider)
    phone_app.provider = provider
end

-- ------------------------------------------------------------------ move mode
-- Place the detector display or the speed-limit sign anywhere on screen: arrows / D-pad move it
-- (Shift for faster), Page Up / Page Down or RB / LB resize it, Enter / A saves, Backspace / B cancels.
local MOVABLE = {
    detector = { x = "detector_x", y = "detector_y", size = "detector_size", min = 0.04, max = 0.25, name = "detector display" },
    sign = { x = "sign_x", y = "sign_y", size = "sign_size", min = 0.03, max = 0.25, name = "speed-limit sign",
        store = { x = "sign2_x", y = "sign2_y", size = "sign2_size" } },
}
local move = nil   -- { what, x, y, size, guard_until, hint_at }
function start_move(what)
    local m = MOVABLE[what]
    if not m then
        return
    end
    move = { what = what, x = opt[m.x], y = opt[m.y], size = opt[m.size], guard_until = U.clock + 0.4, hint_at = -99 }
    log("move mode: " .. m.name)
end
local function input_held(key, pad)
    local i = vise.input
    if type(i) ~= "table" then
        return false
    end
    return (type(i.is_down) == "function" and i.is_down(key) == true)
        or (pad ~= nil and type(i.pad_is_down) == "function" and i.pad_is_down(pad) == true)
end
local function input_hit(key, pad)
    local i = vise.input
    if type(i) ~= "table" then
        return false
    end
    return (type(i.just_pressed) == "function" and i.just_pressed(key) == true)
        or (pad ~= nil and type(i.pad_just_pressed) == "function" and i.pad_just_pressed(pad) == true)
end
local function tick_move(dt)
    local m = MOVABLE[move.what]
    if PhoneApp and PhoneApp.block_controls then
        pcall(PhoneApp.block_controls)
    end
    if U.clock >= move.hint_at then
        move.hint_at = U.clock + 4
        U.banner("Arrows / D-pad: move   Shift: faster   PgUp / PgDn or RB / LB: size   Enter / A: save   Backspace / B: cancel", 4.2)
    end
    local step = (if input_held("SHIFT") then 0.5 else 0.15) * dt
    if input_held("LEFT", "DPAD_LEFT") then move.x -= step end
    if input_held("RIGHT", "DPAD_RIGHT") then move.x += step end
    if input_held("UP", "DPAD_UP") then move.y -= step end
    if input_held("DOWN", "DPAD_DOWN") then move.y += step end
    if input_held("PAGEUP", "RB") or input_held("EQUALS") then move.size *= 1 + 0.6 * dt end
    if input_held("PAGEDOWN", "LB") or input_held("MINUS") then move.size /= 1 + 0.6 * dt end
    move.x, move.y = math.clamp(move.x, 0, 1), math.clamp(move.y, 0, 1)
    move.size = math.clamp(move.size, m.min, m.max)
    if U.clock < move.guard_until then
        return
    end
    if input_hit("ENTER", "A") then
        local st = m.store or m
        opt[m.x], opt[m.y], opt[m.size] = move.x, move.y, move.size
        U.save(st.x, move.x)
        U.save(st.y, move.y)
        U.save(st.size, move.size)
        U.banner("Saved the " .. m.name .. " position.", 2)
        log(string.format("move mode: saved %s at %.3f, %.3f, size %.3f", m.name, move.x, move.y, move.size))
        move = nil
    elseif input_hit("BACKSPACE", "B") then
        U.banner("Move cancelled.", 2)
        move = nil
    end
end

vise.on_tick(function(dt)
    local okn, ready = pcall(vise.native.available)
    if not okn or ready ~= true then
        return
    end
    dt = math.clamp(type(dt) == "number" and dt or 0.016, 0, 0.25)
    U.clock += dt
    U.units_mode, U.notice_mode = opt.units, opt.notices
    U.flush_saves(1)
    U.pump_notices()
    if wanted_check and U.clock >= wanted_check.at then
        local after = wanted_level()
        log(string.format("wanted (%s): was %d, now %d", tostring(wanted_check.why), wanted_check.before, after))
        if after == 0 then
            st_stars = 0
        end
        wanted_check = nil
    end

    for _, r in ipairs(requests) do
        local ok, err = pcall(r)
        if not ok then
            log("menu request failed: " .. tostring(err))
        end
    end
    table.clear(requests)
    U.prime()
    if phone_app then
        phone_app.provider.ticket_from = ticket_threshold()
        local ok, err = pcall(phone_app.tick, phone_app, dt)
        U.shared_icon = phone_app.icon
        if not ok then
            log("phone app error: " .. tostring(err))
        end
    end
    if not opt.enabled then
        if stop then
            end_stop("turned off")
        end
        return
    end
    if move then
        local okm, errm = pcall(tick_move, dt)
        if not okm then
            log("move mode error: " .. tostring(errm))
            move = nil
        end
    end
    -- Last frame's sign (check() below sets it); hidden when check() stops asking for it.
    local okd, errd = true, nil
    if move and move.what == "sign" then
        okd, errd = pcall(HUD.draw, move.x, move.y, move.size, false, false, true)
    elseif opt.sign_on then
        okd, errd = pcall(HUD.draw, opt.sign_x, opt.sign_y, opt.sign_size, opt.sign_smart, opt.sign_pulse)
    end
    if not okd then
        log("sign error: " .. tostring(errd))
    end
    if Radar and move and move.what == "detector" then
        pcall(Radar.draw, move.x, move.y, move.size, true)
    elseif Radar and opt.detector_display then
        local okr, errr = pcall(Radar.draw, opt.detector_x, opt.detector_y, opt.detector_size)
        if not okr then
            log("detector display error: " .. tostring(errr))
        end
    end
    U.game_tick()
    R.tick()
    tick_insurance()
    retry_unpaid(dt)

    local player = H.player_ped()
    if not valid(player) then
        return
    end
    local mine = current_vehicle(player)
    local p = pos(mine or player)
    if not p then
        return
    end
    if stop then
        if U.mission_active() then
            end_stop("mission started")
            return
        end
        tick_stop(dt, player, mine, p)
        -- The detector keeps alerting through a stop.
        if stop and mine and not U.cutscene_playing() then
            update_road(p)
            chase_scan(p, mine)
        end
        return
    end
    if not mine or U.cutscene_playing() then
        -- On foot, in a passenger seat or in a cutscene: nothing on screen, nothing checked.
        forget_scan()
        V.reset()
        HUD.reset_sign()
        return
    end
    if U.mission_active() then
        -- No tickets during missions, but the detector keeps working.
        forget_scan()
        V.reset()
        HUD.reset_sign()
        update_road(p)
        chase_scan(p, mine)
        return
    end
    if H.get_wanted_level then
        local okw, level = H.get_wanted_level(player)
        if okw and type(level) == "number" and level > 0 then
            forget_scan()
            -- No tickets in a chase, but the detector keeps working.
            my_model = N("ENTITY::GET_ENTITY_MODEL", "h->u64", mine)
            update_road(p)
            chase_scan(p, mine)
            return
        end
        -- Our stars are gone and nobody cleared them: you lost the police, so the lookout ends too.
        -- (A new level reads back only a frame later, so not right after we set it.)
        if okw and level == 0 and st_stars > 0 and not wanted_check then
            st_stars = 0
            lookout = nil
            remove_search_blip()
            U.text("Leonida Police", "You lost the police. The lookout for your car has ended.")
            log("wanted: stars lost, lookout ended")
        end
    end
    my_model = N("ENTITY::GET_ENTITY_MODEL", "h->u64", mine)
    update_road(p)
    tick_units(dt, p, mine)
    check(dt, player, mine, p)
    U.ui_update()
end)

vise.on_unload(function()
    pcall(remove_officer_blip)
    pcall(HUD.unload_sign)
    if Radar then
        pcall(Radar.unload)
    end
    pcall(remove_search_blip)
    pcall(U.unload_notice_icon)
    if phone_app then
        pcall(phone_app.unload, phone_app)
    end
    if stop then
        pcall(release_cop, stop)
    end
    for _, u in ipairs(units) do
        pcall(delete_vehicle, u.veh)
    end
    table.clear(units)
    save_stats()
    pcall(R.save)
    U.save("game_minutes", U.game_minutes)
    U.flush_saves(math.huge)
end)

-- ------------------------------------------------------------------ menu (F10)

-- Runs an action on the next tick (actions call natives) and shows its result.
local function queue(act, ...)
    local args = table.pack(...)
    table.insert(requests, function()
        local msg = act(table.unpack(args, 1, args.n))
        if type(msg) == "string" and msg ~= "" then
            U.notify("Speed Trap", msg, 4)
        end
    end)
end

local show_history = false

if vise.ui and vise.ui.on_menu then
    vise.ui.on_menu(function()
        local ui = vise.ui
        ui.window("Speed Trap", function()
            local v, changed = ui.checkbox("Enabled", opt.enabled)
            if changed then
                opt.enabled = v
                U.save("enabled", v)
            end

            ui.separator()
            ui.text(string.format("Road: %s (%s)  limit %s%s", road.name or "?", road.class, speed_text(road.limit),
                if road.zone then "  [" .. road.zone .. " zone]" else ""))
            ui.text(string.format("Ticket from +%d mph%s%s%s", ticket_threshold(true),
                if U.wet_now then "  (rain)" else "", if U.is_night() then "  (night)" else "",
                if V.drunk() then "  (you seem drunk)" else ""))

            ui.separator()
            local s = R.summary()
            ui.text(string.format("Licence points: %d / %d", s.points, C.suspension_points))
            if s.suspended then
                ui.text(string.format("LICENCE SUSPENDED: %.1f game days left", s.days_left))
            end
            ui.text(string.format("Unpaid: %s%s   repeat fines x%.2f", money(s.unpaid), if s.warrant then "  (WARRANT)" else "", s.multiplier))
            if my_model and R.car_hot(my_model) then
                ui.text("Police know this car")
            end
            if s.unpaid > 0 then
                if ui.button("Pay unpaid tickets") then
                    queue(act_pay)
                end
                ui.same_line()
            end
            local left = R.school_days_left()
            if left > 0 then
                ui.text(string.format("Traffic school again in %.1f game days", left))
            elseif ui.button(string.format("Traffic school (-%d points, %s)", C.traffic_school.points, money(C.traffic_school.price))) then
                queue(act_school)
            end
            if C.insurance.enabled then
                ui.text("Car insurance: " .. money(R.insurance_premium()) .. " a game week")
            end
            ui.text(string.format("Tickets %d (stops %d, bills %d)  warnings %d  evaded %d", stats.tickets, stats.stops, stats.bills, stats.warnings, stats.evaded))
            ui.text(string.format("Paid %s  tolls %s  worst %d mph over", money(stats.paid), money(stats.tolls), stats.worst_over))

            ui.separator()
            local c, cc = ui.slider_float("Traffic stop chance", opt.stop_chance, 0.0, 1.0)
            if cc then
                opt.stop_chance = c
                U.save("stop_chance", c)
            end
            local t, tc = ui.slider_float("Ticket from (mph over)", opt.ticket_from, 1.0, 25.0)
            if tc then
                opt.ticket_from = floor(t + 0.5)
                U.save("ticket_from", opt.ticket_from)
            end
            ui.text("Speed-limit sign (position on screen, 0-1)")
            local sx, sxc = ui.slider_float("Sign left/right", opt.sign_x, 0.0, 1.0)
            if sxc then
                opt.sign_x = sx
                U.save("sign2_x", sx)
            end
            local sy, syc = ui.slider_float("Sign up/down", opt.sign_y, 0.0, 1.0)
            if syc then
                opt.sign_y = sy
                U.save("sign2_y", sy)
            end
            local ss, ssc = ui.slider_float("Sign size", opt.sign_size, 0.03, 0.2)
            if ssc then
                opt.sign_size = ss
                U.save("sign2_size", ss)
            end
            local nm, nmc = ui.slider_int("Notices: 0 all, 1 quiet (no tolls/insurance), 2 police only", opt.notices, 0, 2)
            if nmc then
                opt.notices = nm
                U.save("notice_mode", nm)
            end
            if ui.button("Move the detector display (close this menu, then use the arrow keys)") then
                table.insert(requests, function() start_move("detector") end)
            end
            if ui.button("Move the speed-limit sign (close this menu, then use the arrow keys)") then
                table.insert(requests, function() start_move("sign") end)
            end
            local dd, ddc = ui.checkbox("Radar detector display", opt.detector_display)
            if ddc then
                opt.detector_display = dd
                U.save("detector_display", dd)
            end
            local dxv, dxc = ui.slider_float("Detector left/right", opt.detector_x, 0.0, 1.0)
            if dxc then
                opt.detector_x = dxv
                U.save("detector_x", dxv)
            end
            local dyv, dyc = ui.slider_float("Detector up/down", opt.detector_y, 0.0, 1.0)
            if dyc then
                opt.detector_y = dyv
                U.save("detector_y", dyv)
            end
            local dsv, dsc = ui.slider_float("Detector size", opt.detector_size, 0.04, 0.2)
            if dsc then
                opt.detector_size = dsv
                U.save("detector_size", dsv)
            end
            local so, soc = ui.checkbox("Show the speed-limit sign", opt.sign_on)
            if soc then
                opt.sign_on = so
                U.save("sign_on", so)
            end
            local un, unc = ui.slider_int("Units: 0 game setting, 1 mph, 2 km/h", opt.units, 0, 2)
            if unc then
                opt.units = un
                U.save("units", un)
            end
            local sm, smc = ui.checkbox("Sign only on limit changes and when over", opt.sign_smart)
            if smc then
                opt.sign_smart = sm
                U.save("sign_smart", sm)
            end
            ui.same_line()
            local pu, puc = ui.checkbox("Pulse when red", opt.sign_pulse)
            if puc then
                opt.sign_pulse = pu
                U.save("sign_pulse", pu)
            end
            local wd, wdc = ui.checkbox("Witness calls send a patrol car", opt.witness_dispatch)
            if wdc then
                opt.witness_dispatch = wd
                U.save("witness_dispatch", wd)
            end
            local ws, wsc = ui.checkbox("Witnesses and fleeing give wanted stars", opt.wanted)
            if wsc then
                opt.wanted = ws
                U.save("wanted_stars", ws)
            end
            local sp, spc = ui.checkbox("Park radar units on freeway shoulders", opt.spawn_units)
            if spc then
                opt.spawn_units = sp
                U.save("spawn_units", sp)
            end

            ui.separator()
            if HUD.detector_owned() then
                local d, dc = ui.checkbox("Radar detector on (illegal: fined if a cop finds it)", HUD.detector_on())
                if dc then
                    HUD.set_detector_on(d)
                end
            elseif ui.button("Buy radar detector (" .. money(C.detector_price) .. ")") then
                queue(act_buy_detector)
            end

            ui.separator()
            ui.text("Mark zones where you stand:")
            for _, kind in ipairs({ "school", "work", "camera", "redlight", "toll" }) do
                if ui.button("+ " .. kind) then
                    queue(act_add_zone, kind)
                end
                ui.same_line()
            end
            if ui.button("Remove nearest") then
                queue(act_remove_zone)
            end
            ui.text(string.format("%d marked zones", #Z.places()))

            ui.separator()
            local hv, hc = ui.checkbox("Show ticket history", show_history)
            if hc then
                show_history = hv
            end
            if show_history then
                for i, h in ipairs(R.history()) do
                    if i > 15 then
                        break
                    end
                    ui.text(string.format("%s  %s%s  %s%s", h.stamp or "?", R.label(h.kind),
                        if h.mph and h.limit then string.format(" %d/%d", floor(h.mph + 0.5), floor(h.limit)) else "",
                        if (h.fine or 0) > 0 then money(h.fine) else "no fine",
                        if (h.points or 0) > 0 then string.format("  +%d pts", h.points) else ""))
                end
            end

            ui.separator()
            local off = U.guess_status()
            if #off > 0 then
                ui.text("Off (guessed natives): " .. table.concat(off, ", "))
            end
            if ui.button("Re-enable guessed natives") then
                table.insert(requests, U.guess_reset)
            end
            ui.same_line()
            -- Resets: click twice within 3 seconds.
            local function reset_button(kind, label)
                local armed = reset_armed == kind and U.clock - reset_armed_at < 3
                if ui.button(if armed then label .. ": click again to confirm" else label) then
                    if armed then
                        reset_armed = nil
                        table.insert(requests, function() run_reset(kind) end)
                    else
                        reset_armed, reset_armed_at = kind, U.clock
                    end
                end
            end
            reset_button("licence", "Reset licence")
            ui.same_line()
            reset_button("unstick", "Fix stuck stop / stars")
            ui.same_line()
            reset_button("all", "Reset everything")
            if ui.button("Test notice") then
                table.insert(requests, function()
                    U.text("Leonida Traffic Court", "Test notice: Speed Trap notices look like this, above the minimap.")
                end)
            end
            ui.text("Speed Trap " .. VERSION)
        end)
    end)
end

log("Speed Trap " .. VERSION .. " loaded")
