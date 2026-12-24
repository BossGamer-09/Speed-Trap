--!nonstrict
-- Speed Trap driving record: licence points, suspensions, repeat-offender fines, warrants for unpaid
-- tickets, cars the police know, and the ticket history. All times are in game minutes (U.game_minutes).
local U = require("speed_trap_util")
local C = U.C

local M = {}
local DAY = 1440
local floor = math.floor

-- points = { {at = game minute, n = points} ... }, history newest first.
local rec = {
    points = U.load("rec_points", {}),
    suspended_until = U.load("rec_suspended_until", 0),
    suspensions = U.load("rec_suspensions", 0),
    history = U.load("rec_history", {}),
    cars = U.load("rec_cars", {}),         -- model key -> game minute it was last ticketed / evaded
    unpaid = U.load("unpaid", 0),
}

local function save()
    U.save("rec_points", rec.points)
    U.save("rec_suspended_until", rec.suspended_until)
    U.save("rec_suspensions", rec.suspensions)
    U.save("rec_history", rec.history)
    U.save("rec_cars", rec.cars)
    U.save("unpaid", rec.unpaid)
end
M.save = save

-- Once: before 2.0.1 every ticket put the car on file, so cops kept pulling it over. Clear those.
if not U.load("cars_cleared_201", false) then
    rec.cars = {}
    U.save("rec_cars", rec.cars)
    U.save("cars_cleared_201", true)
end

-- ------------------------------------------------------------------ points

function M.points()
    local now, total = U.game_minutes, 0
    for _, p in ipairs(rec.points) do
        if now - p.at < C.points_expire_days * DAY then
            total += p.n
        end
    end
    return total
end

local LABEL = {
    warning = "Warning",
    speeding = "Speeding",
    reckless = "Reckless driving",
    red_light = "Running a red light",
    pavement = "Driving on the pavement",
    wrong_way = "Driving the wrong way",
    weaving = "Unsafe lane changes",
    dui = "Driving under the influence",
    suspended = "Driving while suspended",
    warrant = "Unpaid ticket warrant",
    warrant_fee = "Unpaid ticket warrant",
    known = "Plate check",
    evading = "Failing to stop for police",
    detector = "Radar detector",
    school = "Speeding in a school zone",
    work = "Speeding in a work zone",
    camera = "Speed camera",
    toll = "Toll",
}
M.LABEL = LABEL

function M.label(kind)
    return LABEL[kind] or kind
end

function M.points_for(kind, over)
    local P = C.points
    if kind == "speeding" or kind == "school" or kind == "work" or kind == "camera" then
        local n = if over >= 26 then P.speeding_26 elseif over >= 16 then P.speeding_16 else P.speeding
        if kind == "school" or kind == "work" then
            n += P.zone_extra
        end
        return n
    end
    return P[kind] or 0
end

-- ------------------------------------------------------------------ suspension

function M.suspended()
    return U.game_minutes < rec.suspended_until
end

function M.suspended_days_left()
    return math.max(0, (rec.suspended_until - U.game_minutes) / DAY)
end

local function suspend(days, why)
    local untilm = math.max(rec.suspended_until, U.game_minutes) + days * DAY
    rec.suspended_until = untilm
    rec.suspensions += 1
    -- The points that caused it are served.
    rec.points = {}
    U.text("Leonida DMV", string.format("LICENCE SUSPENDED: %s. %d game days. Police will stop you if seen driving.", why, days))
    U.log(string.format("licence suspended %d days (%s)", days, why))
end

-- ------------------------------------------------------------------ repeat offenders

function M.recent_tickets()
    local now, n = U.game_minutes, 0
    for _, h in ipairs(rec.history) do
        if h.fine and h.fine > 0 and h.kind ~= "toll" and now - (h.at or 0) < C.repeat_window_days * DAY then
            n += 1
        end
    end
    return n
end

function M.repeat_multiplier()
    return math.min(C.repeat_max_multiplier, 1 + C.repeat_step * M.recent_tickets())
end

function M.clean()
    return M.points() == 0 and M.recent_tickets() == 0
end

-- ------------------------------------------------------------------ unpaid and warrants

function M.unpaid()
    return rec.unpaid
end
function M.add_unpaid(n)
    local had = M.warrant()
    rec.unpaid += n
    save()
    if not had and M.warrant() then
        U.text("Leonida Traffic Court", string.format("WARRANT: you owe %s in unpaid tickets. Police will stop you on sight.", U.money(rec.unpaid)))
    end
end
function M.clear_unpaid()
    local n = rec.unpaid
    rec.unpaid = 0
    save()
    return n
end
function M.warrant()
    return C.warrant_threshold > 0 and rec.unpaid >= C.warrant_threshold
end

-- ------------------------------------------------------------------ cars the police know

local function car_key(model)
    return if model == nil then nil else tostring(model)
end

function M.mark_car(model)
    local k = car_key(model)
    if k then
        rec.cars[k] = U.game_minutes
    end
end

-- Recently ticketed or evaded in this car (the plate is on file).
function M.car_hot(model)
    local k = car_key(model)
    local at = k and rec.cars[k]
    return at ~= nil and U.game_minutes - at < C.car_heat_days * DAY
end

function M.cool_car(model)
    local k = car_key(model)
    if k then
        rec.cars[k] = nil
        save()
    end
end

-- ------------------------------------------------------------------ history

function M.history()
    return rec.history
end

