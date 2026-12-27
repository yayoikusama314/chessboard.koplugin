-- The screen with the games of the book: paints model/gamelist.lua over the whole screen, with the
-- cards, the figurines and the grays of the window, light or dark, and turns the gestures on it
-- into calls to the model.
local ButtonDialog = require("ui/widget/buttondialog")
local ConfirmBox = require("ui/widget/confirmbox")
local Device = require("device")
local GameList = require("model/gamelist")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local I18n = require("i18n")
local InfoMessage = require("ui/widget/infomessage")
local InputContainer = require("ui/widget/container/inputcontainer")
local InputDialog = require("ui/widget/inputdialog")
local Kit = require("ui/kit")
local Rect = require("model/rect")
local Strip = require("ui/notation")
local Theme = require("ui/theme")
local UIManager = require("ui/uimanager")

local Screen = Device.screen

-- How many pages a swipe goes on, by its direction.
local SWIPES = { west = 1, north = 1, east = -1, south = -1 }

local GamesScreen = InputContainer:extend{
    session = nil, -- model/session.lua
    label_of = nil, -- the page of a place of the book, as a text
    page_of = nil, -- and as a number, to put the games in order
    on_new = nil, -- called to start a new game, the screen closed
    on_open = nil, -- called with the id of the game to show, the screen closed
    on_delete = nil, -- called with the id of the game to delete
    covers_fullscreen = true,
}

function GamesScreen:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    self.list = GameList.new{ screen_w = self.dimen.w, screen_h = self.dimen.h,
        scale = Theme.scale(), sizes = Theme.SIZES.games, games = self.session:games(),
        order = self.session:gamesOrder(), page_of = self.page_of }
    self.openings = {}
    if Device:hasKeys() then
        self.key_events.Close = { { Device.input.group.Back } }
        self.key_events.NextPage = { { Device.input.group.PgFwd } }
        self.key_events.PrevPage = { { Device.input.group.PgBack } }
    end
    for name, ges in pairs({ Tap = "tap", Hold = "hold", Swipe = "swipe" }) do
        self.ges_events[name] = { GestureRange:new{ ges = ges, range = self.dimen } }
    end
end

function GamesScreen:repaint()
    UIManager:setDirty(self, "ui", self.dimen)
end

-- Shows the games again, after one was renamed or deleted.
function GamesScreen:update()
    self.list:setGames(self.session:games())
    self:repaint()
end

-- The page of the book where a game was started, as the book writes it; nil when not known.
function GamesScreen:pageLabel(game)
    return game.place and self.label_of(game.place)
end

-- What a game with no name is called: its page.
function GamesScreen:pageOf(game)
    local page = self:pageLabel(game)
    return page and I18n.template("Page %1", page) or I18n.t("Game")
end

function GamesScreen:nameOf(game)
    return game.name or self:pageOf(game)
end

-- Gestures --------------------------------------------------------------------------------------

function GamesScreen:turn(pages)
    if self.list:turn(pages) then
        self:repaint()
    end
end

-- Lists the games in another order, kept with the preferences.
function GamesScreen:choose(order)
    if self.session:setGamesOrder(order) then
        self.list:setOrder(order, self.session:games())
        self:repaint()
    end
end

