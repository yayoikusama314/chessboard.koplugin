-- The pixels kept free at the top and the bottom edges of the screen while split, for what another
-- plugin paints there (Split.edges, Layout:setEdges and the split placed with them).
local Helper = require("helper")
local Rects = require("rects")
local Split = require("model/split")
local Splits = require("splits")
local eq, test = Helper.eq, Helper.test
local contains, overlap = Rects.contains, Rects.overlap

local PORTRAIT, LANDSCAPE = Splits.PORTRAIT, Splits.LANDSCAPE
local TOP, BOTTOM = 30, 45

-- A layout split on a screen with the edges kept, the book first unless second.
local function split(size, second)
    local layout = Splits.new(size)
    layout:setEdges(TOP, BOTTOM)
    if second then
        layout:swapSplit()
    end
    return layout
end

-- The band of the screen from top down to bottom, as wide as it.
local function band(size, top, bottom)
    return { x = 0, y = top, w = size[1], h = bottom - top }
end

-- The bands kept free at the top and the bottom of a screen.
local function kept_bands(size)
    return band(size, 0, TOP), band(size, size[2] - BOTTOM, size[2])
end

test("the board touches the bottom edge in portrait with the book first, the top one with the"
    .. " book second, and both in landscape", function()
        local function edges(before, after, above, below)
            return { before = before, after = after, above = above, below = below }
        end
        eq(Split.edges("y", TOP, BOTTOM, true), edges(0, BOTTOM, 0, 0))
        eq(Split.edges("y", TOP, BOTTOM, false), edges(TOP, 0, 0, 0))
        eq(Split.edges("x", TOP, BOTTOM, true), edges(0, 0, TOP, BOTTOM))
        eq(Split.edges("x", TOP, BOTTOM, false), edges(0, 0, TOP, BOTTOM))
        eq(Split.edges("y"), edges(0, 0, 0, 0))
    end)

test("portrait, book first: the board's part ends the bottom edge above the foot, and the book"
    .. " keeps the top", function()
        local rects = split(PORTRAIT):rects()
        eq(rects.window.y + rects.window.h, PORTRAIT[2] - BOTTOM)
        eq(rects.reader.y, 0)
        eq(rects.reader.y + rects.reader.h, rects.window.y)
    end)

test("portrait, book second: the board's part starts the top edge below the top, and the book"
    .. " keeps the foot", function()
        local rects = split(PORTRAIT, true):rects()
        eq(rects.window.y, TOP)
        eq(rects.reader.y, rects.window.y + rects.window.h)
        eq(rects.reader.y + rects.reader.h, PORTRAIT[2])
    end)

test("landscape: the board's part keeps both edges, and the book has the whole height", function()
    for _, second in ipairs({ false, true }) do
        local rects = split(LANDSCAPE, second):rects()
        eq(rects.window.y, TOP)
        eq(rects.window.y + rects.window.h, LANDSCAPE[2] - BOTTOM)
        eq(rects.divider.y, TOP)
        eq(rects.reader.y, 0)
        eq(rects.reader.h, LANDSCAPE[2])
    end
end)

test("wherever the divider is, the board's part stays out of the edges it touches, and the board"
    .. " and its buttons stay in it", function()
        Splits.sweep(function(layout, where)
            local size = { layout.screen_w, layout.screen_h }
            local top, bottom = kept_bands(size)
            local rects = layout:rects()
            local touches_top = layout:splitAxis() == "x" or not layout:isTextFirst()
            local touches_bottom = layout:splitAxis() == "x" or layout:isTextFirst()
            eq(not (touches_top and overlap(rects.window, top)), true, where .. "top edge")
            eq(not (touches_bottom and overlap(rects.window, bottom)), true,
                where .. "bottom edge")
            eq(contains(rects.window, rects.board), true, where .. "board")
            eq(contains(rects.window, rects.buttons), true, where .. "buttons")
        end, function(layout) layout:setEdges(TOP, BOTTOM) end)
    end)

test("a tap on an edge kept free is not the window's", function()
    local layout = split(PORTRAIT)
    eq(layout:hit(PORTRAIT[1] / 2, PORTRAIT[2] - 1, false), nil)
end)

test("setting the edges says whether they changed, and the board fits its part again", function()
    local layout = Splits.new(PORTRAIT)
    local square = layout:squareSize()
    eq(layout:setEdges(0, 0), false)
    eq(layout:setEdges(TOP, 200), true)
    eq({ layout:edges() }, { TOP, 200 })
    eq(layout:squareSize() < square, true, "the board is smaller")
    eq(layout:setEdges(TOP, 200), false)
end)

test("swapped, the board fits the room the other edge leaves", function()
    local layout = Splits.new(PORTRAIT)
    layout:setEdges(0, 200)
    local square = layout:squareSize()
    layout:swapSplit()
    eq(layout:squareSize() > square, true, "the board grows back")
end)

test("floating, the edges change nothing", function()
    local layout = Splits.new(PORTRAIT)
    layout:setSplit(false)
    local window = layout:rects().window
    layout:setEdges(TOP, BOTTOM)
    eq(layout:rects().window, window)
end)

test("edges that are not whole pixels, 0 or more, are a programming error", function()
    local layout = Splits.new(PORTRAIT)
    for _, edges in ipairs({ { -1, 0 }, { 0, 2.5 }, { "3", 0 } }) do
        eq(pcall(layout.setEdges, layout, edges[1], edges[2]), false)
    end
end)

-- The bands kept free, cleared to the page's white before the reader paints (ui/readerarea.lua).

test("portrait: the band kept free is under the board's part with the book first, above it with"
    .. " the book second, as wide as the screen", function()
        eq(split(PORTRAIT):freeRects(), { band(PORTRAIT, PORTRAIT[2] - BOTTOM, PORTRAIT[2]) })
        eq(split(PORTRAIT, true):freeRects(), { band(PORTRAIT, 0, TOP) })
    end)

test("landscape: the bands kept free are above and under the board's part, as wide as it, never"
    .. " over the book", function()
        for _, second in ipairs({ false, true }) do
            local layout = split(LANDSCAPE, second)
            local window, reader = layout:rects().window, layout:rects().reader
            eq(layout:freeRects(), {
                { x = window.x, y = 0, w = window.w, h = TOP },
                { x = window.x, y = LANDSCAPE[2] - BOTTOM, w = window.w, h = BOTTOM },
            })
            for _, free in ipairs(layout:freeRects()) do
                eq(overlap(free, reader), false)
            end
        end
    end)

test("no bands are kept free with no margins, floating or closed", function()
    eq(Splits.new(PORTRAIT):freeRects(), {})
    local layout = split(PORTRAIT)
    layout:setSplit(false)
    eq(layout:freeRects(), {})
    layout = split(PORTRAIT)
    layout:setOpen(false)
    eq(layout:freeRects(), {})
end)
