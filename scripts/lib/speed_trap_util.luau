--!nonstrict
-- Speed Trap shared helpers: native calls, guessed natives, storage, text, the game clock.
local C = require("speed_trap_config")
local ok_ui, GameUI = pcall(require, "game_ui")

-- This VISE has no vise_helpers module, so the few helpers we need are made here from natives
-- other installed scripts call with these signatures.
local function raw(name, sig, ...)
    local ok, a, b, c = pcall(vise.native.call, name, sig, ...)
    if ok then
        return a, b, c
    end
    return nil
end
local function handle_ok(h)
    if h == nil or h == 0 or h == "0x0000000000000000" then
        return false
    end
    local ok, yes = pcall(vise.native.handle_valid, h)
    return ok and yes == true
end
local H = {}
function H.player_ped()
    local ped = raw("PLAYER::PLAYER_PED_ID", "->h")
    if not handle_ok(ped) then
        ped = raw("PLAYER::GET_PLAYER_PED", "i32->h", 0)
    end
    return if handle_ok(ped) then ped else nil
end
function H.current_vehicle(ped)
    if not handle_ok(ped) then
        return nil
    end
    local v = raw("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
    return if handle_ok(v) then v else nil
end
function H.entity_coords(e)
    if not handle_ok(e) then
        return false
    end
    local x, y, z = raw("ENTITY::GET_ENTITY_COORDS", "h,b->v3", e, true)
    if type(x) == "number" and type(y) == "number" and type(z) == "number" then
        return true, x, y, z
    end
    return false
end
function H.get_wanted_level(ped)
    if not handle_ok(ped) then
        return false
    end
    local level = raw("PLAYER::GET_PLAYER_WANTED_LEVEL", "h->i32", ped)
    return type(level) == "number", level
end

local M = {}
M.C = C
M.H = H
M.clock = 0.0

local TAG = "[SpeedTrap] "
local floor, sqrt = math.floor, math.sqrt
M.MPS_TO_MPH = 2.236936

function M.log(text)
    vise.log(string.format("%s[%.1f] %s", TAG, M.clock, text))
end
function M.dbg(text)
    if C.debug then
        M.log(text)
    end
end

-- ------------------------------------------------------------------ storage

-- Each storage write saves the whole data file to disk (1-2 ms), so saves are queued and written
-- one per frame by flush_saves; saving the same key again before it's written just updates it.
local pending_saves, pending_order = {}, {}
local NIL = {}

function M.load(key, default)
    local q = pending_saves[key]
    if q ~= nil then
        return if q == NIL then default elseif type(q) == type(default) then q else default
    end
    local ok, v = pcall(vise.storage.get, key)
    if ok and type(v) == type(default) then
        return v
    end
    return default
end
function M.save(key, v)
    if pending_saves[key] == nil then
        table.insert(pending_order, key)
    end
    pending_saves[key] = if v == nil then NIL else v
end
-- Written at once: for crash guards, which must be on disk before the risky call.
function M.save_now(key, v)
    if pending_saves[key] ~= nil then
        pending_saves[key] = nil
        local i = table.find(pending_order, key)
        if i then
            table.remove(pending_order, i)
        end
    end
    pcall(vise.storage.set, key, v)
end
-- Writes up to max queued saves (all of them on unload), at most one every quarter second otherwise.
local flush_at = 0
function M.flush_saves(max)
    if (max or 1) <= 1 then
        if M.clock < flush_at or #pending_order == 0 then
            return
        end
        flush_at = M.clock + 0.25
    end
    local n = 0
    while n < (max or 1) and #pending_order > 0 do
        local key = table.remove(pending_order, 1)
        local v = pending_saves[key]
        pending_saves[key] = nil
        if v ~= nil then
            pcall(vise.storage.set, key, if v == NIL then nil else v)
            n += 1
        end
    end
end

-- ------------------------------------------------------------------ natives

local failed = {}
-- Natives other VISE scripts already call with this signature.
function M.N(name, sig, ...)
    local ok, a, b, c = pcall(vise.native.call, name, sig, ...)
    if ok then
        return a, b, c
    end
    if not failed[name] then
        failed[name] = true
        M.log(name .. " failed: " .. tostring(a))
    end
    return nil
end
local N = M.N

-- Natives whose arguments are guessed. A marker is saved before the first call; if the game dies in
-- that call, the next load finds the marker and keeps the native off (the menu can clear it).
M.GUESS_NAMES = {
    radius_blip = "MAP::BLIP_ADD_FOR_RADIUS",
    road_speed_limit = "PATH::_GET_ROAD_NODE_SPEED_LIMIT",
    street_name = "PATH::GET_STREET_NAME_AT_COORD",
    is_ped_a_cop = "PED::_IS_PED_A_COP",
    line_of_sight = "ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY",
    siren = "VEHICLE::SET_VEHICLE_SIREN",
    chase = "TASK::TASK_VEHICLE_CHASE",
    preset = "ENTITY::_OVERRIDE_ENTITY_PRESET",
    stopped_at_lights = "VEHICLE::IS_VEHICLE_STOPPED_AT_TRAFFIC_LIGHTS",
    cam_shaking = "CAMERA::IS_GAMEPLAY_CAM_SHAKING",
    weekday = "CLOCK::GET_CLOCK_DAY_OF_WEEK",
}
local guess_off, guess_seen = {}, {}
for key, name in pairs(M.GUESS_NAMES) do
    if M.load("probe_" .. key, false) then
        guess_off[key] = true
        vise.log(TAG .. "the game stopped during the first call of " .. name .. " last time: it stays off")
    end
end

function M.guess_ready(key)
    return not guess_off[key] and C.natives[key] ~= false
end

function M.guess(key, sig, ...)
    if not M.guess_ready(key) then
        return false
    end
    local name = M.GUESS_NAMES[key]
    local first = not guess_seen[key]
    if first then
        M.save_now("probe_" .. key, true)
        M.log("first call of " .. name .. " (" .. sig .. ")")
    end
    local ok, a, b, c = pcall(vise.native.call, name, sig, ...)
    if first then
        guess_seen[key] = true
        M.save("probe_" .. key, false)
    end
    if not ok then
        guess_off[key] = true
        M.log(name .. " refused, now off: " .. tostring(a))
        return false
    end
    return true, a, b, c
end

function M.guess_reset()
    for key in pairs(M.GUESS_NAMES) do
        guess_off[key] = nil
        guess_seen[key] = nil
        M.save("probe_" .. key, false)
    end
    M.log("guessed natives re-enabled")
end

function M.guess_status()
    local off = {}
    for key, name in pairs(M.GUESS_NAMES) do
        if not M.guess_ready(key) then
            table.insert(off, name)
        end
    end
    table.sort(off)
    return off
end

-- ------------------------------------------------------------------ entities

function M.valid(h)
    if h == nil or h == 0 or h == "0x0000000000000000" then
        return false
    end
    local ok, yes = pcall(vise.native.handle_valid, h)
    return ok and yes == true
end
function M.exists(h)
    return M.valid(h) and N("ENTITY::DOES_ENTITY_EXIST", "h->b", h) == true
end
function M.pos(e)
    local ok, x, y, z = H.entity_coords(e)
    if ok then
        return { x = x, y = y, z = z }
    end
    return nil
end
function M.dist(a, b)
    local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
    return sqrt(dx * dx + dy * dy + dz * dz)
end
function M.dist2d(a, b)
    local dx, dy = a.x - b.x, a.y - b.y
    return sqrt(dx * dx + dy * dy)
end
function M.u32(h)
    if type(h) == "number" and h < 0 then
        h = h + 4294967296
    end
    return h
end
local model_keys = {}
function M.mkey(name)
    if model_keys[name] == nil then
        model_keys[name] = vise.mm3_64(name)
    end
    return model_keys[name]
end
function M.handle_buffer(h)
    local b = buffer.create(16)
    buffer.writestring(b, 0, h)
    return b
end
function M.speed(e)
    local v = N("ENTITY::GET_ENTITY_SPEED", "h->f32", e)
    return if type(v) == "number" then v else 0
end
-- The agency of a police officer, from the area code in their model name: "sheriff", "police" or nil
-- when the model isn't in the table. Cached per ped.
local okA, AGENCIES = pcall(require, "speed_trap_agencies")
if not okA or type(AGENCIES) ~= "table" then
    AGENCIES = {}
end
local agency_of = setmetatable({}, { __mode = "k" })
function M.officer(ped)
    if not ped then
        return nil
    end
    local hit = agency_of[ped]
    if hit ~= nil then
        return hit or nil
    end
    local ok, model = pcall(vise.native.call, "ENTITY::GET_ENTITY_MODEL", "h->u64", ped)
    local a = ok and type(model) == "string" and AGENCIES["0x" .. string.upper(string.sub(model, 3))] or nil
    local info = false
    if a then
        local sheriff = false
        for _, code in ipairs(M.C.sheriff_codes or {}) do
            sheriff = sheriff or code == a.code
        end
        info = { code = a.code, name = a.name, agency = if sheriff then "sheriff" else "police" }
    elseif ok and type(model) == "string" then
        info = { code = "?", name = model, agency = "police" }
    end
    agency_of[ped] = info
    return info or nil
end

function M.heading(e)
    local v = N("ENTITY::GET_ENTITY_HEADING", "h->f32", e)
    return if type(v) == "number" then v else nil
end
-- Smallest difference between two headings in degrees (0..180).
function M.angle(a, b)
    local d = math.abs((a - b) % 360)
    return if d > 180 then 360 - d else d
end

-- People near p, by the entity search RydeME uses (ITEMSETS + _GET_ENTITIES_NEAR_POINT, type 1 = peds).
-- At most `cap` handles; nil entries and invalid handles are skipped.
function M.peds_near(p, radius, cap)
    local out = {}
    local okc, set = pcall(vise.native.call, "ITEMSETS::CREATE_ITEMSET", "b->i32", true)
    if not okc or type(set) ~= "number" then
        return out
    end
    local okn = pcall(vise.native.call, "ENTITY::_GET_ENTITIES_NEAR_POINT", "v3,f32,i32,i32->i32", p.x, p.y, p.z, radius, set, 1)
    if okn then
        local size = N("ITEMSETS::GET_ITEMSET_SIZE", "i32->i32", set)
        if type(size) == "number" then
            for i = 0, math.min(size, cap or 48) - 1 do
                local item = N("ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET", "i32,i32->i32", i, set)
                if type(item) == "number" then
                    local ped = N("MISC::_GET_PED_FROM_INDEXED_ITEM", "i32->h", item)
                    if M.valid(ped) then
                        table.insert(out, ped)
                    end
                end
            end
        end
    end
    pcall(vise.native.call, "ITEMSETS::DESTROY_ITEMSET", "i32->", set)
    return out
end

-- Cars near p (type 2), the way RydeME finds the cars it spawns.
function M.vehicles_near(p, radius, cap)
    local out = {}
    local okc, set = pcall(vise.native.call, "ITEMSETS::CREATE_ITEMSET", "b->i32", true)
    if not okc or type(set) ~= "number" then
        return out
    end
    if pcall(vise.native.call, "ENTITY::_GET_ENTITIES_NEAR_POINT", "v3,f32,i32,i32->i32", p.x, p.y, p.z, radius, set, 2) then
        local size = N("ITEMSETS::GET_ITEMSET_SIZE", "i32->i32", set)
        if type(size) == "number" then
            for i = 0, math.min(size, cap or 48) - 1 do
                local item = N("ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET", "i32,i32->i32", i, set)
                local v = type(item) == "number" and N("MISC::_GET_VEHICLE_FROM_INDEXED_ITEM", "i32->h", item)
                if v and M.valid(v) then
                    table.insert(out, v)
                end
            end
        end
    end
    pcall(vise.native.call, "ITEMSETS::DESTROY_ITEMSET", "i32->", set)
    return out
end

-- Objects near p (type 3), as RydeME's door finder reads them (64-bit set and items).
function M.objects_near(p, radius, cap)
    local out = {}
    local okc, set = pcall(vise.native.call, "ITEMSETS::CREATE_ITEMSET", "b->u64", true)
    if not okc or set == nil or set == "0x0000000000000000" then
        return out
    end
    if pcall(vise.native.call, "ENTITY::_GET_ENTITIES_NEAR_POINT", "v3,f32,u64,i32->i32", p.x, p.y, p.z, radius, set, 3) then
        local size = N("ITEMSETS::GET_ITEMSET_SIZE", "u64->i32", set)
        if type(size) == "number" then
            for i = 0, math.min(size, cap or 300) - 1 do
                local item = N("ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET", "i32,u64->u64", i, set)
                local e = item and item ~= "0x0000000000000000" and N("MISC::_GET_ENTITY_FROM_ITEM", "u64->h", item)
                if e and M.valid(e) then
                    table.insert(out, e)
                end
            end
        end
    end
    pcall(vise.native.call, "ITEMSETS::DESTROY_ITEMSET", "u64->", set)
    return out
end

-- The car a ped is driving, or nil.
function M.driven_by(ped)
    local v = N("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
    if not M.valid(v) then
        return nil
    end
    if N("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", v, -1) == ped then
        return v
    end
    return nil
end

-- GET_CLOSEST_VEHICLE_NODE_WITH_HEADING searches about 25 m.
function M.closest_node(p)
    local out, heading = buffer.create(16), buffer.create(4)
    local found = N("PATH::GET_CLOSEST_VEHICLE_NODE_WITH_HEADING", "v3,buf,buf,i32->b", p.x, p.y, p.z, out, heading, 1)
    if not found then
        return nil
    end
    return { x = buffer.readf32(out, 0), y = buffer.readf32(out, 4), z = buffer.readf32(out, 8) }, buffer.readf32(heading, 0)
end

-- ------------------------------------------------------------------ text

local metric = nil
M.wet_now = false
-- Reads the units setting; call from a tick before the menu uses speed_text.
function M.prime()
    if metric == nil then
        metric = N("MISC::SHOULD_USE_METRIC_MEASUREMENTS", "->b") == true
    end
end
-- Units: 0 follows the game's setting, 1 mph (US sign), 2 km/h (round sign). Set by the main script.
M.units_mode = 0
function M.metric()
    if M.units_mode == 1 then
        return false
    elseif M.units_mode == 2 then
        return true
    end
    return metric == true
end
function M.speed_text(mph)
    if metric == nil then
        metric = N("MISC::SHOULD_USE_METRIC_MEASUREMENTS", "->b") == true
    end
    if M.metric() then
        return string.format("%d km/h", floor(mph * 1.609344 + 0.5))
    end
    return string.format("%d mph", floor(mph + 0.5))
end

function M.money(n)
    local s = tostring(floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    out = out:gsub("^,", "")
    return "$" .. out
end

-- The picture on the notice card: the Traffic Court icon (scripts/speed_trap/icon.png).
local notice_icon, notice_icon_tried = nil, false
-- The phone app sets this to its tile picture; loading the same file twice is refused.
M.shared_icon = nil
local function card_icon()
    if M.shared_icon then
        return M.shared_icon
    end
    if not notice_icon_tried then
        notice_icon_tried = true
        local g = vise.gameui
        if type(g) == "table" and type(g.picture_load) == "function" then
            local ok, key = pcall(g.picture_load, "speed_trap/icon.png", "st_notice_icon")
            if ok and type(key) == "string" then
                notice_icon = key
            else
                notice_icon_tried = false   -- try again later, or use the phone tile's picture
            end
        end
    end
    return notice_icon
end
function M.unload_notice_icon()
    if notice_icon and type(vise.gameui.picture_release) == "function" then
        pcall(vise.gameui.picture_release, notice_icon)
    end
    notice_icon, notice_icon_tried = nil, false
end

-- The card shows two lines, about 40 characters: longer notices are split at word breaks into cards
-- shown one after another ("1/2", "2/2"), so nothing is cut off.
local CARD_CHARS = 40
local card_queue, card_next = {}, 0
local function card_pieces(body)
    body = string.gsub(string.gsub(body, "%c", " "), "%s+", " ")
    if #body <= CARD_CHARS then
        return { body }
    end
    local pieces, cur = {}, ""
    for word in string.gmatch(body, "%S+") do
        if cur ~= "" and #cur + 1 + #word > CARD_CHARS - 4 then
            table.insert(pieces, cur)
            cur = word
        else
            cur = if cur == "" then word else cur .. " " .. word
        end
    end
    if cur ~= "" then
        table.insert(pieces, cur)
    end
    return pieces
end

-- The game's own phone notification (above the minimap, with the notification sound). Same call as
-- Leonida Exchange and RydeME use. Text up to 255 bytes, so long notices need no splitting.
local NOTIFY, CHIME = "VISE::_PHONE_NOTIFY", "VISE::_PHONE_PLAY_SOUND"
local native_ok = nil   -- nil: not checked yet
local native_logged = false
local function has_native()
    if native_ok == nil then
        local ok, hash = pcall(vise.native.resolve, NOTIFY)
        native_ok = ok and type(hash) == "string" and hash ~= ""
        vise.log(TAG .. "native phone notifications " .. (if native_ok then "available" else "unavailable, using cards"))
    end
    return native_ok
end
local function cstr(text)
    text = string.gsub(text, "%c", " ")
    if #text > 255 then
        local i = 253
        while i > 1 and text:byte(i) >= 128 and text:byte(i) < 192 do
            i -= 1
        end
        text = text:sub(1, i - 1) .. "..."
    end
    return buffer.fromstring(text .. "\0")
end
local function show_native(title, body, seconds)
    if not has_native() then
        return false
    end
    local icon = card_icon()
    local picture = if type(icon) == "string" and icon:match("^0[xX]%x+$") then icon else 0
    local ok, id = pcall(vise.native.call, NOTIFY, "u32,buf,buf,buf,u32,u64,u32->u32",
        vise.joaat("speed_trap"), cstr("Traffic Court"), cstr(title), cstr(body), 0, picture,
        math.floor(seconds * 1000))
    local accepted = ok and type(id) == "number" and id > 0
    if not native_logged then
        native_logged = true
        vise.log(TAG .. "first phone notification " .. (if accepted then "accepted" else "refused, using the card: " .. tostring(id)))
    end
    if not accepted then
        return false
    end
    pcall(vise.native.call, CHIME, "u32->b", 0x175D347A)
    return true
end

local icon_logged = false
local function show_card(title, body, seconds)
    if show_native(title, body, seconds) then
        return true
    end
    local gn = vise.gameui
    if gn ~= nil and type(gn.notice) == "function" then
        local pic = card_icon()
        local okn, id = pcall(gn.notice, "card", title, body, pic, seconds)
        if not icon_logged then
            icon_logged = true
            vise.log(TAG .. "first notice card: picture " .. tostring(pic) .. ", accepted " .. tostring(okn and id))
        end
        return okn and type(id) == "number" and id > 0
    end
    return false
end

-- Queues a notice as one or more cards (split when longer than a card holds).
local function enqueue(title, body, seconds)
    local pieces = if has_native() then { body } else card_pieces(body)
    if #pieces == 1 then
        table.insert(card_queue, { title = title, body = pieces[1], seconds = seconds })
    else
        local each = math.max(3.5, math.min(seconds, 5))
        for i, p in ipairs(pieces) do
            table.insert(card_queue, { title = string.format("%s %d/%d", title, i, #pieces), body = p, seconds = each })
        end
    end
    while #card_queue > 12 do
        table.remove(card_queue, 1)
    end
end

-- Record notices (tickets, bills, tolls, court, insurance) arriving close together are merged: they
-- wait until 2 seconds pass with no new one (5 at most), then each sender gets one card.
local MERGE_QUIET, MERGE_MAX = 2.0, 5.0
local batch = nil   -- { first, last, order = { title... }, bodies = { [title] = { body... } } }
local function flush_batch()
    local b = batch
    batch = nil
    for _, title in ipairs(b.order) do
        local list = b.bodies[title]
        local head = if #list > 1 then string.format("%s (%d)", title, #list) else title
        enqueue(head, table.concat(list, " / "), 8)
    end
end

-- Call every tick: flushes merged notices, then shows the next queued card once the one before has
-- had its time.
function M.pump_notices()
    if batch and (M.clock - batch.last >= MERGE_QUIET or M.clock - batch.first >= MERGE_MAX) then
        flush_batch()
    end
    local c = card_queue[1]
    if c and M.clock >= card_next then
        table.remove(card_queue, 1)
        show_card(c.title, c.body, c.seconds)
        card_next = M.clock + c.seconds
    end
end

-- The last 20 notices in full, newest first, for the Traffic Court app's Notices tab.
M.notices = nil
local function remember_notice(title, body)
    if M.notices == nil then
        M.notices = M.load("notices", {})
    end
    table.insert(M.notices, 1, { title = title, body = body, stamp = if M.stamp then M.stamp() else "" })
    while #M.notices > 20 do
        table.remove(M.notices)
    end
    M.save("notices", M.notices)
end
function M.get_notices()
    if M.notices == nil then
        M.notices = M.load("notices", {})
    end
    return M.notices
end

local function has_card()
    local gn = vise.gameui
    return gn ~= nil and type(gn.notice) == "function"
end

-- A live notice (police instructions): shown as soon as the card before it has had its time.
function M.notify(title, body, seconds)
    seconds = seconds or 6
    body = string.gsub(body, "%c", " ")
    pcall(remember_notice, title, body)
    if has_card() then
        enqueue(title, body, seconds)
        M.pump_notices()
        return
    end
    if ok_ui and type(GameUI.hint) == "function" then
        if pcall(GameUI.hint, title, body, seconds) then
            return
        end
    end
    local g = vise.gameui
    if g ~= nil and g.hud ~= nil then
        pcall(g.hud, 6, "", title .. ": " .. body, 0, seconds)
    end
end

-- A record notice from `from` (court, police, toll, DMV, insurer), merged with others that arrive
-- within a few seconds. Messages-app texts were tried in 2.0.1 and removed: VISE 0.9.7 stops the stock
-- chats opening once a mod chat is opened.
-- Which record notices show on screen (all are kept in the app's Notices tab). Set by the main script:
-- 0 all, 1 quiet (police, tickets, court and licence only: no tolls or insurance), 2 police only.
M.notice_mode = 0
local QUIET = { ["Leonida Police"] = true, ["Leonida Traffic Court"] = true, ["Leonida DMV"] = true }
local POLICE = { ["Leonida Police"] = true }
function M.text(from, body)
    local allow = if M.notice_mode == 2 then POLICE elseif M.notice_mode == 1 then QUIET else nil
    if allow and not allow[from] then
        pcall(remember_notice, from, (string.gsub(body, "%c", " ")))
        return
    end
    if not has_card() then
        M.notify(from, body, 8)
        return
    end
    body = string.gsub(body, "%c", " ")
    pcall(remember_notice, from, body)
    if batch == nil then
        batch = { first = M.clock, last = M.clock, order = {}, bodies = {} }
    end
    batch.last = M.clock
    if not batch.bodies[from] then
        batch.bodies[from] = {}
        table.insert(batch.order, from)
    end
    table.insert(batch.bodies[from], body)
end

function M.banner(text, seconds)
    local g = vise.gameui
    if g ~= nil and g.hud ~= nil then
        pcall(g.hud, 6, "", text, 0, seconds or 3)
    end
end

function M.ui_update()
    if ok_ui and type(GameUI.update) == "function" then
        pcall(GameUI.update)
    end
end

-- True during a story mission or a cutscene (natives from Leonida Exchange's lx_game.luau). Checked
-- twice a second; the answer is kept in between.
local mission_at, mission_on, mission_was = -1, false, false
-- True during a cutscene or anything like one, checked 4 times a second: the cutscene native, a
-- scripted camera in place of the gameplay one (the cinematic camera you pick yourself still counts as
-- play), or the screen faded out.
local cutscene_on, cutscene_at, cutscene_why = false, -99, nil
local function flag(name)
    local ok, v = pcall(vise.native.call, name, "->b")
    if ok and type(v) == "boolean" then
        return v
    end
    return nil
end
function M.cutscene_playing()
    if M.clock < cutscene_at then
        return cutscene_on
    end
    cutscene_at = M.clock + 0.25
    local why = nil
    if flag("ANIMSCENE::_IS_CUTSCENE_PLAYING") == true then
        why = "cutscene"
    elseif flag("CAM::IS_SCREEN_FADED_OUT") == true then
        why = "screen faded out"
    elseif flag("CAM::IS_GAMEPLAY_CAM_RENDERING") == false and flag("CAM::IS_CINEMATIC_CAM_RENDERING") == false
        and flag("CAM::IS_CINEMATIC_FIRST_PERSON_VEHICLE_INTERIOR_CAM_RENDERING") ~= true then
        why = "scripted camera"
    end
    local on = why ~= nil
    if on ~= cutscene_on or why ~= cutscene_why then
        vise.log(TAG .. (if on then "hidden: " .. why else "hidden: no (gameplay camera)"))
    end
    cutscene_on, cutscene_why = on, why
    return on
end

function M.mission_active()
    if M.clock < mission_at then
        return mission_on
    end
    mission_at = M.clock + 0.5
    local ok1, m = pcall(vise.native.call, "VISE::_IS_MISSION_ACTIVE", "->b")
    local ok2, cs = pcall(vise.native.call, "ANIMSCENE::_IS_CUTSCENE_PLAYING", "->b")
    mission_on = (ok1 and m == true) or (ok2 and cs == true)
    if not ok1 then
        local g = vise.gameui
        if g ~= nil and type(g.mission_flag) == "function" then
            local ok3, on = pcall(g.mission_flag)
            mission_on = mission_on or (ok3 and on == true)
        end
    end
    if mission_on ~= mission_was then
        mission_was = mission_on
        vise.log(TAG .. (if mission_on then "mission or cutscene: Speed Trap paused" else "no mission: Speed Trap running"))
    end
    return mission_on
end

-- Plays a sound file from scripts/ next to the player.
function M.sound(file, at, volume)
    if not C.sounds or type(vise.audio) ~= "table" or type(vise.audio.play_at) ~= "function" or not at then
        return
    end
    pcall(vise.audio.play_at, file, at.x, at.y, at.z + 0.8, { near = 3.0, far = 12.0, volume = volume or C.sound_volume or 0.7 })
end

-- ------------------------------------------------------------------ the game clock
-- Counts game minutes from the clock's hours and minutes, so a day turning over or a night slept
-- through counts. Saved, so licence suspensions and points last across sessions.

M.game_minutes = M.load("game_minutes", 0)
local last_minute = nil
local clock_at, save_at = 0, 0
M.hour, M.minute = 12, 0

function M.game_tick()
    if M.clock < clock_at then
        return
    end
    clock_at = M.clock + 2
    local h = N("CLOCK::GET_CLOCK_HOURS", "->i32")
    local m = N("CLOCK::GET_CLOCK_MINUTES", "->i32")
    if type(h) ~= "number" or type(m) ~= "number" then
        return
    end
    M.hour, M.minute = h, m
    local now = h * 60 + m
    if last_minute ~= nil then
        M.game_minutes += (now - last_minute) % 1440
    end
    last_minute = now
    if M.clock >= save_at then
        -- Every 2 minutes (each save writes the whole data file); it's also saved on unload.
        save_at = M.clock + 120
        M.save("game_minutes", M.game_minutes)
    end
end

function M.game_day()
    return floor(M.game_minutes / 1440) + 1
end

function M.stamp()
    return string.format("Day %d %02d:%02d", M.game_day(), M.hour, M.minute)
end

function M.is_night()
    local from, to = C.night_from_hour, C.night_to_hour
    if from > to then
        return M.hour >= from or M.hour < to
    end
    return M.hour >= from and M.hour < to
end

-- 0 = Sunday .. 6 = Saturday, or nil when the native is off.
local weekday_cache, weekday_at = nil, -99
function M.weekday()
    if M.clock - weekday_at < 30 then
        return weekday_cache
    end
    weekday_at = M.clock
    local ok, d = M.guess("weekday", "->i32")
    weekday_cache = if ok and type(d) == "number" and d >= 0 and d <= 6 then d else nil
    return weekday_cache
end

-- ------------------------------------------------------------------ weather

local wet = nil
local wet_at = -99
local logged_weather = {}
function M.is_wet()
    if M.clock - wet_at < 10 and wet ~= nil then
        return wet
    end
    wet_at = M.clock
    local h = N("MISC::GET_PREV_WEATHER_TYPE_HASH_NAME", "->u32")
    if type(h) ~= "number" then
        wet = false
        return wet
    end
    h = M.u32(h)
    if not logged_weather[h] then
        logged_weather[h] = true
        M.dbg(string.format("weather hash %08X", h))
    end
    wet = false
    for _, name in ipairs(C.wet_weather) do
        if M.u32(vise.joaat(name)) == h then
            wet = true
        end
    end
    M.wet_now = wet
    return wet
end

return M