-- entry: { kind, fine, mph?, limit?, where?, how = "stop"|"mail"|"camera"|..., paid = "bank"|"cash"|"unpaid"|nil }
-- Adds points, history and car heat. Returns the points added.
function M.add(entry, model)
    entry.at = U.game_minutes
    entry.stamp = U.stamp()
    local n = if entry.kind == "toll" then 0 else M.points_for(entry.kind, entry.over or 0)
    entry.points = n
    table.insert(rec.history, 1, entry)
    while #rec.history > C.history_size do
        table.remove(rec.history)
    end
    if n > 0 then
        table.insert(rec.points, { at = U.game_minutes, n = n })
    end
    -- Only evading puts the car on file (a ticket you took at the window is settled).
    if entry.kind == "evading" then
        M.mark_car(model)
    end
    if entry.kind == "dui" and C.dui_suspension_days > 0 then
        suspend(C.dui_suspension_days, "Driving under the influence")
    elseif M.points() >= C.suspension_points then
        suspend(C.suspension_days, string.format("%d points on your licence", M.points()))
    elseif entry.kind == "suspended" and C.suspended_extra_days > 0 then
        suspend(C.suspended_extra_days, "Driving while suspended")
    end
    save()
    return n
end

-- ------------------------------------------------------------------ court, traffic school, insurance

local NOT_CONTESTABLE = { toll = true, warning = true, evading = true, warrant = true, warrant_fee = true,
    known = true, suspended = true, dui = true }

-- The chance of winning in court (0-1), or nil when this ticket can't be contested.
function M.contest_chance(h)
    if not h or h.contest or NOT_CONTESTABLE[h.kind] or (h.fine or 0) <= 0 then
        return nil
    end
    if U.game_minutes - (h.at or 0) > C.contest_days * DAY then
        return nil
    end
    local K = C.contest
    local chance = if h.how == "camera" or h.kind == "camera" then K.camera_chance
        elseif h.kind == "reckless" then K.reckless_chance
        else K.base_chance
    chance -= math.max(0, (h.over or 0) - C.ticket_from_mph) * K.per_mph_over
    if M.points() - (h.points or 0) <= 0 then
        chance += K.clean_record_bonus
    end
    return math.clamp(chance, K.min_chance, K.max_chance)
end

-- Records the verdict. A dismissed ticket loses its points.
function M.contest_result(h, won)
    h.contest = if won then "dismissed" else "upheld"
    if won and (h.points or 0) > 0 then
        for i, p in ipairs(rec.points) do
            if p.at == h.at and p.n == h.points then
                table.remove(rec.points, i)
                break
            end
        end
    end
    save()
end

-- Refunds a dismissed ticket's unpaid part. Returns what is still to refund in money.
function M.reduce_unpaid(n)
    local cut = math.min(rec.unpaid, n)
    rec.unpaid -= cut
    save()
    return n - cut
end

local school_at = U.load("rec_school_at", -1e9)

function M.school_days_left()
    return math.max(0, (school_at + C.traffic_school.every_days * DAY - U.game_minutes) / DAY)
end

-- Takes up to n points off, oldest first. Returns how many came off.
function M.attend_school(n)
    school_at = U.game_minutes
    U.save("rec_school_at", school_at)
    table.sort(rec.points, function(a, b) return a.at < b.at end)
    local off = 0
    local now = U.game_minutes
    local i = 1
    while off < n and i <= #rec.points do
        local p = rec.points[i]
        if now - p.at < C.points_expire_days * DAY then
            local take = math.min(p.n, n - off)
            p.n -= take
            off += take
        end
        if p.n <= 0 then
            table.remove(rec.points, i)
        else
            i += 1
        end
    end
    save()
    return off
end

-- Weekly car insurance: a base rate plus a surcharge per licence point, more while suspended.
function M.insurance_premium()
    local I = C.insurance
    local p = I.base + I.per_point * M.points()
    if M.suspended() then
        p *= I.suspended_factor
    end
    return math.floor(p + 0.5)
end

local insured_week = U.load("rec_insured_week", nil)

-- How many weekly premiums are due now (0 most of the time).
function M.insurance_due()
    local week = math.floor(U.game_minutes / (7 * DAY))
    if insured_week == nil then
        insured_week = week -- first run: nothing owed for the past
        U.save("rec_insured_week", week)
        return 0
    end
    local due = math.clamp(week - insured_week, 0, 4)
    if due > 0 then
        insured_week = week
        U.save("rec_insured_week", week)
    end
    return due
end

-- A clean licence: no points, suspension, unpaid tickets (so no warrant) or cars on file. Keeps the
-- ticket history.
function M.reset_licence()
    rec.points = {}
    rec.suspended_until = 0
    rec.suspensions = 0
    rec.cars = {}
    rec.unpaid = 0
    save()
end

-- Everything, including the history and the traffic school timer.
function M.reset()
    school_at = -1e9
    U.save("rec_school_at", school_at)
    rec.points = {}
    rec.suspended_until = 0
    rec.suspensions = 0
    rec.history = {}
    rec.cars = {}
    rec.unpaid = 0
    save()
end

function M.summary()
    return {
        points = M.points(),
        suspended = M.suspended(),
        days_left = M.suspended_days_left(),
        suspensions = rec.suspensions,
        unpaid = rec.unpaid,
        warrant = M.warrant(),
        recent = M.recent_tickets(),
        multiplier = M.repeat_multiplier(),
    }
end

-- Expired points are dropped now and then so the save stays small.
local prune_at = 0
function M.tick()
    if U.clock < prune_at then
        return
    end
    prune_at = U.clock + 60
    local now, keep = U.game_minutes, {}
    for _, p in ipairs(rec.points) do
        if now - p.at < C.points_expire_days * DAY then
            table.insert(keep, p)
        end
    end
    if #keep ~= #rec.points then
        rec.points = keep
        save()
    end
    for k, at in pairs(rec.cars) do
        if now - at >= C.car_heat_days * DAY then
            rec.cars[k] = nil
        end
    end
end

return M
