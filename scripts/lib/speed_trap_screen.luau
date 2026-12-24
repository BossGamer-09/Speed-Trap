--!nonstrict
-- Speed Trap phone screen: shows a canvas picture on the phone in the player's hand.
-- Method (VISE 0.9.7, build 1.0.2.1): upload the canvas with vise.gameui.picture_rgba, give the phone
-- entity a render target of our own, and each tick draw the picture into it with the VISE sprite native.
-- On close the phone gets its own render target back.
local M = {}
M.__index = M

local function call(name, sig, ...)
    local ok, a = pcall(vise.native.call, name, sig, ...)
    if ok then
        return a
    end
    return nil
end
local function valid(h)
    local ok, yes = pcall(vise.native.handle_valid, h)
    return ok and yes == true
end

-- VISE's full-target sprite draw.
local SPRITE = "0x9F47B86CD5A28148"
local SPRITE_SIG = "u64,u32,f32,f32,f32,f32,f32,i32,i32,i32,i32,f32,f32,f32,f32->"
local RGBA8 = 28
local KEEP_FRAMES = 3

local function phone_in_hand()
    local ped = call("PLAYER::PLAYER_PED_ID", "->h")
    if not valid(ped) then
        return nil
    end
    local model = call("MOBILE::_GET_MOBILE_PHONE_MODEL_FOR_PED", "h->u32", ped)
    if type(model) ~= "number" or model == 0 then
        return nil
    end
    for _, hand in ipairs({ "ENTITY::_GET_ENTITY_ATTACHED_TO_PED_RIGHT_HAND", "ENTITY::_GET_ENTITY_ATTACHED_TO_PED_LEFT_HAND" }) do
        local e = call(hand, "h->h", ped)
        if valid(e) and call("ENTITY::GET_ENTITY_MODEL", "h->u32", e) == model then
            return e
        end
    end
    return nil
end
M.phone_in_hand = phone_in_hand

local function target_of(e)
    return call("HUD::_GET_ENTITY_RENDER_TARGET_ID", "h,i32->i32", e, 0)
end

local function set_target(e, id)
    return call("GRAPHICS::_UPDATE_RENDER_TARGET_ON_ENTITY", "h,i32,i32->i32", e, 0, id)
end

function M.new(prefix)
    return setmetatable({
        prefix = prefix .. string.format("_%x", math.random(1, 0x7FFFFFFF)),
        seq = 0, frames = {}, last_upload = -99,
        rt = nil, entity = nil, original = nil, draws = 0, shown = false, released_at = nil,
        confirmed = false, session = 0,
        supported = type(vise.gameui) == "table" and type(vise.gameui.picture_rgba) == "function",
    }, M)
end

local function release(frame)
    local ok, done = pcall(vise.gameui.picture_release, frame.key)
    return ok and done == true
end

function M:drop_old(now, all, keep_session)
    for i = #self.frames, 1, -1 do
        local f = self.frames[i]
        if (all and (not keep_session or f.session ~= self.session)) or (f.expire and now >= f.expire) then
            if release(f) then
                table.remove(self.frames, i)
            end
        end
    end
end

-- Whether upload would take a picture now (so the caller paints only when it will be used).
function M:can_upload(now)
    if not self.supported or now - self.last_upload < 0.12 then
        return false
    end
    self:drop_old(now, false)
    return #self.frames < KEEP_FRAMES
end

