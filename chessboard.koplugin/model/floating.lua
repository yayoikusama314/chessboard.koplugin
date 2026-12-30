-- The geometry of the window floating over the page: how big it is for a side of a square, where
-- it can go on the screen, and where its board, its strip and its buttons are in it. Sizes are in
-- whole pixels (px as model/layout.lua scales them); model/layout.lua keeps the place and the
-- square and asks this module.
local Rect = require("model/rect")

local Floating = {}

local BOARD_SHARE = 0.6 -- of the short side of the screen, on first open
local FILES = 8

-- The biggest square size that fits the screen with the controls, and never under the minimum.
function Floating.maxSquare(screen_w, screen_h, px)
    local room_w = screen_w - 2 * (px.margin + px.border + px.gutter)
    local controls = math.max(px.notation + px.row, px.spacing + 2 * px.row) + px.side
    local room_h = screen_h - 2 * (px.margin + px.border + px.gutter) - controls
    return math.max(px.min_square, math.floor(math.min(room_w, room_h) / FILES))
end

-- A square size within the limits: the minimum and the biggest that fits.
function Floating.fittedSquare(size, screen_w, screen_h, px)
    return Rect.clamp(size, px.min_square, Floating.maxSquare(screen_w, screen_h, px))
end

-- The square size the window opens with: near the share of the short side asked for.
function Floating.defaultSquare(screen_w, screen_h, px)
    local size = math.floor(BOARD_SHARE * math.min(screen_w, screen_h) / FILES)
    return Floating.fittedSquare(size, screen_w, screen_h, px)
end

-- The side of the board with the strips of coordinates around it, as wide as the rows below it.
function Floating.framedSide(square, px)
    return FILES * square + 2 * px.gutter
end

-- The width the buttons of a row have under the board: px.side less at both ends.
local function buttons_width(square, px)
    return Floating.framedSide(square, px) - 2 * px.side
end

-- Whether count buttons fit side by side under the board at their usual width.
function Floating.fitsOneRow(count, square, px)
    return count * px.button <= buttons_width(square, px)
end

-- The height of the strip of moves, or, with none (the row shown leaves it out), of the gap that
-- sets the buttons apart from the board in its place.
function Floating.stripHeight(none, px)
    return none and px.spacing or px.notation
end

-- The height of the strip with the editor's color and pieces, for a row of count buttons in all:
-- px.tools, or more on a big board, as wide as each would be with all of them side by side, up to
-- a row.
function Floating.toolsHeight(count, square, px)
    return Rect.clamp(math.floor(buttons_width(square, px) / count), px.tools, px.row)
end

-- How many columns a grid of buttons has: rows, a list of lists of ids, on as many as the longest.
local function columns_of(rows)
    local columns = 1
    for _, ids in ipairs(rows) do
        columns = math.max(columns, #ids)
    end
    return columns
end

-- How high each row of a grid of buttons (see columns_of) is under the board and a strip strip
-- high (px.spacing when nil): px.grid_button, or less when its columns are narrower or the window
-- would not fit the screen, off its edges. Never lower than a row.
function Floating.gridRow(square, px, rows, screen_h, strip)
    local framed = Floating.framedSide(square, px)
    local room = screen_h - 2 * (px.margin + px.border) - framed - (strip or px.spacing)
        - px.side
    return math.max(px.row,
        math.floor(math.min(px.grid_button, buttons_width(square, px) / columns_of(rows),
            room / #rows)))
end

-- The height of lines rows of buttons (one when nil), each row_h high (px.row when nil).
local function buttons_height(px, lines, row_h)
    return (lines or 1) * (row_h or px.row)
end

-- The width and the height of the window for a side of a square, a strip that high and lines rows
-- of buttons row_h high (see buttons_height), px.side over the frame.
function Floating.size(square, px, strip, lines, row_h)
    local framed = Floating.framedSide(square, px)
    return framed + 2 * px.border,
        framed + strip + buttons_height(px, lines, row_h) + px.side + 2 * px.border
end

-- The top left corner of a window w by h in its default place: centred, at the bottom.
function Floating.defaultPlace(w, h, screen_w, screen_h, px)
    return math.floor((screen_w - w) / 2), math.max(0, screen_h - px.margin - h)
end

-- The window minimized: a square tile px.minimized a side in the bottom right corner of the
-- screen, off its right edge by the margin, and off its bottom edge by the margin over bottom, the
-- pixels taken there by a status bar.
function Floating.minimized(screen_w, screen_h, px, bottom)
    local side = px.minimized
    return { x = math.max(0, screen_w - px.margin - side),
        y = math.max(0, screen_h - (bottom or 0) - px.margin - side), w = side, h = side }
end

-- One coordinate of the window, kept on the screen and off its edge by the margin when there is
-- room for it.
local function fit(pos, size, screen, margin)
    if size + 2 * margin > screen then
        margin = 0
    end
    return Rect.clamp(math.floor(pos + 0.5), margin, math.max(margin, screen - margin - size))
end

-- The rect of a window w by h with its top left corner at x, y, or at the nearest place that
-- keeps it on the screen.
function Floating.fitted(x, y, w, h, screen_w, screen_h, margin)
    return { x = fit(x, w, screen_w, margin), y = fit(y, h, screen_h, margin), w = w, h = h }
end

-- The parts of the window in rect window, for a side of a square and a strip strip high: window,
-- inner (inside the border), board, buttons and, when strip_kind names it ("notation" or "chips"),
-- the strip between the board and the buttons. Also frame, the board with the strips of
-- coordinates around it, for those to be added. The buttons take lines rows row_h high (see
-- buttons_height).
function Floating.rects(window, square, px, strip, strip_kind, lines, row_h)
    local side = FILES * square
    local left, top = window.x + px.border, window.y + px.border
    local g = px.gutter
    local framed = Floating.framedSide(square, px)
    local rects = {
        window = window,
        inner = Rect.inset(window, px.border),
        board = { x = left + g, y = top + g, w = side, h = side },
        buttons = { x = left, y = top + framed + strip, w = framed,
            h = buttons_height(px, lines, row_h) },
    }
    if strip_kind then
        rects[strip_kind] = { x = left, y = top + framed, w = framed, h = strip }
    end
    return rects, { x = left, y = top, w = framed, h = framed }
end

-- Buttons side by side in rect, each { id, rect }: left ones from its left edge, in order, then
-- right ones from its right edge, the first one at it. When they do not all fit at width, they
-- are narrowed until they do.
function Floating.placeButtons(rect, left, right, width)
    local bw = math.min(width, math.floor(rect.w / (#left + #right)))
    local list = {}
    local function add(id, x)
        list[#list + 1] = { id = id, rect = { x = x, y = rect.y, w = bw, h = rect.h } }
    end
    for i, id in ipairs(left) do
        add(id, rect.x + (i - 1) * bw)
    end
    for i = #right, 1, -1 do
        add(right[i], rect.x + rect.w - i * bw)
    end
    return list
end

-- The buttons of a grid (see columns_of) in rect, each { id, rect }: its rows one under another,
-- each side by side from the left edge, square, or narrower, all of them, when the longest row
-- does not fit.
function Floating.placeGrid(rect, rows)
    local h = math.floor(rect.h / #rows)
    local width = math.min(h, math.floor(rect.w / columns_of(rows)))
    local list = {}
    for row, ids in ipairs(rows) do
        local top = rect.y + (row - 1) * h
        for _, placed in ipairs(Floating.placeButtons(Rect.band(rect, top, top + h), ids, {},
                width)) do
            list[#list + 1] = placed
        end
    end
    return list
end

return Floating