-- Asks for the name of a game with the keyboard; left empty, it is called by its page, as the hint
-- shows.
function GamesScreen:rename(game)
    local dialog
    dialog = InputDialog:new{
        title = I18n.t("Name of the game"),
        input = game.name or "",
        input_hint = self:pageOf(game),
        buttons = { {
            { text = I18n.t("Cancel"), id = "close",
                callback = function() UIManager:close(dialog) end },
            { text = I18n.t("Save"), is_enter_default = true, callback = function()
                self.session:renameGame(game.id, dialog:getInputText())
                UIManager:close(dialog)
                self:update()
            end },
        } },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function GamesScreen:delete(game)
    UIManager:show(ConfirmBox:new{
        text = I18n.template(self.session.deletingGame(game.count), self:nameOf(game), game.count),
        ok_text = I18n.t("Delete"),
        cancel_text = I18n.t("Cancel"),
        ok_callback = function()
            self.on_delete(game.id)
            self:update()
        end,
    })
end

-- What can be done with a game, from its three dots or holding it.
function GamesScreen:showMenu(game)
    local dialog
    local function item(text, action)
        return { { text = I18n.t(text), callback = function()
            UIManager:close(dialog)
            action(self, game)
        end } }
    end
    dialog = ButtonDialog:new{
        title = self:nameOf(game),
        title_align = "center",
        width_factor = 0.6,
        buttons = { item("Rename", self.rename), item("Delete", self.delete) },
    }
    UIManager:show(dialog)
end

local ACTIONS = {
    close = function(self) self:onClose() end,
    new = function(self)
        self:onClose()
        self.on_new()
    end,
    back = function(self) self:turn(-1) end,
    forward = function(self) self:turn(1) end,
}

function GamesScreen:onTap(_, ges)
    local hit = self.list:hit(ges.pos.x, ges.pos.y)
    if not hit then
        return true
    end
    if hit.button then
        ACTIONS[hit.button](self)
    elseif hit.order then
        self:choose(hit.order)
    elseif hit.menu then
        self:showMenu(hit.game)
    else
        self:onClose()
        self.on_open(hit.game.id)
    end
    return true
end

function GamesScreen:onHold(_, ges)
    local hit = self.list:hit(ges.pos.x, ges.pos.y)
    if hit and hit.game then
        self:showMenu(hit.game)
    end
    return true
end

function GamesScreen:onSwipe(_, ges)
    self:turn(SWIPES[ges.direction] or 0)
    return true
end

function GamesScreen:onNextPage()
    self:turn(1)
    return true
end

function GamesScreen:onPrevPage()
    self:turn(-1)
    return true
end

-- The screen covers the text of the page and leaves it again: both flash once, as when the window
-- opens.
function GamesScreen:onShow()
    UIManager:setDirty(self, "flashui", self.dimen)
    return true
end

function GamesScreen:onClose()
    UIManager:close(self, "flashui", self.dimen)
    return true
end

-- The screen turned: the list is laid out again for it, on its first page.
function GamesScreen:onScreenResize()
    self:init()
    self:repaint()
end

-- Painting --------------------------------------------------------------------------------------

-- A button of this screen: its icon in the middle of its cell.
local function paint_icon(bb, cell, icon, faint)
    Kit.mask(bb, Theme.iconMask(icon, Theme.px(Theme.GAMES.icon)), cell,
        faint and Theme.GAMES.faint or Theme.BUTTON.ink)
end

-- The buttons that choose the order, each with the icon called as it: the one chosen on a card, the
-- others lighter, as the tools of the editor.
local function paint_orders(bb, rects, chosen)
    Kit.panel(bb, rects.chosen)
    for order, rect in pairs(rects.orders) do
        paint_icon(bb, rect, order, order ~= chosen)
    end
end

-- A text at the left of a line, cut with an ellipsis to its width.
local function paint_left(bb, line, text, size, color, bold)
    Kit.textAt(bb, line, text, { size = Theme.px(size), color = color, bold = bold })
end

-- The card that starts a new game: a plus and its text, together in the middle.
local function paint_new(bb, rect)
    local style = Theme.GAMES
    Kit.panel(bb, rect)
    Kit.iconText(bb, rect, Theme.iconMask("bigger", Theme.px(style.icon)), I18n.t("New game"),
        { size = Theme.px(style.name), color = Theme.BUTTON.ink, gap = Theme.px(style.gap) })
end

-- The line under the name of a game: its first moves; with none, that its position was set up and
-- who is to move.
function GamesScreen:paintOpening(bb, line, game)
    local opening = self.openings[game.id] or self.session:opening(game.id, GameList.MOST_MOVES)
    self.openings[game.id] = opening
    if #opening.moves > 0 then
        Strip.paintLine(bb, line, GameList.openingParts(opening, Strip.measure(line.h), line.w))
        return
    end
    paint_left(bb, line, I18n.t(opening.turn == "w" and "Position, White to move"
        or "Position, Black to move"), Theme.GAMES.detail, Theme.GAMES.faint)
end

-- The details of a game (see GameList.details) in one text.
function GamesScreen:detailsOf(game)
    local texts = {}
    for i, detail in ipairs(GameList.details(game, self:pageLabel(game))) do
        texts[i] = I18n.template(detail.text, detail.value)
    end
    return table.concat(texts, " · ")
end

function GamesScreen:paintCard(bb, card)
    local style, game = Theme.GAMES, card.game
    Kit.panel(bb, card.card)
    if game.current then
        Kit.fill(bb, card.mark, Theme.BUTTON.ink)
    end
    local detail_w = Kit.textAt(bb, card.title, self:detailsOf(game),
        { size = Theme.px(style.detail), color = style.faint, right = true })
    local title = { x = card.title.x, y = card.title.y, h = card.title.h,
        w = card.title.w - detail_w - Theme.px(style.gap) }
    paint_left(bb, title, self:nameOf(game), style.name, Theme.BUTTON.ink, true)
    self:paintOpening(bb, card.moves, game)
    paint_icon(bb, card.menu, "more")
end

-- The pages at the foot: the one shown, between the buttons that turn them.
function GamesScreen:paintPages(bb, rects)
    local list = self.list
    paint_icon(bb, rects.back, "backward", list.page == 1)
    paint_icon(bb, rects.forward, "forward", list.page == list:pages())
    Kit.text(bb, rects.pages, list.page .. " / " .. list:pages(), Theme.px(Theme.GAMES.name),
        Theme.BUTTON.ink)
end

function GamesScreen:paintTo(bb)
    Theme.useDark(self.session:isDark())
    local style, rects = Theme.GAMES, self.list:rects()
    Kit.fill(bb, self.dimen, Theme.BUTTON.ground)
    paint_left(bb, rects.title, I18n.t("Games of the book"), style.title, Theme.BUTTON.ink, true)
    paint_orders(bb, rects, self.list.order)
    paint_icon(bb, rects.close, "close")
    paint_new(bb, rects.new)
    for _, card in ipairs(self.list:cards()) do
        self:paintCard(bb, card)
    end
    if rects.empty then
        Kit.text(bb, Rect.band(rects.empty, rects.empty.y, rects.empty.y + rects.new.h),
            I18n.t("The games you play are kept here."), Theme.px(style.detail), style.faint)
    end
    if rects.pages then
        self:paintPages(bb, rects)
    end
end

-- Says why a game could not be shown.
function GamesScreen.tell(err)
    UIManager:show(InfoMessage:new{ text = I18n.t(err) })
end

return GamesScreen
