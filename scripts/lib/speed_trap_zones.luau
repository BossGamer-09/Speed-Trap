--!nonstrict
-- Speed Trap zones: school zones, work zones (marked, or found by road cones), speed and red-light
-- cameras, toll points and toll roads. Marked places are saved; add them from the F10 menu where you stand.
local U = require("speed_trap_util")
local C = U.C

local M = {}

-- { kind = "school"|"work"|"camera"|"redlight"|"toll", x, y, z, r }
local places = U.load("zones", {})
for _, z in ipairs(C.preset_zones or {}) do
    table.insert(places, z)
end

local DEFAULT_RADIUS = { school = 150, work = 120, camera = 30, redlight = 25, toll = 20 }

function M.places()
    return places
end

local function save()
    local mine = {}
    for _, z in ipairs(places) do
        if not z.preset then
            table.insert(mine, z)
        end
    end
    U.save("zones", mine)
end

function M.add(kind, p)
    table.insert(places, { kind = kind, x = p.x, y = p.y, z = p.z, r = DEFAULT_RADIUS[kind] or 50 })
    save()
    return "Added a " .. kind .. " zone here."
end

-- Removes the closest marked place within 200 m. Returns a message for the player.
function M.remove_nearest(p)
    local best, bi = 200, nil
    for i, z in ipairs(places) do
        local d = U.dist2d(z, p)
        if d < best and not z.preset then
            best, bi = d, i
        end
    end
    if bi then
        local z = table.remove(places, bi)
        save()
        return "Removed the " .. z.kind .. " zone " .. math.floor(best) .. " m away."
    end
    return "No marked zone within 200 m."
end

function M.clear()
    places = {}
    save()
end

-- ------------------------------------------------------------------ school and work zones

local function school_hours()
    local h = U.hour + U.minute / 60
    local day = U.weekday()
    if day ~= nil and (day == 0 or day == 6) then
        return false
    end
    for _, w in ipairs(C.school_hours) do
        if h >= w[1] and h < w[2] then
            return true
        end
    end
    return false
end

-- Road cones close to you mean road work (5 or more, seen on 3 checks in a row). Model names
-- are checked with IS_MODEL_VALID first.
local cone_keys = nil
local cone_at, cone_near = -99, false
local cone_streak, cone_zone = 0, false   -- checks in a row with (+) or without (-) enough cones
-- A wide area search: if the game ever dies during the first one, cone detection stays off afterwards.
local cones_off = U.load("cones_off", false)
if U.load("probe_cones", false) then
    cones_off = true
    U.save("probe_cones", false)
    U.save("cones_off", true)
    U.log("the game stopped during the first road-cone search; cone detection is off (cones_off in storage)")
