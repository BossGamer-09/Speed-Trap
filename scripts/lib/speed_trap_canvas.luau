--!nonstrict
-- Speed Trap canvas: an RGBA picture of any size (512 x 1024 for the phone app, 128 x 160 for the
-- speed-limit sign) with rectangles, discs and a 5x7 pixel font.
-- Pixels are little-endian u32 0xAABBGGRR (R in the lowest byte).
local M = {}
M.W, M.H = 512, 1024
local floor, min, max = math.floor, math.min, math.max

function M.rgb(r, g, b)
    return 0xFF000000 + b * 65536 + g * 256 + r
end

-- ------------------------------------------------------------------ font (5 x 7, original)

local GLYPHS = {
    A = ".###. #...# #...# ##### #...# #...# #...#",
    B = "####. #...# #...# ####. #...# #...# ####.",
    C = ".###. #...# #.... #.... #.... #...# .###.",
    D = "####. #...# #...# #...# #...# #...# ####.",
    E = "##### #.... #.... ####. #.... #.... #####",
    F = "##### #.... #.... ####. #.... #.... #....",
    G = ".###. #...# #.... #.### #...# #...# .####",
    H = "#...# #...# #...# ##### #...# #...# #...#",
    I = ".###. ..#.. ..#.. ..#.. ..#.. ..#.. .###.",
    J = "..### ...#. ...#. ...#. ...#. #..#. .##..",
    K = "#...# #..#. #.#.. ##... #.#.. #..#. #...#",
    L = "#.... #.... #.... #.... #.... #.... #####",
    M = "#...# ##.## #.#.# #.#.# #...# #...# #...#",
    N = "#...# #...# ##..# #.#.# #..## #...# #...#",
    O = ".###. #...# #...# #...# #...# #...# .###.",
    P = "####. #...# #...# ####. #.... #.... #....",
    Q = ".###. #...# #...# #...# #.#.# #..#. .##.#",
    R = "####. #...# #...# ####. #.#.. #..#. #...#",
    S = ".#### #.... #.... .###. ....# ....# ####.",
    T = "##### ..#.. ..#.. ..#.. ..#.. ..#.. ..#..",
    U = "#...# #...# #...# #...# #...# #...# .###.",
    V = "#...# #...# #...# #...# #...# .#.#. ..#..",
    W = "#...# #...# #...# #.#.# #.#.# #.#.# .#.#.",
    X = "#...# #...# .#.#. ..#.. .#.#. #...# #...#",
    Y = "#...# #...# .#.#. ..#.. ..#.. ..#.. ..#..",
    Z = "##### ....# ...#. ..#.. .#... #.... #####",
    ["0"] = ".###. #...# #..## #.#.# ##..# #...# .###.",
    ["1"] = "..#.. .##.. ..#.. ..#.. ..#.. ..#.. .###.",
    ["2"] = ".###. #...# ....# ...#. ..#.. .#... #####",
    ["3"] = "####. ....# ....# .###. ....# ....# ####.",
    ["4"] = "...#. ..##. .#.#. #..#. ##### ...#. ...#.",
    ["5"] = "##### #.... ####. ....# ....# #...# .###.",
    ["6"] = "..##. .#... #.... ####. #...# #...# .###.",
    ["7"] = "##### ....# ...#. ..#.. .#... .#... .#...",
    ["8"] = ".###. #...# #...# .###. #...# #...# .###.",
    ["9"] = ".###. #...# #...# .#### ....# ...#. .##..",
    [" "] = "..... ..... ..... ..... ..... ..... .....",
    ["."] = "..... ..... ..... ..... ..... .##.. .##..",
    [","] = "..... ..... ..... ..... .##.. ..#.. .#...",
    [":"] = "..... .##.. .##.. ..... .##.. .##.. .....",
    ["!"] = "..#.. ..#.. ..#.. ..#.. ..#.. ..... ..#..",
    ["?"] = ".###. #...# ....# ...#. ..#.. ..... ..#..",
    ["-"] = "..... ..... ..... .###. ..... ..... .....",
    ["+"] = "..... ..#.. ..#.. ##### ..#.. ..#.. .....",
    ["/"] = "....# ....# ...#. ..#.. .#... #.... #....",
    ["$"] = "..#.. .#### #.#.. .###. ..#.# ####. ..#..",
    ["%"] = "##..# ##..# ...#. ..#.. .#... #..## #..##",
    ["("] = "...#. ..#.. .#... .#... .#... ..#.. ...#.",
    [")"] = ".#... ..#.. ...#. ...#. ...#. ..#.. .#...",
    ["'"] = "..#.. ..#.. ..... ..... ..... ..... .....",
    ['"'] = ".#.#. .#.#. ..... ..... ..... ..... .....",
    ["#"] = ".#.#. .#.#. ##### .#.#. ##### .#.#. .#.#.",
    ["*"] = "..... ..#.. #.#.# .###. #.#.# ..#.. .....",
    ["^"] = "..#.. .#.#. #...# ..... ..... ..... .....",
    ["<"] = "...#. ..#.. .#... #.... .#... ..#.. ...#.",
    [">"] = ".#... ..#.. ...#. ....# ...#. ..#.. .#...",
    ["="] = "..... ..... ##### ..... ##### ..... .....",
    ["_"] = "..... ..... ..... ..... ..... ..... #####",
    ["&"] = ".##.. #..#. #.#.. .#... #.#.# #..#. .##.#",
    ["@"] = ".###. #...# #.### #.#.# #.### #.... .###.",
    ["["] = ".###. .#... .#... .#... .#... .#... .###.",
    ["]"] = ".###. ...#. ...#. ...#. ...#. ...#. .###.",
    ["|"] = "..#.. ..#.. ..#.. ..#.. ..#.. ..#.. ..#..",
    ["~"] = "..... ..... .#... #.#.# ...#. ..... .....",
}

