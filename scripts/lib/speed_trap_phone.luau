--!nonstrict
-- Speed Trap phone app "Traffic Court": a tile on the in-game phone's home grid.
-- Tabs: Licence, Tickets, Notices, Road, Zones, Shop, Options.
-- Keys: Left/Right (D-pad) switch tabs, Up/Down move, Enter (A) selects, Backspace (B) goes back or closes.
-- Needs VISE 0.9.7 with the phone extensions (vise.gameui.phone.app_add, overlay_set, picture_rgba).
local Canvas = require("speed_trap_canvas")
local Screen = require("speed_trap_screen")
local C = require("speed_trap_config")

local M = {}
M.__index = M

local TITLE = "Traffic Court"
local APP_ID = "speed_trap"
local ICON = "speed_trap/icon.png"
local TABS = { "LICENCE", "TICKETS", "NOTICES", "ROAD", "ZONES", "SHOP", "OPTIONS" }

local rgb = Canvas.rgb
local COL = {
    bg = rgb(13, 17, 28), panel = rgb(27, 33, 50), sel = rgb(46, 58, 92), line = rgb(60, 70, 98),
    white = rgb(240, 244, 250), dim = rgb(150, 160, 182), amber = rgb(255, 196, 64),
    red = rgb(236, 78, 78), green = rgb(92, 212, 124), blue = rgb(92, 160, 255), black = rgb(10, 10, 10),
}
local MARGIN = 24
local floor = math.floor

local ZONE_ACTIONS = {
    { label = "MARK SCHOOL ZONE", kind = "school" },
    { label = "MARK WORK ZONE", kind = "work" },
    { label = "ADD SPEED CAMERA", kind = "camera" },
    { label = "ADD RED LIGHT CAMERA", kind = "redlight" },
    { label = "ADD TOLL POINT", kind = "toll" },
    { label = "REMOVE NEAREST ZONE", kind = nil },
}