end
local cones_proven = false
local function cones_near(p)
    if not C.detect_cones or cones_off then
        return false
    end
    if U.clock - cone_at < 1.5 then
        return cone_near
    end
    cone_at = U.clock
    if cone_keys == nil then
        cone_keys = {}
        for _, name in ipairs(C.cone_models) do
            local key = U.mkey(name)
            if U.N("STREAMING::IS_MODEL_VALID", "u64->b", key) == true then
                table.insert(cone_keys, key)
            end
        end
        U.log(string.format("%d of %d cone models are in this game", #cone_keys, #C.cone_models))
    end
    cone_near = false
    if not cones_proven and #cone_keys > 0 then
        U.save_now("probe_cones", true)
    end
    -- One area search (RydeME's door finder uses it), then the models of what it found.
    if #cone_keys > 0 then
        local wanted = {}
        for _, key in ipairs(cone_keys) do
            wanted[key] = true
        end
        -- Count only cones close to you and at road level (not on a bridge above or a street below).
        local hits = 0
        local need = C.cones_needed or 5
        local rise = C.cone_max_height_m or 3
        for _, e in ipairs(U.objects_near(p, C.cone_radius_m, 300)) do
            if wanted[U.N("ENTITY::GET_ENTITY_MODEL", "h->u64", e)] then
                local q = U.pos(e)
                if q and math.abs(q.z - p.z) <= rise and U.dist2d(q, p) <= C.cone_radius_m then
                    hits += 1
                    if hits >= need then
                        break
                    end
                end
            end
        end
        -- A work zone starts after cones are found on several checks in a row, and ends after a few
        -- checks without them, so a stray group of cones or one pass by a roadside stack doesn't count.
        if hits >= need then
            cone_streak = math.max(cone_streak, 0) + 1
        else
            cone_streak = math.min(cone_streak, 0) - 1
        end
        if cone_streak >= (C.cone_checks_on or 3) then
            cone_zone = true
        elseif cone_streak <= -(C.cone_checks_off or 3) then
            cone_zone = false
        end
        cone_near = cone_zone
    end
    if not cones_proven and #cone_keys > 0 then
        cones_proven = true
        U.save("probe_cones", false)
        U.log("first road-cone search done" .. (if cone_near then ": cones nearby" else ""))
    end
    return cone_near
end

-- The zone you're in and its limit, or nil. `base` is the road's own limit.
function M.limit_at(p, base)
    for _, z in ipairs(places) do
        if (z.kind == "school" or z.kind == "work") and U.dist2d(z, p) <= z.r then
            if z.kind == "school" and school_hours() then
                return "school", math.min(base, C.school_limit_mph)
            elseif z.kind == "work" then
                return "work", math.max(C.work_zone_min_mph, math.min(base, base - C.work_zone_drop_mph))
            end
        end
    end
    if cones_near(p) then
        return "work", math.max(C.work_zone_min_mph, base - C.work_zone_drop_mph)
    end
    return nil, base
end

function M.fine_multiplier(zone)
    if zone == "school" then
        return C.school_fine_multiplier
    elseif zone == "work" then
        return C.work_fine_multiplier
    end
    return 1
end

-- ------------------------------------------------------------------ cameras and toll points

local fired = {}  -- place -> clock when it last charged you

local function ready(z, cooldown)
    local t = fired[z]
    return t == nil or U.clock - t > cooldown
end

-- Calls on_event(kind, place) for a camera or toll you're passing.
-- `over` is mph over the limit; `ran_red` is true when the violations check saw a red light.
function M.tick(p, over, ran_red, on_event)
    for _, z in ipairs(places) do
        if U.dist2d(z, p) <= z.r and math.abs(z.z - p.z) < 12 then
            if z.kind == "camera" and over > C.camera_threshold_mph and ready(z, C.camera_cooldown_seconds) then
                fired[z] = U.clock
                on_event("camera", z)
            elseif z.kind == "redlight" and ran_red and ready(z, C.camera_cooldown_seconds) then
                fired[z] = U.clock
                on_event("redlight", z)
            elseif z.kind == "toll" and ready(z, C.toll_cooldown_seconds) then
                fired[z] = U.clock
                on_event("toll", z)
            end
        end
    end
end

-- ------------------------------------------------------------------ toll roads (by street name)

local toll = { metres = 0, name = nil, last = nil }

local function is_toll_road(name)
    if not name then
        return false
    end
    local s = string.lower(name)
    for _, w in ipairs(C.toll_road_words) do
        if string.find(s, w, 1, true) then
            return true
        end
    end
    return false
end

-- Adds up distance on toll roads; when you leave one, returns its name and the toll owed.
function M.toll_road(p, road_name)
    if not C.toll_roads then
        return nil
    end
    if is_toll_road(road_name) then
        if toll.last then
            local d = U.dist2d(toll.last, p)
            if d < 200 then
                toll.metres += d
            end
        end
        toll.name, toll.last = road_name, p
        return nil
    end
    if toll.name and toll.metres > C.toll_min_metres then
        local amount = math.max(C.toll_minimum, math.floor(toll.metres / 1000 * C.toll_per_km + 0.5))
        local name = toll.name
        toll.metres, toll.name, toll.last = 0, nil, nil
        return name, amount
    end
    if road_name ~= nil then
        toll.metres, toll.name, toll.last = 0, nil, nil
    end
    return nil
end

return M