-- Each glyph becomes a list of {x, y} for its lit pixels.
local font = {}
for ch, rows in pairs(GLYPHS) do
    local lit, y = {}, 0
    for row in string.gmatch(rows, "%S+") do
        for x = 1, 5 do
            if string.sub(row, x, x) == "#" then
                table.insert(lit, { x - 1, y })
            end
        end
        y += 1
    end
    font[ch] = lit
end

-- ------------------------------------------------------------------ canvas

local Canvas = {}
Canvas.__index = Canvas

function M.new(w, h)
    w, h = w or M.W, h or M.H
    return setmetatable({ W = w, H = h, pixels = buffer.create(w * h * 4), rows = {} }, Canvas)
end

-- A full-width row of one colour, copied into the picture by buffer.copy.
function Canvas:brush(color)
    local row = self.rows[color]
    if row then
        return row
    end
    local W = self.W
    row = buffer.create(W * 4)
    buffer.writeu32(row, 0, color)
    local filled = 4
    while filled < W * 4 do
        local n = min(filled, W * 4 - filled)
        buffer.copy(row, filled, row, 0, n)
        filled += n
    end
    self.rows[color] = row
    return row
end

function Canvas:rect(x, y, w, h, color)
    local W, H = self.W, self.H
    x, y = floor(x), floor(y)
    local right, bottom = min(W, x + floor(w)), min(H, y + floor(h))
    x, y = max(0, x), max(0, y)
    if right <= x or bottom <= y then
        return
    end
    local row = self:brush(color)
    local bytes = (right - x) * 4
    local p = self.pixels
    for yy = y, bottom - 1 do
        buffer.copy(p, (yy * W + x) * 4, row, 0, bytes)
    end
end

function Canvas:clear(color)
    self:rect(0, 0, self.W, self.H, color)
end

-- Outline box.
function Canvas:frame(x, y, w, h, t, color)
    self:rect(x, y, w, t, color)
    self:rect(x, y + h - t, w, t, color)
    self:rect(x, y, t, h, color)
    self:rect(x + w - t, y, t, h, color)
end

function M.text_width(s, scale)
    return #s * 6 * scale - scale
end

-- Draws text (upper case) and returns its width. Characters the font lacks show as "?".
function Canvas:text(x, y, s, scale, color)
    s = string.upper(tostring(s))
    local cx = floor(x)
    for i = 1, #s do
        local lit = font[string.sub(s, i, i)] or font["?"]
        for _, px in ipairs(lit) do
            self:rect(cx + px[1] * scale, y + px[2] * scale, scale, scale, color)
        end
        cx += 6 * scale
    end
    return cx - floor(x) - scale
end

function Canvas:center(y, s, scale, color)
    local w = M.text_width(tostring(s), scale)
    self:text((self.W - w) / 2, y, s, scale, color)
end

function Canvas:right(xr, y, s, scale, color)
    local w = M.text_width(tostring(s), scale)
    self:text(xr - w, y, s, scale, color)
end

-- Splits text into lines of at most `chars` characters, breaking at spaces.
function M.wrap(s, chars)
    local lines, line = {}, ""
    for word in string.gmatch(tostring(s), "%S+") do
        if #line == 0 then
            line = word
        elseif #line + 1 + #word <= chars then
            line ..= " " .. word
        else
            table.insert(lines, line)
            line = word
        end
        while #line > chars do
            table.insert(lines, string.sub(line, 1, chars))
            line = string.sub(line, chars + 1)
        end
    end
    if #line > 0 then
        table.insert(lines, line)
    end
    return lines
end

-- A filled circle (for the speed-limit sign).
function Canvas:disc(cx, cy, r, color)
    for dy = -r, r do
        local half = floor(math.sqrt(r * r - dy * dy))
        self:rect(cx - half, cy + dy, half * 2 + 1, 1, color)
    end
end

return M
