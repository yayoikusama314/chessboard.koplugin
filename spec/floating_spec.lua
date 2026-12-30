-- The geometry of the floating window (model/floating.lua), in whole pixels. layout_spec.lua
-- checks the same through the layout, on screens of every size.
local Floating = require("model/floating")
local Helper = require("helper")
local eq, test = Helper.eq, Helper.test

-- Pixels of a small screen, 300 by 400, round numbers to follow the sums.
local PX = { row = 40, button = 40, border = 2, side = 0, margin = 10, min_square = 20, gutter = 10,
    notation = 20, spacing = 5, minimized = 44, grid_button = 48, tools = 24 }
local W, H = 300, 400

test("the biggest square leaves room for the margins, the border, the strips and the rows",
    function()
        -- 300 - 2 * (10 + 2 + 10) = 256 wide; 400 - 44 - 20 - 40 = 296 high.
        eq(Floating.maxSquare(W, H, PX), 32)
        eq(Floating.maxSquare(100, 100, PX), PX.min_square)
        -- 1000 - 44 - max(20 + 40, 5 + 2 * 40) = 871 high: room for two rows of buttons.
        eq(Floating.maxSquare(2000, 1000, PX), 108)
    end)

test("a square is kept between the minimum and the biggest, and opens near 60 % of the short side",
    function()
        eq(Floating.fittedSquare(25, W, H, PX), 25)
        eq(Floating.fittedSquare(5, W, H, PX), 20)
        eq(Floating.fittedSquare(90, W, H, PX), 32)
        eq(Floating.defaultSquare(W, H, PX), 22) -- 0.6 * 300 / 8 = 22.5
    end)

test("the window is the framed board, its strip and its row, inside the border", function()
    eq(Floating.framedSide(25, PX), 220)
    eq({ Floating.size(25, PX, 20) }, { 224, 284 })
    eq({ Floating.size(25, PX, 5, 2) }, { 224, 309 })
    eq(Floating.stripHeight(false, PX), 20)
    eq(Floating.stripHeight(true, PX), 5)
end)

test("buttons fit in one row while they are no wider than the framed board", function()
    eq(Floating.fitsOneRow(5, 25, PX), true) -- 200 of 220
    eq(Floating.fitsOneRow(6, 25, PX), false) -- 240 of 220
end)

-- Two rows of buttons, the longest of five.
local GRID = { { "a", "b", "c", "d", "e" }, { "f", "g" } }

test("the room at both ends of a row is not for its buttons", function()
    local px = setmetatable({ side = 12 }, { __index = PX }) -- 220 - 24 = 196 for the buttons
    eq(Floating.fitsOneRow(4, 25, px), true)
    eq(Floating.fitsOneRow(5, 25, px), false) -- 200
    eq(Floating.gridRow(25, px, { { "a", "b", "c", "d" }, { "e" } }, H), 48)
    eq(Floating.gridRow(24, px, { { "a", "b", "c", "d" }, { "e" } }, H), 47) -- 188 / 4
    eq(Floating.toolsHeight(7, 25, px), 28) -- 196 / 7
end)

test("the same room is left under the last row of buttons", function()
    local px = setmetatable({ side = 12 }, { __index = PX })
    eq({ Floating.size(25, px, 20) }, { 224, 296 }) -- 284 without it
    eq({ Floating.size(25, px, 5, 2) }, { 224, 321 })
    eq(Floating.maxSquare(2000, 1000, px), 107) -- 871 - 12 = 859 high
    eq(Floating.gridRow(25, px, { { "a" }, { "b" } }, 351), 45) -- (351 - 24 - 220 - 5 - 12) / 2
end)

test("the rows of a grid are as high as its buttons, or as its columns are wide when they are"
    .. " narrower, while the window fits the screen", function()
        eq(Floating.gridRow(30, PX, GRID, 500), 48) -- its columns are 260 / 5 = 52 wide
        eq(Floating.gridRow(25, PX, GRID, H), 44) -- 220 / 5
        eq(Floating.gridRow(25, PX, GRID, 335), 43) -- (335 - 24 - 220 - 5) / 2
        eq(Floating.gridRow(25, PX, GRID, 300), PX.row) -- never lower than a row
        eq(Floating.gridRow(25, PX, GRID, 335, 9), 41) -- (335 - 24 - 220 - 9) / 2, under a strip
        eq(Floating.gridRow(25, PX, { { "a", "b", "c" } }, H), 48)
    end)

test("the strip of the editor's pieces is as high as they would be wide with every button in one"
    .. " row, from its size up to a row", function()
        eq(Floating.toolsHeight(10, 25, PX), 24) -- 220 / 10 = 22
        eq(Floating.toolsHeight(8, 32, PX), 34) -- 276 / 8
        eq(Floating.toolsHeight(5, 32, PX), 40)
    end)

