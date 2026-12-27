-- The screen with the games of the book: where its title, its cards and its buttons go, which games
-- each page has, and what a tap finds. Plain numbers: ui/games.lua paints it.
local Layout = require("model/layout")
local Library = require("model/library")
local Notation = require("model/notation")
local Rect = require("model/rect")

local GameList = {}
GameList.__index = GameList

local ELLIPSIS = { kind = "text", text = "…" }

-- The orders of the games that have a button, from the left.
local ORDERS = { Library.RECENT, Library.BY_PAGE }

-- games: as Session:games gives them. order, page_of: how they are listed (Library.inOrder).
-- scale: Layout.scaleFor the screen; sizes: the design pixels of the screen (games in
-- model/sizes.lua).
function GameList.new(args)
    local px = {}
    for name, size in pairs(args.sizes) do
        px[name] = Layout.px(size, args.scale)
    end
    local self = setmetatable({ w = args.screen_w, h = args.screen_h, px = px, page = 1,
        order = args.order, page_of = args.page_of }, GameList)
    self:setGames(args.games)
    return self
end

-- Where the cards of the games start, under the title and the card that starts a new game.
local function cards_top(self)
    return self.px.bar + self.px.new + self.px.gap
end

-- How many cards fit down to bottom, at least one.
local function cards_to(self, bottom)
    local card, gap = self.px.card, self.px.gap
    return math.max(1, math.floor((bottom - cards_top(self)) / (card + gap)))
end

-- Takes the games to show, keeping the page while there is one. The pages have their buttons at the
-- foot only when the games do not fit in one.
function GameList:setGames(games)
    self.games = Library.inOrder(games, self.order, self.page_of)
    self.per_page = cards_to(self, self.h)
    if #games > self.per_page then
        self.per_page = cards_to(self, self.h - self.px.bar)
    end
    self.page = Rect.clamp(self.page, 1, self:pages())
end

-- Takes the games to show in another order, from the first page.
function GameList:setOrder(order, games)
    self.order, self.page = order, 1
    self:setGames(games)
end

function GameList:pages()
    return math.max(1, math.ceil(#self.games / self.per_page))
end

-- Goes some pages on (back when negative), within those there are. True when the page changed.
function GameList:turn(pages)
    local before = self.page
    self.page = Rect.clamp(before + pages, 1, self:pages())
    return self.page ~= before
end

-- The parts of a card: menu, its button with three dots on the right; mark, the bar of the game on
-- the board; and its two lines, title over moves.
local function card_parts(self, card)
    local px = self.px
    local line_h = math.floor((card.h - 2 * px.edge) / 2)
    local line = { x = card.x + px.pad, y = card.y + px.edge, h = line_h,
        w = card.w - px.pad - px.menu }
    return {
        card = card,
        menu = { x = card.x + card.w - px.menu, y = card.y, w = px.menu, h = card.h },
        mark = { x = card.x + math.floor((px.pad - px.mark) / 2), y = card.y + px.mark_inset,
            w = px.mark, h = card.h - 2 * px.mark_inset },
        title = line,
        moves = { x = line.x, y = line.y + line_h, w = line.w, h = line_h },
    }
end

-- The cards of the page shown: { game, card, menu, mark, title, moves }, game as given.
function GameList:cards()
    local px, cards = self.px, {}
    for row = 1, self.per_page do
        local game = self.games[(self.page - 1) * self.per_page + row]
        if not game then
            break
        end
        cards[row] = card_parts(self, { x = px.side, w = self.w - 2 * px.side, h = px.card,
            y = cards_top(self) + (row - 1) * (px.card + px.gap) })
        cards[row].game = game
    end
    return cards
end

-- Where the buttons that choose the order go, by order, side by side on the left of close; and the
-- card of the one chosen, lower than its button.
local function order_rects(self, close)
    local px, orders = self.px, {}
    for i, order in ipairs(ORDERS) do
        orders[order] = { x = close.x - (#ORDERS - i + 1) * px.order, y = 0, w = px.order,
            h = px.bar }
    end
    local chosen = orders[self.order]
    return orders, Rect.band(chosen, px.order_inset, px.bar - px.order_inset)
end

-- The rest of the screen: title, orders, the button of each order of the games, chosen, the card
-- of that of the one they are in, and close, at the top; new, the card that starts a new game;
-- empty, the room for what is said when there are no games; and, when there is more than one page,
-- back, pages and forward at the foot.
function GameList:rects()
    local px, w = self.px, self.w
    local close = { x = w - px.side - px.menu, y = 0, w = px.menu, h = px.bar }
    local orders, chosen = order_rects(self, close)
    local title_x = px.side + px.pad
    local rects = {
        title = { x = title_x, y = 0, h = px.bar, w = orders[ORDERS[1]].x - px.gap - title_x },
        orders = orders,
        chosen = chosen,
        close = close,
        new = { x = px.side, y = px.bar, w = w - 2 * px.side, h = px.new },
    }
    if #self.games == 0 then
        rects.empty = Rect.band(rects.new, cards_top(self), self.h)
    end
    if self:pages() > 1 then
        local foot = { x = math.floor(w / 2) - px.bar, y = self.h - px.bar, w = 2 * px.bar,
            h = px.bar }
        rects.pages = foot
        rects.back = { x = foot.x - px.bar, y = foot.y, w = px.bar, h = px.bar }
        rects.forward = { x = foot.x + foot.w, y = foot.y, w = px.bar, h = px.bar }
    end
    return rects
end

-- What a tap at x, y finds: nil, { button = "close" | "new" | "back" | "forward" },
-- { order = the one its button chooses }, or a game: { game = as given, menu = whether on its three
-- dots }.
function GameList:hit(x, y)
    local rects = self:rects()
    for _, id in ipairs({ "close", "new", "back", "forward" }) do
        if rects[id] and Rect.hasPoint(rects[id], x, y) then
            return { button = id }
        end
    end
    for order, rect in pairs(rects.orders) do
        if Rect.hasPoint(rect, x, y) then
            return { order = order }
        end
    end
    for _, card in ipairs(self:cards()) do
        if Rect.hasPoint(card.card, x, y) then
            return { game = card.game, menu = Rect.hasPoint(card.menu, x, y) }
        end
    end
end

-- What the right of the card of a game says, from the left: { text = i18n key, value = its %1 }, ...
-- The page where it was started (as the book writes it, nil when not known) is always the last, so
-- that it shows for a game with a name too, at the same edge on every card.
function GameList.details(game, page)
    local details = {}
    if game.current then
        details[1] = { text = "On the board" }
    end
    if game.count > 0 then
        details[#details + 1] = { text = game.count == 1 and "%1 move" or "%1 moves",
            value = game.count }
    end
    if page then
        details[#details + 1] = { text = "Page %1", value = page }
    end
    return details
end

-- The most moves a line can have room for: how many to ask Session:opening for.
GameList.MOST_MOVES = 16

-- How a game starts (as Session:opening gives it) written in one line of room, as wide as width_of
-- says each part is: the parts of the moves that fit, and an ellipsis when the line goes on. Empty
-- for a game with no moves.
function GameList.openingParts(opening, width_of, room)
    local moves = opening.moves
    if #moves == 0 then
        return {}
    end
    local parts = Notation.parts(moves, opening.numbered)
    if not opening.more and Notation.width(parts, width_of) <= room then
        return parts
    end
    parts = Notation.fit(moves, opening.numbered, width_of, room - width_of(ELLIPSIS), 0)
    parts[#parts + 1] = ELLIPSIS
    return parts
end

return GameList