-- Uploads a new picture (at most about 8 a second). Returns true when it was taken.
function M:upload(now, canvas)
    if not self.supported or now - self.last_upload < 0.12 then
        return false
    end
    self:drop_old(now, false)
    if #self.frames >= KEEP_FRAMES then
        return false
    end
    self.last_upload = now
    self.seq += 1
    local name = self.prefix .. "_" .. self.seq
    local key, why = vise.gameui.picture_rgba(name, canvas.W or 512, canvas.H or 1024, canvas.pixels)
    if type(key) ~= "string" then
        if why == "not_supported" then
            self.supported = false
            vise.log("[SpeedTrap] phone pictures are not supported by this VISE")
        end
        return false
    end
    local prev = self.frames[#self.frames]
    if prev then
        prev.expire = now + 0.5   -- the engine may still be drawing it
    end
    table.insert(self.frames, { key = key, sprite = vise.joaat(name), session = self.session })
    return true
end

-- A new opening of the app: pictures from the last one are never shown again.
function M:new_session()
    self.session += 1
    self.shown = false
    self.last_upload = -99
    self.draws = 0
end

-- Gives the phone its own screen back, then frees our render target.
function M:restore(now, keep_session)
    self.shown = false
    if not self.rt then
        self:drop_old(now, true, keep_session)
        return
    end
    local alive = self.entity ~= nil and valid(self.entity)
    local cur = if alive then target_of(self.entity) else nil
    if self.original and alive and not self.released_at
        and (cur == self.rt or cur == self.original or not cur or cur <= 0) then
        set_target(self.entity, self.original)
        self.released_at = now
        return
    end
    self.released_at = self.released_at or now
    -- Keep handing it back until the phone really shows its own target again: freeing ours while the
    -- phone still uses it leaves a black or garbled screen.
    if cur == self.rt and self.original and alive then
        set_target(self.entity, self.original)
        return
    end
    if now - self.released_at < 0.5 then
        return
    end
    call("GRAPHICS::_DEALLOCATE_RENDER_TARGET", "i32->", self.rt)
    self.rt, self.entity, self.original, self.released_at = nil, nil, nil, nil
    self.draws, self.confirmed = 0, false
    self:drop_old(now, true, keep_session)
end

-- Call every tick. `open` says whether our app owns the phone right now.
function M:tick(now, open)
    if not open or not self.supported then
        if self.rt or #self.frames > 0 then
            self:restore(now)
        end
        return
    end
    self:drop_old(now, false)
    local pic = self.frames[#self.frames]
    if not pic or pic.session ~= self.session then
        return
    end
    local e = phone_in_hand()
    if not e or (self.entity and e ~= self.entity) then
        if self.rt then
            self:restore(now, true)
        end
        return
    end
    if self.released_at then
        -- Re-opened while handing back: start over once the phone has its own target again.
        if target_of(e) ~= self.original then
            self:restore(now, true)
            return
        end
        self.released_at, self.draws, self.confirmed = nil, 0, false
    end
    if not self.rt then
        local id = call("GRAPHICS::_ALLOCATE_RENDER_TARGET", "i32,i32,i32,b->i32", 512, 1024, RGBA8, false)
        if type(id) ~= "number" or id <= 0 then
            return
        end
        self.rt, self.entity = id, e
    end
    -- Draw a few frames before swapping so the phone never shows an empty target.
    if self.draws >= 3 then
        local cur = target_of(e)
        if cur == self.rt then
            self.shown = true
        elseif type(cur) == "number" and cur > 0 and (not self.original or cur == self.original) then
            -- Only take over the phone's own screen, never another app's target.
            self.original = cur
            self.shown = set_target(e, self.rt) == 1
        else
            self.shown = false
            if self.confirmed then
                -- Something else took the phone's screen after we had it: give it up cleanly.
                self:restore(now, true)
                return
            end
        end
        self.confirmed = self.confirmed or self.shown
    end
    local default = call("HUD::GET_DEFAULT_SCRIPT_RENDERTARGET_RENDER_ID", "->i32")
    if type(default) ~= "number" then
        return
    end
    call("HUD::SET_TEXT_RENDER_ID", "i32->", self.rt)
    local drawn = pcall(vise.native.call, SPRITE, SPRITE_SIG, pic.key, pic.sprite, 0.5, 0.5, 1, 1, 0, 255, 255, 255, 255, 0, 0, 1, 1)
    call("HUD::SET_TEXT_RENDER_ID", "i32->", default)
    if not drawn then
        return
    end
    self.draws += 1
end

function M:unload()
    if self.rt and self.entity and self.original and valid(self.entity) then
        local cur = target_of(self.entity)
        if cur == self.rt or cur == self.original then
            set_target(self.entity, self.original)
        end
    end
    if not self.rt then
        self:drop_old(0, true)
    end
end

return M