test("the window grows with the height of its rows of buttons", function()
    eq({ Floating.size(25, PX, 5, 2, 44) }, { 224, 317 })
    local window = { x = 38, y = 73, w = 224, h = 317 }
    eq(Floating.rects(window, 25, PX, 5, nil, 2, 44).buttons, { x = 40, y = 300, w = 220, h = 88 })
end)

test("the buttons of a grid go together from the left, square, on the same columns in every row",
    function()
        local list = Floating.placeGrid({ x = 40, y = 300, w = 260, h = 88 }, GRID)
        local ids, rects = {}, {}
        for i, placed in ipairs(list) do
            ids[i], rects[placed.id] = placed.id, placed.rect
        end
        eq(ids, { "a", "b", "c", "d", "e", "f", "g" })
        eq(rects.a, { x = 40, y = 300, w = 44, h = 44 })
        eq(rects.b, { x = 84, y = 300, w = 44, h = 44 })
        eq(rects.e, { x = 216, y = 300, w = 44, h = 44 })
        eq(rects.f, { x = 40, y = 344, w = 44, h = 44 })
        eq(rects.g, { x = 84, y = 344, w = 44, h = 44 })
        -- Narrower, all of them, when the longest row does not fit.
        list = Floating.placeGrid({ x = 40, y = 300, w = 202, h = 88 }, GRID)
        eq(list[5].rect, { x = 200, y = 300, w = 40, h = 44 })
        eq(list[7].rect, { x = 80, y = 344, w = 40, h = 44 })
    end)

test("the window starts centred at the bottom, and stays on the screen off its edges", function()
    eq({ Floating.defaultPlace(224, 284, W, H, PX) }, { 38, 106 })
    eq(Floating.fitted(-50, 500, 224, 284, W, H, 10), { x = 10, y = 106, w = 224, h = 284 })
    eq(Floating.fitted(30.4, 40.6, 224, 284, W, H, 10), { x = 30, y = 41, w = 224, h = 284 })
    -- No room for the margins across: as far as the edges allow.
    eq(Floating.fitted(50, 50, 290, 284, W, H, 10), { x = 10, y = 50, w = 290, h = 284 })
    eq(Floating.fitted(-5, 50, 290, 284, W, H, 10).x, 0)
end)

test("the board, the strip and the row go one under the other inside the border", function()
    local window = { x = 38, y = 106, w = 224, h = 284 }
    local rects, frame = Floating.rects(window, 25, PX, 20, "notation")
    eq(rects.window, window)
    eq(rects.inner, { x = 40, y = 108, w = 220, h = 280 })
    eq(frame, { x = 40, y = 108, w = 220, h = 220 })
    eq(rects.board, { x = 50, y = 118, w = 200, h = 200 })
    eq(rects.notation, { x = 40, y = 328, w = 220, h = 20 })
    eq(rects.buttons, { x = 40, y = 348, w = 220, h = 40 })
    eq(rects.chips, nil)
    eq(Floating.rects(window, 25, PX, 5, nil, 2).buttons, { x = 40, y = 333, w = 220, h = 80 })
    local chips = Floating.rects(window, 25, PX, 20, "chips")
    eq({ chips.chips, chips.notation }, { rects.notation, nil })
    eq(Floating.rects(window, 25, PX, 5).notation, nil)
end)

test("buttons go from the left in order and from the right, narrower when they do not fit",
    function()
        local rect = { x = 0, y = 10, w = 200, h = 30 }
        local function places(left, right)
            local list = {}
            for i, button in ipairs(Floating.placeButtons(rect, left, right, 40)) do
                list[i] = button.id .. "@" .. button.rect.x .. "+" .. button.rect.w
            end
            return list
        end
        eq(places({ "a", "b" }, { "y", "z" }), { "a@0+40", "b@40+40", "z@120+40", "y@160+40" })
        eq(places({ "a", "b", "c" }, { "y", "z" }),
            { "a@0+40", "b@40+40", "c@80+40", "z@120+40", "y@160+40" })
        eq(places({ "a", "b", "c", "d" }, { "y", "z" }),
            { "a@0+33", "b@33+33", "c@66+33", "d@99+33", "z@134+33", "y@167+33" })
        eq(Floating.placeButtons(rect, { "a" }, {}, 40)[1].rect, { x = 0, y = 10, w = 40, h = 30 })
    end)

test("minimized, the window is a tile in the bottom right corner, off the edges by the margin,"
    .. " and over a bar at the bottom (issue #2)", function()
        -- 300 - 10 - 44 = 246, 400 - 10 - 44 = 346.
        eq(Floating.minimized(W, H, PX), { x = 246, y = 346, w = 44, h = 44 })
        eq(Floating.minimized(W, H, PX, 20), { x = 246, y = 326, w = 44, h = 44 })
        eq(Floating.minimized(30, 30, PX), { x = 0, y = 0, w = 44, h = 44 })
    end)
