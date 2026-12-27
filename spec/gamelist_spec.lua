-- The screen with the games of the book (H12 C3): model/gamelist.lua.
local GameList = require("model/gamelist")
local Games = require("games")
local Helper = require("helper")
local Layout = require("model/layout")
local Library = require("model/library")
local Rects = require("rects")
local SIZES = require("model/sizes")
local Splits = require("splits")
local eq, test = Helper.eq, Helper.test
local center, contains, overlap = Rects.center, Rects.contains, Rects.overlap

local MIN_TOUCH = 39

local function games(count)
    local list = {}
    for i = 1, count do
        list[i] = { id = i, count = i, place = -i }
    end
    return list
end

local function list_of(count, size)
    size = size or Splits.PORTRAIT
    return GameList.new{ screen_w = size[1], screen_h = size[2],
        scale = Layout.scaleFor(size[1], size[2]), sizes = SIZES.games, games = games(count),
        order = Library.RECENT, page_of = function(place) return place end }
end

local function shown_ids(list)
    local ids = {}
    for i, card in ipairs(list:cards()) do
        ids[i] = card.game.id
    end
    return ids
end

test("with no games there are no cards nor pages, and room to say so", function()
    local list = list_of(0)
    eq({ #list:cards(), list:pages() }, { 0, 1 })
    assert(list:rects().empty)
    eq(list_of(1):rects().empty, nil)
end)

test("games that fit have one page, with no buttons to turn it", function()
    local list = list_of(3)
    eq(shown_ids(list), { 1, 2, 3 })
    eq({ list:pages(), list:turn(1), list:turn(-1) }, { 1, false, false })
    eq(list:rects().forward, nil)
end)

test("more games go on pages, turned within those there are", function()
    local list = list_of(30)
    local first = #list:cards()
    eq(list:pages(), math.ceil(30 / first))
    eq(list:turn(-1), false)
    eq(list:turn(1), true)
    eq(shown_ids(list)[1], first + 1)
    list:turn(100)
    eq(list.page, list:pages())
    local last = shown_ids(list)
    eq(last[#last], 30)
end)

test("with fewer games the page shown is one there still is", function()
    local list = list_of(30)
    list:turn(100)
    list:setGames(games(2))
    eq({ list.page, #list:cards() }, { 1, 2 })
end)

test("in another order the games start from the first page, and stay in it", function()
    local list = list_of(30)
    list:turn(1)
    list:setOrder(Library.BY_PAGE, games(30))
    eq({ list.page, shown_ids(list)[1], shown_ids(list)[2] }, { 1, 30, 29 })
    list:setGames(games(29))
    eq(shown_ids(list)[1], 29)
    list:setOrder(Library.RECENT, games(29))
    eq(shown_ids(list)[1], 1)
end)

test("the card of the order chosen is on its button", function()
    local list = list_of(3)
    for _, order in ipairs({ Library.BY_PAGE, Library.RECENT }) do
        list:setOrder(order, games(3))
        assert(contains(list:rects().orders[order], list:rects().chosen), order)
    end
end)

test("on every screen the cards and the buttons are on it, apart and big enough", function()
    for _, size in ipairs(Splits.SWEEP) do
        local where = size[1] .. "x" .. size[2]
        local least = Layout.px(MIN_TOUCH, Layout.scaleFor(size[1], size[2]))
        for _, count in ipairs({ 1, 5, 6, 7, 8, 9, 40 }) do
            local list, taps = list_of(count, size), {}
            local rects = list:rects()
            for _, id in ipairs({ "close", "new", "back", "forward" }) do
                taps[#taps + 1] = rects[id]
            end
            for _, rect in pairs(rects.orders) do
                taps[#taps + 1] = rect
                assert(not overlap(rect, rects.title) and rects.title.w > 0, where .. " title")
            end
            for _, card in ipairs(list:cards()) do
                taps[#taps + 1] = card.card
                for _, part in ipairs({ "menu", "mark", "title", "moves" }) do
                    assert(contains(card.card, card[part]), where .. " " .. part)
                end
                assert(card.menu.w >= least and not overlap(card.menu, card.title), where)
            end
            for i, rect in ipairs(taps) do
                assert(contains({ x = 0, y = 0, w = size[1], h = size[2] }, rect), where .. " out")
                assert(rect.w >= least and rect.h >= least, where .. " small")
                for j = i + 1, #taps do
                    assert(not overlap(rect, taps[j]), where .. " overlap")
                end
            end
        end
    end
end)

test("a tap finds the buttons, a game and its three dots", function()
    local list = list_of(30)
    local rects, card = list:rects(), list:cards()[2]
    for _, id in ipairs({ "close", "new", "back", "forward" }) do
        eq(list:hit(center(rects[id])), { button = id })
    end
    for order, rect in pairs(rects.orders) do
        eq(list:hit(center(rect)), { order = order })
    end
    eq(list:hit(center(card.title)), { game = card.game, menu = false })
    eq(list:hit(center(card.menu)), { game = card.game, menu = true })
    eq(list:hit(center(rects.title)), nil)
end)

test("a card says on its right how many moves its game has and, always the last, its page",
    function()
        local page = { text = "Page %1", value = "65" }
        eq(GameList.details({ count = 1 }, "65"), { { text = "%1 move", value = 1 }, page })
        eq(GameList.details({ count = 16, name = "Capablanca - Marshall" }, "65"),
            { { text = "%1 moves", value = 16 }, page })
        eq(GameList.details({ count = 0 }, "65"), { page })
        eq(GameList.details({ count = 2, current = true }, "65"),
            { { text = "On the board" }, { text = "%1 moves", value = 2 }, page })
        eq(GameList.details({ count = 0 }, nil), {})
    end)

-- Each text as wide as its letters, a figurine one, a gap one.
local function width_of(part)
    return part.text and #part.text:gsub("…", ".") or 1
end

-- The opening of a game of some moves, written in a room.
local function written(room, most, ...)
    local library = Library.new()
    library:start(Games.of(nil, ...):serialize(), false, 1)
    local text = {}
    for i, part in ipairs(GameList.openingParts(library:opening(1, most), width_of, room)) do
        text[i] = part.text or part.piece or " "
    end
    return table.concat(text)
end

test("the opening of a game is written up to the room, with an ellipsis when it goes on", function()
    local moves = { "e2e4", "e7e5", "g1f3", "b8c6" }
    eq(written(100, 16, unpack(moves)), "1.e4 e5 2.Nf3 Nc6")
    eq(written(17, 16, unpack(moves)), "1.e4 e5 2.Nf3 Nc6")
    eq(written(16, 16, unpack(moves)), "1.e4 e5 2.Nf3…")
    eq(written(100, 2, unpack(moves)), "1.e4 e5…")
    eq(written(100, 16), "")
end)
