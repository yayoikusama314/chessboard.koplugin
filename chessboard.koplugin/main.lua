-- Plugin entry point: menu entry, life cycle and the link between the reader and the window.
--
-- Copyright (C) 2026 Felipe Marelli
-- Licensed under the GNU Affero General Public License, version 3: see LICENSE.
local ConfirmBox = require("ui/widget/confirmbox")
local Device = require("device")
local Game = require("chess/game")
local I18n = require("i18n")
local Layout = require("model/layout")
local News = require("model/news")
local Preferences = require("model/preferences")
local PrefsFile = require("prefsfile")
local ReaderArea = require("ui/readerarea")
local Session = require("model/session")
local State = require("model/state")
local Store = require("store")
local Theme = require("ui/theme")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local Window = require("ui/window")
local logger = require("logger")

local Screen = Device.screen

-- What starts each item of the news.
local NEWS_BULLET = "• "

-- Reader tap zones that the window has to come before.
local TAP_OVERRIDES = {
    "tap_link", "readerhighlight_tap", "readerhighlight_tap_select_mode",
    "readerfooter_tap", "readermenu_tap", "readermenu_ext_tap",
    "readerconfigmenu_tap", "readerconfigmenu_ext_tap",
    "tap_forward", "tap_backward", "inertial_scrolling_tap",
}

-- Edge swipes of the Gestures plugin; each comes with a "_pan" and a "_pan_release" zone.
local EDGE_SWIPES = {
    "left_edge_down", "left_edge_up", "right_edge_down", "right_edge_up",
    "top_edge_right", "top_edge_left", "bottom_edge_right", "bottom_edge_left",
}