-- Game controls switched off while the app is open (taken from Leonida Exchange's lx_game.luau):
-- the stock phone's own controls, so it doesn't move underneath our screen, and the camera look axes.
local PHONE_CONTROLS = {
    0x911CB09E, 0x0DC15ADD, 0x6319DB71, 0x4403F97F, 0xB1DA5574, 0x05CA7C52,
    0xAD7FCC5B, 0x1AF81D9E, 0xA65EBAB4, 0x65F9EC5B, 0x82A9B758, 0xDEB34313,
    0x43DBF61F, 0x37933367, 0xC7B5340A, 0x308588E6, 0x22A3B800, 0x156F7119,
    0xD596CFB0, 0x771D6E13, 0x7C0162C0, 0x4CF871D0,
}
local CAMERA_LOOK = { 0x3C38CE23, 0x18597A71, 0xA987235F, 0xD2047988, 0x08F8BC6D, 0xA1EB1353, 0xC0651D40, 0x8ED92E16 }
-- The phone's Back / put-away controls: held off briefly after Back closes our app, so the same press
-- doesn't also close the phone.
local HOME_BACK = { 0x308588E6, 0x22A3B800, 0x156F7119, 0x4CF871D0 }
local VEHICLE = { 0xCEFD9220, 0xFEFAB9B4 } -- enter / exit vehicle (F, Y)

local function disable(list, flag)
    for _, key in ipairs(list) do
        pcall(vise.native.call, "PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, key, flag)
    end
end

-- Used by the main script's move mode: keeps the arrow keys and D-pad from working the phone or camera.
function M.block_controls()
    disable(PHONE_CONTROLS, false)
    disable(CAMERA_LOOK, true)
end

local function phone_api()
    local g = vise.gameui
    return if type(g) == "table" then g.phone else nil
end

local function compatible()
    local g, p = vise.gameui, phone_api()
    return type(g) == "table" and type(p) == "table"
        and type(p.app_add) == "function" and type(p.app_poll) == "function"
        and type(p.screen_state) == "function" and type(p.overlay_set) == "function"
        and type(p.is_open) == "function" and type(g.picture_rgba) == "function"
        and type(g.picture_release) == "function" and type(g.picture_load) == "function"
end

-- P: provider from the main script (see speed_trap.luau).
function M.new(P)
    return setmetatable({
        P = P, time = 0, tile = nil, icon = nil, mount_at = 0, warned = false,
        open = false, check_at = 0, opened_at = 0, held_at = nil, pending = nil,
        tab = 1, row = 1, detail = nil, msg = nil, msg_until = 0,
        dirty = true, paint_at = 0, hud_at = 0, input_at = 0, back_until = nil, back_deadline = 0,
        canvas = Canvas.new(), screen = Screen.new("st"), repeat_at = {},
    }, M)
end

-- ------------------------------------------------------------------ input

local function pressed(key, pad)
    local i = vise.input
    if type(i) ~= "table" then
        return false
    end
    if type(i.just_pressed) == "function" and i.just_pressed(key) then
        return true
    end
    return pad ~= nil and type(i.pad_just_pressed) == "function" and i.pad_just_pressed(pad) == true
end

local function down(key, pad)
    local i = vise.input
    if type(i) ~= "table" then
        return false
    end
    if type(i.is_down) == "function" and i.is_down(key) then
        return true
    end
    return pad ~= nil and type(i.pad_is_down) == "function" and i.pad_is_down(pad) == true
end

-- A press, then repeats while held.
function M:rep(key, pad)
    if pressed(key, pad) then
        self.repeat_at[key] = self.time + 0.35
        return true
    end
    if not down(key, pad) then
        self.repeat_at[key] = nil
        return false
    end
    local at = self.repeat_at[key]
    if at and self.time >= at then
        self.repeat_at[key] = self.time + 0.09
        return true
    end
    return false
end

-- ------------------------------------------------------------------ the tile and opening

function M:mount()
    if self.tile or self.time < self.mount_at then
        return
    end
    self.mount_at = self.time + 3
    if not compatible() then
        if not self.warned then
            self.warned = true
            vise.log("[SpeedTrap] phone app off: this VISE has no phone app extensions (VISE 0.9.7 with Leonida Exchange's runtime has them)")
        end
        return
    end
    local g, p = vise.gameui, phone_api()
    if not self.icon then
        local ok, key = pcall(g.picture_load, ICON, "st_tile_icon")
        if ok and type(key) == "string" then
            self.icon = key
        else
            return
        end
    end
    local ok, tile, why = pcall(p.app_add, APP_ID, TITLE, self.icon)
    if ok and type(tile) == "number" then
        self.tile = tile
        vise.log("[SpeedTrap] phone app tile " .. tile)
    elseif why ~= self.tile_why then
        self.tile_why = why
        vise.log("[SpeedTrap] phone app tile waiting: " .. tostring(if ok then why else tile))
    end
end

local function state()
    local ok, s = pcall(phone_api().screen_state)
    return if ok and type(s) == "table" then s else nil
end

function M:claim()
    local s = state()
    if not s or not s.home_active then
        return false
    end
    if s.native_overlay_busy then
        return s.overlay_token == self.tile
    end
    local ok, yes = pcall(phone_api().overlay_set, self.tile, true, TITLE)
    return ok and yes == true
end

function M:hud(on)
    local p = phone_api()
    if not self.tile or type(p.app_hud) ~= "function" then
        return
    end
    if on then
        pcall(p.app_hud, self.tile, nil, "Select", "Back")
    else
        pcall(p.app_hud, self.tile)
    end
end

function M:begin()
    self.open, self.opened_at, self.held_at = true, self.time, nil
    self.input_at = self.time + 0.3   -- the press that opened the app is not a selection
    self.back_until = nil
    self.screen:new_session()
    self.tab, self.row, self.detail, self.dirty = 1, 1, nil, true
    self.editing = false
    self.check_at = self.time + 0.2
    self:hud(true)
    vise.log("[SpeedTrap] phone app opened")
end

function M:finish(why)
    if self.open then
        vise.log("[SpeedTrap] phone app closed: " .. tostring(why))
    end
    self.open, self.detail = false, nil
    self:hud(false)
    if self.tile then
        pcall(phone_api().overlay_set, self.tile, false)
    end
end

-- ------------------------------------------------------------------ actions

function M:say(text)
    self.msg, self.msg_until, self.dirty = text, self.time + 3.5, true
end

function M:rows()
    local P = self.P
    local t = TABS[self.tab]
    if t == "LICENCE" then
        return if P.summary().unpaid > 0 then 1 else 0
    elseif t == "TICKETS" then
        return #P.history()
    elseif t == "NOTICES" then
        return if P.notices then #P.notices() else 0
    elseif t == "ZONES" then
        return #ZONE_ACTIONS
    elseif t == "SHOP" then
        return 3
    elseif t == "OPTIONS" then
        return if P.settings then #P.settings() else 0
    end
    return 0
end

function M:select()
    local P, t = self.P, TABS[self.tab]
    if t == "LICENCE" then
        if P.summary().unpaid > 0 then
            self:say(P.act("pay"))
        end
    elseif t == "TICKETS" then
        local h = P.history()[self.row]
        if h then
            self.detail = h
        end
    elseif t == "ZONES" then
        local a = ZONE_ACTIONS[self.row]
        if a then
            self:say(if a.kind then P.act("add_zone", a.kind) else P.act("remove_zone"))
        end
    elseif t == "SHOP" then
        if self.row == 1 then
            self:say(if P.detector().owned then P.act("toggle_detector") else P.act("buy_detector"))
        elseif self.row == 2 then
            self:say(P.act("school"))
        else
            self:say(P.act("toggle_enabled"))
        end
    elseif t == "OPTIONS" and P.settings then
        local r = P.settings()[self.row]
        if r and r.action then
            -- Moving something on screen: close the app so it can be seen.
            P.setting_change(self.row, 0)
            self:finish("move mode")
            return
        elseif r and r.number then
            self.editing = true
        elseif r then
            P.setting_change(self.row, 0)
        end
    end
    self.dirty = true
end

-- Returns false when Back should close the app.
function M:input()
    if self.editing then
        -- Changing a number on the Options tab: Left/Right change it, A or B is done.
        if self:rep("LEFT", "DPAD_LEFT") then
            self.P.setting_change(self.row, -1)
            self.dirty = true
        elseif self:rep("RIGHT", "DPAD_RIGHT") then
            self.P.setting_change(self.row, 1)
            self.dirty = true
        elseif pressed("ENTER", "A") or pressed("BACKSPACE", "B") then
            self.editing, self.dirty = false, true
        end
        return true
    end
    if self:rep("LEFT", "DPAD_LEFT") and not self.detail then
        self.tab = (self.tab - 2) % #TABS + 1
        self.row, self.dirty = 1, true
    elseif self:rep("RIGHT", "DPAD_RIGHT") and not self.detail then
        self.tab = self.tab % #TABS + 1
        self.row, self.dirty = 1, true
    end
    local n = self:rows()
    if n > 0 and not self.detail then
        if self:rep("UP", "DPAD_UP") then
            self.row = (self.row - 2) % n + 1
            self.dirty = true
        elseif self:rep("DOWN", "DPAD_DOWN") then
            self.row = self.row % n + 1
            self.dirty = true
        end
        if self.row > n then
            self.row = n
        end
    end
    if pressed("ENTER", "A") then
        if not self.detail then
            self:select()
        elseif self.P.contest_chance(self.detail) then
            self:say(self.P.act("contest", self.detail))
            self.dirty = true
        end
    end
    if pressed("BACKSPACE", "B") then
        if self.detail then
            self.detail, self.dirty = nil, true
        else
            return false
        end
    end
    return true
end

-- ------------------------------------------------------------------ painting

function M:header()
    local c = self.canvas
    c:rect(0, 0, 512, 112, COL.panel)
    -- A small speed-limit sign as the logo.
    c:disc(62, 56, 34, COL.red)
    c:disc(62, 56, 26, COL.white)
    c:text(62 - Canvas.text_width("ST", 3) / 2, 46, "ST", 3, COL.black)
    c:text(112, 30, "TRAFFIC COURT", 4, COL.white)
    c:text(114, 72, "LEONIDA DMV", 2, COL.dim)
    -- Tabs.
    -- Each tab is as wide as its name plus an equal share of the spare room, so all seven fit.
    local used = 0
    for _, name in ipairs(TABS) do
        used += Canvas.text_width(name, 2)
    end
    local pad = (512 - used) / #TABS
    local x = 0
    for i, name in ipairs(TABS) do
        local w = Canvas.text_width(name, 2) + pad
        local x0, x1 = floor(x + 0.5), floor(x + w + 0.5)
        local on = i == self.tab
        c:rect(x0, 112, x1 - x0, 48, if on then COL.sel else COL.bg)
        if on then
            c:rect(x0, 156, x1 - x0, 4, COL.amber)
        end
        c:text(x0 + floor(pad / 2 + 0.5), 129, name, 2, if on then COL.white else COL.dim)
        x += w
    end
end

function M:footer()
    local c = self.canvas
    if self.msg and self.time < self.msg_until then
        c:rect(0, 880, 512, 64, COL.sel)
        local lines = Canvas.wrap(self.msg, 38)
        for i = 1, math.min(2, #lines) do
            c:text(MARGIN, 888 + (i - 1) * 24, lines[i], 2, COL.amber)
        end
    end
    c:rect(0, 952, 512, 72, COL.panel)
    local hint = if self.editing then "< > CHANGE   A / B: DONE" elseif self.detail and self.P.contest_chance(self.detail) then "A/ENTER: CONTEST   B: BACK"
        elseif self.detail then "B / BACKSPACE: BACK" else "< > TABS   ^ v MOVE   A/ENTER: SELECT"
    c:text(MARGIN, 968, hint, 2, COL.dim)
    c:text(MARGIN, 994, "B / BACKSPACE: CLOSE", 2, COL.dim)
end

function M:item(y, label, value, selected, value_color)
    local c = self.canvas
    c:rect(MARGIN - 8, y - 10, 512 - 2 * (MARGIN - 8), 50, if selected then COL.sel else COL.panel)
    if selected then
        c:rect(MARGIN - 8, y - 10, 6, 50, COL.amber)
    end
    c:text(MARGIN + 6, y + 4, label, 2, COL.white)
    if value then
        c:right(512 - MARGIN - 6, y + 4, value, 2, value_color or COL.dim)
    end
end

function M:kv(y, key, value, color)
    local c = self.canvas
    c:text(MARGIN, y, key, 2, COL.dim)
    c:right(512 - MARGIN, y, value, 2, color or COL.white)
end

function M:licence()
    local c, P = self.canvas, self.P
    local s, st = P.summary(), P.stats()
    local y = 190
    local ok = not s.suspended
    c:rect(MARGIN - 8, y, 512 - 2 * (MARGIN - 8), 110, if ok then rgb(24, 60, 38) else rgb(80, 24, 28))
    c:text(MARGIN + 8, y + 16, "DRIVING LICENCE", 2, COL.dim)
    c:text(MARGIN + 8, y + 48, if ok then "VALID" else "SUSPENDED", 5, if ok then COL.green else COL.red)
    if not ok then
        c:right(512 - MARGIN - 8, y + 16, string.format("%.1f DAYS LEFT", s.days_left), 2, COL.white)
    end
    y += 136
    c:text(MARGIN, y, string.format("POINTS %d / %d", s.points, P.suspension_points), 3, COL.white)
    y += 34
    local bar = 512 - 2 * MARGIN
    c:rect(MARGIN, y, bar, 18, COL.line)
    local fill = math.clamp(s.points / math.max(1, P.suspension_points), 0, 1)
    c:rect(MARGIN, y, floor(bar * fill), 18, if fill >= 0.75 then COL.red elseif fill >= 0.4 then COL.amber else COL.green)
    y += 46
    self:kv(y, "UNPAID TICKETS", P.money(s.unpaid), if s.unpaid > 0 then COL.amber else COL.white)
    y += 30
    if s.warrant then
        c:text(MARGIN, y, "WARRANT OUT FOR YOUR ARREST", 2, COL.red)
        y += 30
    end
    self:kv(y, "REPEAT FINE RATE", string.format("X%.2f", s.multiplier))
    y += 30
    self:kv(y, "TICKETS (7 DAYS)", tostring(s.recent))
    y += 30
    self:kv(y, "SUSPENSIONS", tostring(s.suspensions))
    local ins = P.insurance()
    if ins then
        y += 30
        self:kv(y, "INSURANCE / WEEK", P.money(ins), if s.points > 0 then COL.amber else COL.white)
    end
    y += 40
    c:rect(MARGIN, y, 512 - 2 * MARGIN, 2, COL.line)
    y += 18
    self:kv(y, "TICKETS", tostring(st.tickets))
    y += 30
    self:kv(y, "STOPS / BILLS", string.format("%d / %d", st.stops, st.bills))
    y += 30
    self:kv(y, "WARNINGS", tostring(st.warnings))
    y += 30
    self:kv(y, "EVADED", tostring(st.evaded), if st.evaded > 0 then COL.red else COL.white)
    y += 30
    self:kv(y, "TOTAL PAID", P.money(st.paid))
    y += 30
    self:kv(y, "WORST", string.format("%d MPH OVER", st.worst_over))
    y += 44
    if s.unpaid > 0 then
        self:item(y, "PAY UNPAID TICKETS", P.money(s.unpaid), self.row == 1, COL.amber)
    end
end

function M:tickets()
    local c, P = self.canvas, self.P
    local list = P.history()
    if #list == 0 then
        c:center(400, "NO TICKETS", 3, COL.dim)
        c:center(440, "KEEP IT THAT WAY", 2, COL.dim)
        return
    end
    local per = 12
    local first = math.max(1, math.min(self.row - floor(per / 2), #list - per + 1))
    local y = 186
    for i = first, math.min(#list, first + per - 1) do
        local h = list[i]
        local sel = i == self.row
        c:rect(MARGIN - 8, y, 512 - 2 * (MARGIN - 8), 54, if sel then COL.sel else COL.panel)
        if sel then
            c:rect(MARGIN - 8, y, 6, 54, COL.amber)
        end
        local label = string.sub(P.label(h.kind), 1, 22)
        local color = if h.kind == "warning" then COL.green elseif h.kind == "toll" then COL.blue else COL.white
        c:text(MARGIN + 6, y + 8, label, 2, color)
        c:text(MARGIN + 6, y + 32, h.stamp or "", 1, COL.dim)
        c:right(512 - MARGIN - 6, y + 8, if (h.fine or 0) > 0 then P.money(h.fine) else "NO FINE", 2,
            if h.paid == "unpaid" then COL.amber else COL.dim)
        if (h.points or 0) > 0 then
            c:right(512 - MARGIN - 6, y + 32, string.format("+%d PTS", h.points), 1, COL.red)
        end
        y += 58
    end
    c:right(512 - MARGIN, 890 - 26, string.format("%d / %d", self.row, #list), 1, COL.dim)
end

-- Every notice in full, newest first. Up/Down scrolls one notice at a time.
function M:notices()
    local c, P = self.canvas, self.P
    local list = if P.notices then P.notices() else {}
    if #list == 0 then
        c:center(400, "NO NOTICES YET", 3, COL.dim)
        return
    end
    local y = 182
    for i = math.max(1, self.row), #list do
        local n = list[i]
        local lines = Canvas.wrap(tostring(n.body or ""), 36)
        local h = 40 + #lines * 24
        if y + h > 872 then
            break
        end
        local sel = i == self.row
        c:rect(MARGIN - 8, y, 512 - 2 * (MARGIN - 8), h, if sel then COL.sel else COL.panel)
        if sel then
            c:rect(MARGIN - 8, y, 6, h, COL.amber)
        end
        c:text(MARGIN + 6, y + 8, string.sub(tostring(n.title or ""), 1, 22), 2, COL.amber)
        c:right(512 - MARGIN - 6, y + 12, tostring(n.stamp or ""), 1, COL.dim)
        for j, line in ipairs(lines) do
            c:text(MARGIN + 6, y + 30 + (j - 1) * 24, line, 2, COL.white)
        end
        y += h + 6
    end
    c:right(512 - MARGIN, 864, string.format("%d / %d", self.row, #list), 1, COL.dim)
end

function M:ticket_detail(h)
    local c, P = self.canvas, self.P
    local y = 190
    c:rect(MARGIN - 8, y, 512 - 2 * (MARGIN - 8), 640, COL.panel)
    c:rect(MARGIN - 8, y, 512 - 2 * (MARGIN - 8), 6, if h.kind == "warning" then COL.green else COL.red)
    y += 24
    c:text(MARGIN + 6, y, if h.kind == "warning" then "WARNING" elseif h.kind == "toll" then "TOLL RECEIPT" else "CITATION", 4, COL.white)
    y += 50
    for _, line in ipairs(Canvas.wrap(P.label(h.kind), 30)) do
        c:text(MARGIN + 6, y, line, 2, COL.amber)
        y += 26
    end
    y += 14
    local function row(k, v, color)
        c:text(MARGIN + 6, y, k, 2, COL.dim)
        c:right(512 - MARGIN - 6, y, v, 2, color or COL.white)
        y += 32
    end
    row("WHEN", h.stamp or "?")
    if h.where then
        row("WHERE", string.sub(tostring(h.where), 1, 20))
    end
    if h.mph and h.limit then
        row("SPEED", P.speed_text(h.mph), COL.red)
        row("LIMIT", P.speed_text(h.limit))
    end
    if h.how then
        row("BY", string.sub(tostring(h.how), 1, 20))
    end
    row("FINE", if (h.fine or 0) > 0 then P.money(h.fine) else "NONE", COL.amber)
    if h.paid then
        row("PAID", string.upper(tostring(h.paid)), if h.paid == "unpaid" then COL.red else COL.green)
    end
    row("POINTS", tostring(h.points or 0), if (h.points or 0) > 0 then COL.red else COL.white)
    local chance = P.contest_chance(h)
    if h.contest then
        row("COURT", string.upper(h.contest), if h.contest == "dismissed" then COL.green else COL.red)
    elseif chance then
        row("CONTEST", string.format("%s, %d%% CHANCE", P.money(P.court_fee), floor(chance * 100 + 0.5)), COL.amber)
    end
    if h.extras and h.extras ~= "" then
        y += 8
        c:text(MARGIN + 6, y, "ALSO:", 2, COL.dim)
        y += 26
        for _, line in ipairs(Canvas.wrap(string.gsub(h.extras, "_", " "), 34)) do
            c:text(MARGIN + 6, y, line, 2, COL.white)
            y += 24
        end
    end
end

function M:road()
    local c, P = self.canvas, self.P
    local r = P.road()
    -- The speed-limit sign.
    local cx, cy = 256, 330
    c:disc(cx, cy, 120, COL.red)
    c:disc(cx, cy, 96, COL.white)
    local lim = tostring(floor(P.limit_number(r.limit)))
    c:text(cx - Canvas.text_width(lim, 10) / 2, cy - 35, lim, 10, COL.black)
    c:center(470, P.unit(), 2, COL.dim)
    local over = r.on and r.mph - r.limit or 0
    local scol = if over >= P.ticket_from then COL.red elseif over > 0 then COL.amber else COL.green
    local sp = tostring(floor(P.limit_number(r.mph) + 0.5))
    c:center(508, "YOUR SPEED", 2, COL.dim)
    c:text(256 - Canvas.text_width(sp, 7) / 2, 540, sp, 7, scol)
    local y = 620
    self:kv(y, "ROAD", string.sub(r.name or "UNKNOWN", 1, 22))
    y += 32
    self:kv(y, "TYPE", string.upper(r.class or "?"))
    y += 32
    if r.zone then
        self:kv(y, "ZONE", string.upper(r.zone) .. " ZONE", COL.amber)
        y += 32
    end
    if not r.on then
        self:kv(y, "STATUS", "OFF ROAD", COL.dim)
        y += 32
    end
    local cond = {}
    if r.wet then table.insert(cond, "RAIN") end
    if r.night then table.insert(cond, "NIGHT") end
    if r.drunk then table.insert(cond, "IMPAIRED") end
    self:kv(y, "CONDITIONS", if #cond > 0 then table.concat(cond, " ") else "CLEAR", if r.drunk then COL.red else COL.white)
    y += 32
    self:kv(y, "TICKET FROM", "+" .. tostring(floor(P.limit_number(P.ticket_from) + 0.5)) .. " " .. P.unit())
    y += 32
    local d = P.detector()
    self:kv(y, "RADAR DETECTOR", if not d.owned then "NONE" elseif d.on then "ON" else "OFF", if d.on then COL.green else COL.dim)
end

function M:zones()
    local c, P = self.canvas, self.P
    c:text(MARGIN, 190, "MARK WHERE YOU STAND", 2, COL.dim)
    c:text(MARGIN, 216, string.format("%d ZONES MARKED", P.zone_count()), 2, COL.white)
    local y = 266
    for i, a in ipairs(ZONE_ACTIONS) do
        self:item(y, a.label, nil, i == self.row)
        y += 60
    end
    y += 10
    for _, line in ipairs(Canvas.wrap("School zones apply 7-9 and 14-16 on school days. Cameras bill you by mail.", 38)) do
        c:text(MARGIN, y, line, 2, COL.dim)
        y += 24
    end
end

function M:shop()
    local c, P = self.canvas, self.P
    local d = P.detector()
    local y = 200
    self:item(y, "RADAR DETECTOR", if not d.owned then P.money(P.detector_price) elseif d.on then "ON" else "OFF",
        self.row == 1, if d.on then COL.green else COL.amber)
    y += 60
    local sc = P.school()
    self:item(y, string.format("TRAFFIC SCHOOL -%d PTS", sc.points),
        if sc.days_left > 0 then string.format("IN %.1fD", sc.days_left) else P.money(sc.price), self.row == 2,
        if sc.days_left > 0 then COL.dim else COL.amber)
    y += 60
    self:item(y, "SPEED TRAP MOD", if P.enabled() then "ON" else "OFF", self.row == 3, if P.enabled() then COL.green else COL.red)
    y += 80
    local text = if d.owned
        then "Your detector beeps when police radar is ahead. It is illegal: if an officer finds it at a stop you are fined and may lose it."
        else "A radar detector beeps when police radar is ahead. Illegal in Leonida: fined if found at a traffic stop."
    for _, line in ipairs(Canvas.wrap(text, 38)) do
        c:text(MARGIN, y, line, 2, COL.dim)
        y += 24
    end
end

function M:options()
    local c, P = self.canvas, self.P
    local rows = if P.settings then P.settings() else {}
    -- 12 rows fit above the message box; the list scrolls to keep the selected row in view.
    local SHOW = 12
    local first = math.clamp(self.row - SHOW + 1, 1, math.max(1, #rows - SHOW + 1))
    local y = 196
    for i = first, math.min(#rows, first + SHOW - 1) do
        local r = rows[i]
        local sel = i == self.row
        local text = if sel and self.editing then "< " .. r.text .. " >" else r.text
        local color = if sel and self.editing then COL.amber elseif r.armed then COL.red elseif r.action or r.reset then COL.amber elseif r.number then COL.white elseif r.on then COL.green else COL.red
        self:item(y, r.label, text, sel, color)
        y += 56
    end
    if first > 1 then
        c:right(512 - MARGIN, 166, "^ MORE", 2, COL.dim)
    end
    if first + SHOW - 1 < #rows then
        c:right(512 - MARGIN, y - 6, "v MORE", 2, COL.dim)
    end
end

function M:paint()
    local c = self.canvas
    c:clear(COL.bg)
    self:header()
    local t = TABS[self.tab]
    if self.detail then
        self:ticket_detail(self.detail)
    elseif t == "LICENCE" then
        self:licence()
    elseif t == "TICKETS" then
        self:tickets()
    elseif t == "NOTICES" then
        self:notices()
    elseif t == "ROAD" then
        self:road()
    elseif t == "ZONES" then
        self:zones()
    elseif t == "SHOP" then
        self:shop()
    else
        self:options()
    end
    self:footer()
end

-- ------------------------------------------------------------------ tick

function M:tick(dt)
    self.time += math.clamp(dt or 0, 0, 0.25)
    local g = vise.gameui
    if type(g) ~= "table" or (type(g.available) == "function" and not g.available()) then
        if self.open then
            self:finish("ui unavailable")
        end
        self.screen:tick(self.time, false)
        return
    end
    self:mount()
    if not self.tile then
        return
    end
    local p = phone_api()
    local ok_o, home = pcall(p.is_open)
    home = ok_o and home == true

    if not self.open and home then
        local ok_l, launch = pcall(p.app_poll, self.tile)
        -- Hotkey: the home grid has room for only two mod tiles, so ours may not be on it.
        local i = vise.input
        local hot = type(i) == "table" and (
            (C.phone_hotkey and type(i.just_pressed) == "function" and i.just_pressed(C.phone_hotkey) == true)
            or (C.phone_hotkey_pad and type(i.pad_just_pressed) == "function" and i.pad_just_pressed(C.phone_hotkey_pad) == true))
        if hot then
            vise.log("[SpeedTrap] phone app hotkey")
            self.pending = self.time + 0.6
        end
        if (ok_l and type(launch) == "number" and launch > 0) or (self.pending and self.time < self.pending) then
            local s = state()
            if s and s.home_active and not s.native_overlay_busy then
                if s.home_fill_active then
                    self.pending = self.pending or (self.time + 0.4)
                elseif self:claim() then
                    self.pending = nil
                    self:begin()
                end
            end
        elseif self.pending and self.time >= self.pending then
            self.pending = nil
        end
    end

    if self.open then
        if not home then
            self:finish("phone closed")
        elseif self.time >= self.check_at then
            self.check_at = self.time + 0.2
            if not self:claim() then
                self:finish("another app took the phone")
            end
        end
    end
    if self.open then
        local held = Screen.phone_in_hand() ~= nil
        if held then
            self.held_at = self.time
        elseif (self.held_at and self.time - self.held_at > 0.5) or (not self.held_at and self.time - self.opened_at > 1.0) then
            self:finish("phone put away")
        end
    end
    if self.open then
        disable(PHONE_CONTROLS, false)
        disable(CAMERA_LOOK, true)
        disable(VEHICLE, true)
        if self.time >= self.input_at and not self:input() then
            self:finish("back")
            self.back_until, self.back_deadline = self.time + 0.18, self.time + 0.65
        elseif not self.screen.shown and self.time - self.opened_at > 2.5 then
            -- The picture never reached the phone: give the phone back rather than leave it stuck.
            self:finish("screen did not show")
        end
    end
    if self.back_until then
        if not home or self.time >= self.back_deadline then
            self.back_until = nil
        else
            if down("BACKSPACE", "B") then
                self.back_until = self.time + 0.1
            end
            if self.time < self.back_until then
                disable(HOME_BACK, false)
            else
                self.back_until = nil
            end
        end
    end

    if self.open then
        local t = TABS[self.tab]
        local every = if t == "ROAD" then 0.3 else 2.0
        if self.msg and self.time >= self.msg_until then
            self.msg, self.dirty = nil, true
        end
        if (self.dirty or self.time >= self.paint_at) and self.screen:can_upload(self.time) then
            self:paint()
            if self.screen:upload(self.time, self.canvas) then
                self.dirty, self.paint_at = false, self.time + every
            end
        end
        if self.time >= self.hud_at then
            self.hud_at = self.time + 1
            self:hud(true)
        end
    end
    self.screen:tick(self.time, self.open)
end

function M:unload()
    self:finish("unload")
    self.screen:unload()
    local p = phone_api()
    if self.tile and p and type(p.app_remove) == "function" then
        pcall(p.app_remove, self.tile)
    end
    if self.icon and type(vise.gameui.picture_release) == "function" then
        pcall(vise.gameui.picture_release, self.icon)
    end
end

return M