local function edge_zones(suffix)
    local ids = {}
    for _, edge in ipairs(EDGE_SWIPES) do
        ids[#ids + 1] = "one_finger_swipe_" .. edge .. suffix
    end
    return ids
end

local function join(...)
    local all = {}
    for _, list in ipairs({ ... }) do
        for _, id in ipairs(list) do
            all[#all + 1] = id
        end
    end
    return all
end

-- The gestures a drag is made of, with the reader and Gestures plugin zones that the window has
-- to come before, so that a drag that starts on the window does not turn the page or select text.
local DRAG_OVERRIDES = {
    touch = { "inertial_scrolling_touch" },
    hold ={ "readerhighlight_hold", "readerfooter_hold", "hold_top_left_corner",
        "hold_top_right_corner", "hold_bottom_left_corner", "hold_bottom_right_corner" },
    hold_pan = { "readerhighlight_hold_pan" },
    hold_release = { "readerhighlight_hold_release" },
    pan = join({ "paging_pan", "rolling_pan", "readermenu_pan", "readermenu_ext_pan",
        "readerconfigmenu_pan", "readerconfigmenu_ext_pan" }, edge_zones("_pan")),
    pan_release = join({ "paging_pan_release", "rolling_pan_release" },
        edge_zones("_pan_release")),
    swipe = join({ "paging_swipe", "rolling_swipe", "swipe_link", "readermenu_swipe",
        "readermenu_ext_swipe", "readerconfigmenu_swipe", "readerconfigmenu_ext_swipe",
        "short_diagonal_swipe" }, edge_zones("")),
    multiswipe = { "multiswipe" },
}

-- A reader touch zone over the whole screen for one gesture, that comes before the given zones.
-- The window lets through what is not on it.
local function touch_zone(ges, overrides, handler)
    return {
        id = "chessboard_" .. ges,
        ges = ges,
        screen_zone = { ratio_x = 0, ratio_y = 0, ratio_w = 1, ratio_h = 1 },
        overrides = overrides,
        handler = handler,
    }
end

local ChessBoard = WidgetContainer:extend{
    name = "chessboard",
    is_doc_only = true,
}

function ChessBoard:init()
    Theme.setPluginDir(self.path)
    self.layout = Layout.new{
        screen_w = Screen:getWidth(),
        screen_h = Screen:getHeight(),
        scale = Theme.scale(),
        sizes = Theme.SIZES,
    }
    self.session = Session.new(assert(Game.new()))
    self.news = News.new(self.version)
    local ok, warning = Preferences.apply(PrefsFile.read(), self.layout, self.session, self.news)
    if not ok then
        logger.warn("chessboard:", warning)
    end
    self:readState()
    self.ui.menu:registerToMainMenu(self)
end

-- Takes up what is kept with the book: its games, and how the window was, for when the reader is
-- ready.
function ChessBoard:readState()
    if os.getenv("CHESSBOARD_SELFTEST") then
        require("selftest/runner").forgetBook(self.ui.doc_settings)
    end
    local ok, window = State.apply(Store.read(self.ui.doc_settings), self.session)
    if ok then
        self.window_left = window
    else
        logger.warn("chessboard:", window)
    end
end

-- Writes the choices kept across books to the plugin's own file.
function ChessBoard:savePreferences()
    PrefsFile.write(Preferences.of(self.layout, self.session, self.news))
end

-- Called by the reader when it saves its settings: on closing the book, on suspend and now and
-- then. What is kept with the book goes in the book's own.
function ChessBoard:onSaveSettings()
    self:savePreferences()
    Store.write(self.ui.doc_settings, State.of(self.layout, self.session))
end

function ChessBoard:addToMainMenu(menu_items)
    menu_items.chessboard = {
        text = I18n.t("Chess board"),
        sorting_hint = "tools",
        checked_func = function() return self.layout:isOpen() end,
        callback = function() self:toggle() end,
    }
end

function ChessBoard:onReaderReady()
    self.window = Window.new(self.view, self.layout, self.session, ReaderArea.new(self.ui),
        function() self:savePreferences() end)
    self.view:registerViewModule("chessboard", self)
    local zones = { touch_zone("tap", TAP_OVERRIDES, function(ges) return self:onTap(ges) end) }
    for ges, overrides in pairs(DRAG_OVERRIDES) do
        zones[#zones + 1] = touch_zone(ges, overrides, function(g) return self:onDrag(g) end)
    end
    self.ui:registerTouchZones(zones)
    self:addToHighlightDialog()
    self:addToExternalLinkDialog()
    -- Once the reader has painted the book: split, it is laid out again for its part.
    UIManager:nextTick(function()
        self:guard("reopen", self.window.reopen, self.window, self.window_left)
    end)
    if os.getenv("CHESSBOARD_SELFTEST") then
        -- The news would cover what the scenarios tap: only the scenario news shows them.
        self.hides_news = true
        self.selftest = require("selftest/runner").start(self)
    end
end

-- The text of the news of News:pending: the version above a list of them.
function ChessBoard.newsText(news)
    local lines = { I18n.template(I18n.t("What's new in version %1"), news.version), "" }
    for _, item in ipairs(news.items) do
        lines[#lines + 1] = NEWS_BULLET .. I18n.t(item)
    end
    return table.concat(lines, "\n")
end

-- The news of the version installed not seen yet, if any, with a single button that dismisses them
-- for good.
function ChessBoard:showNews()
    local news = self.news:pending()
    if not news then
        return
    end
    UIManager:show(ConfirmBox:new{
        text = ChessBoard.newsText(news),
        icon = "notice-info",
        no_ok_button = true,
        dismissable = false,
        cancel_text = I18n.t("Got it"),
        cancel_callback = function()
            self.news:dismiss()
            self:savePreferences()
        end,
    })
end

-- A button in the dialog of a text selected in the book, that plays its moves on the board; only
-- when the text has moves. The name sorts it before "12_search", which KOReader keeps last.
function ChessBoard:addToHighlightDialog()
    self.ui.highlight:addToHighlightDialog("12_chessboard_moves", function(highlight)
        return {
            text = I18n.t("Play on the board"),
            show_in_highlight_dialog_func = function()
                return Session.hasMoves(highlight.selected_text.text)
            end,
            callback = function()
                local text = highlight.selected_text.text
                highlight:onClose()
                self:guard("moves", self.window.loadMoves, self.window, text)
            end,
        }
    end)
end

-- A button in the dialog of a link of the book, that loads on the board the position or the game it
-- carries to lichess; only for such links. The name sorts it before KOReader's own buttons.
function ChessBoard:addToExternalLinkDialog()
    self.ui.link:addToExternalLinkDialog("05_chessboard_position", function(link, url)
        return {
            text = I18n.t("Load on the board"),
            show_in_dialog_func = function()
                return Session.hasPosition(url)
            end,
            callback = function()
                UIManager:close(link.external_link_dialog)
                self:guard("link", self.window.loadLink, self.window, url)
            end,
        }
    end)
end

-- Opens or closes the board; opened, it shows the news not seen yet.
function ChessBoard:toggle()
    if self.window then
        self.window:toggle()
        if self.layout:isOpen() and not self.hides_news then
            self:showNews()
        end
    end
end

-- Calls fn, its failure logged and the window closed (see Window:guard); false when it failed.
function ChessBoard:guard(what, fn, ...)
    local ok, result = self.window:guard(what, fn, ...)
    return ok and result
end

function ChessBoard:onTap(ges)
    return self:guard("tap", self.window.onTap, self.window, ges)
end

function ChessBoard:onDrag(ges)
    return self:guard("drag", self.window.onDrag, self.window, ges)
end

-- Called by ReaderView after it paints the page.
function ChessBoard:paintTo(bb)
    self:guard("paint", self.window.paintTo, self.window, bb)
end

-- Called by ReaderView when the screen turns or changes size, and when the book is given a part of
-- the screen. On a turned screen KOReader gives the book the whole of it: once it is done, the book
-- is given its part again.
function ChessBoard:resetLayout()
    if self.layout:setScreen(Screen:getWidth(), Screen:getHeight()) and self.window then
        UIManager:nextTick(function()
            self:guard("turn", self.window.fitReader, self.window, true)
        end)
    end
end

-- Sent by the reader's status bar when it shows or hides.
function ChessBoard:onReaderFooterVisibilityChange()
    if self.window then
        self:guard("footer", self.window.followFooter, self.window)
    end
end

function ChessBoard:onCloseDocument()
    if self.selftest then
        self.selftest:stop()
    end
    Theme.free()
end

return ChessBoard
