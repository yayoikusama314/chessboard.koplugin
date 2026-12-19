-- The self-test scenario games (see selftest/runner.lua): the games of the book (H12) and the board
-- as it was left when the book is opened again (H13). Plays games at two pages, goes between them
-- from the list, renames and deletes one, fills the list, and opens the book again. The scenario
-- starts over in the reader opened again, which checks what came back.
local Event = require("ui/event")
local Helpers = require("selftest/helpers")
local Library = require("model/library")
local Rules = require("chess/rules")
local UIManager = require("ui/uimanager")
local dump = require("dump")

local answer_dialog = Helpers.answerDialog
local input_dialog = Helpers.inputDialog
local new_steps = Helpers.newSteps
local play_moves = Helpers.playMoves
local same_value = Helpers.sameValue
local set_dark = Helpers.setDark
local tap_buttons = Helpers.tapButtons
local top_widget = Helpers.topWidget

local RUY_LOPEZ = "e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1g1 f8e7 f1e1 b7b5 a4b3 d7d6 c2c3 e8g8"
local PAGES_ON = 5
-- How many short games are played to fill more than a page of the list.
local MANY = 9
local NAME = "Capablanca - Marshall"
local ENDING = "8/8/8/4k3/8/4K3/4P3/8 b - - 0 1"

local left -- what the reader opened first left, to compare; nil until then
local left_page -- and the page of the book it was at
local times_opened = 0 -- how many times the book was opened again

-- The page of the book shown, as the list writes it.
local function page_of(plugin)
    local area = plugin.window.area
    return area:pageLabel(area:place())
end

-- The list shown on top, or nil.
local function shown_list()
    return top_widget().list
end

local function tap_card(t, index, part)
    t:tapRect(shown_list():cards()[index][part or "title"])
end

-- Turns the pages of the list, from the one shown, to the game called NAME; returns the number of
-- its card there.
local function find_named(t)
    local list = shown_list()
    local page
    repeat
        page = list.page
        for i, card in ipairs(list:cards()) do
            if card.game.name == NAME then
                return i
            end
        end
        t:tapRect(list:rects().forward)
    until list.page == page
end

-- The book opened again: first split, as games leaves it, then minimized, then closed, each as the
-- time before left it.
local function reopened(t, plugin)
    times_opened = times_opened + 1
    -- Not newSteps, which goes to the page of the run: the book has to be where it was left.
    local steps = {}
    local function step(fn) steps[#steps + 1] = fn end
    local layout, session = plugin.layout, plugin.session
    if times_opened > 1 then
        step(function()
            t:shot("reopened_" .. times_opened)
            local minimized = times_opened == 2
            t:check(minimized and "left minimized, it is opened again minimized"
                or "left closed, it is opened again closed",
                layout:isOpen() == minimized and (layout:mode() == "minimized") == minimized,
                tostring(layout:isOpen()) .. " " .. layout:mode())
            t:check("and the games are there", same_value(session:serialize(), left))
            if minimized then
                plugin:toggle()
                plugin.ui:reloadDocument()
            end
        end)
        return steps
    end
    step(function()
        t:shot("reopened")
        t:check("opened again, the board is open and split as it was left",
            layout:isOpen() and layout:isSplit())
        t:check("with the same games, the same one on the board and the same side at the bottom",
            same_value(session:serialize(), left), dump(session:serialize()) .. " / " .. dump(left))
        t:check("and the games in the order chosen", session:gamesOrder() == Library.BY_PAGE,
            session:gamesOrder())
        t:check("at the same page of the book", page_of(plugin) == left_page,
            page_of(plugin) .. " " .. left_page)
        t:check("and the book in its part", Helpers.viewFits(plugin.ui, layout:readerRect()))
        tap_buttons(t, plugin, "float", "minimize")
        plugin.ui:reloadDocument()
    end)
    return steps
end

local function games(t, plugin)
    if left then
        return reopened(t, plugin)
    end
    local layout, session = plugin.layout, plugin.session
    local steps, step = new_steps(plugin)
    local first
    step(function()
        plugin:toggle()
        tap_buttons(t, plugin, "more", "split")
    end)
    step(function()
        tap_buttons(t, plugin, "games")
    end)
    step(function()
        t:shot("empty")
        t:check("the button shows the list, with no games yet", #shown_list().games == 0)
        t:tapRect(shown_list():rects().close)
        t:check("the cross closes it", top_widget() == plugin.ui)
        play_moves(t, plugin, RUY_LOPEZ)
        first = session.game:serialize()
    end)
    step(function()
        t:shot("board")
        plugin.ui:handleEvent(Event:new("GotoViewRel", PAGES_ON))
        tap_buttons(t, plugin, "games")
    end)
    step(function()
        t:shot("one")
        t:check("the game played is in the list, on the board",
            #shown_list().games == 1 and shown_list().games[1].current)
        t:tapRect(shown_list():rects().new)
    end)
    step(function()
        t:check("a new game closes the list and starts over", top_widget() == plugin.ui
            and session.game:size() == 0)
        play_moves(t, plugin, "d2d4")
        session:loadLink("https://lichess.org/analysis/" .. ENDING:gsub(" ", "_"))
        plugin.window:refresh(layout:dirtyRect())
        tap_buttons(t, plugin, "games")
    end)
    step(function()
        t:shot("three")
        local list = shown_list().games
        t:check("both games stay, the last started first", #list == 3 and list[1].count == 0
            and list[2].count == 1 and list[3].count == #first.moves, #list)
        local label = top_widget().label_of
        t:check("each with the page it was started at",
            tonumber(label(list[2].place)) > tonumber(label(list[3].place)),
            label(list[2].place) .. " " .. label(list[3].place))
        t:tapRect(shown_list():rects().orders[Library.BY_PAGE])
    end)
    step(function()
        t:shot("by_page")
        local list = shown_list().games
        t:check("by page, the first page goes first, and in a page the first started",
            list[1].count == #first.moves and list[2].count == 1 and list[3].count == 0)
        t:tapRect(shown_list():rects().orders[Library.RECENT])
        t:check("the other button puts the last one first again", shown_list().games[1].current)
        tap_card(t, 3)
    end)
    step(function()
        t:shot("opened")
        t:check("a tap on a game shows it as it was left", top_widget() == plugin.ui
            and same_value(session.game:serialize(), first))
        tap_buttons(t, plugin, "games")
        tap_card(t, 1, "menu")
    end)
    step(function()
        t:shot("menu")
        answer_dialog(t, "Rename")
    end)
    step(function()
        t:shot("rename")
        t:check("with no name yet, the page it is called by is only a hint",
            input_dialog():getInputText() == "")
        input_dialog():setInputText(NAME)
        answer_dialog(t, "Save")
    end)
    step(function()
        t:check("renamed, the list shows its name", shown_list().games[1].name == NAME)
        t:holdRect(shown_list():cards()[3].title)
    end)
    step(function()
        answer_dialog(t, "Delete")
    end)
    step(function()
        t:shot("delete")
        answer_dialog(t, "Delete")
    end)
    step(function()
        t:check("held and deleted, it leaves the list, and the board stays",
            #shown_list().games == 2 and same_value(session.game:serialize(), first),
            #shown_list().games)
        t:tapRect(shown_list():rects().close)
        for i = 1, MANY do
            session:reset()
            session.game:play(Rules.legalMoves(session.game:position())[i])
            plugin.window:refresh(layout:dirtyRect())
        end
        tap_buttons(t, plugin, "games")
    end)
    step(function()
        t:shot("pages")
        t:check("many games go on pages", shown_list():pages() > 1, shown_list():pages())
        t:tapRect(shown_list():rects().forward)
        t:check("the arrow turns them", shown_list().page == 2)
        t:tapRect(shown_list():rects().orders[Library.BY_PAGE])
        t:check("another order starts from the first page", shown_list().page == 1)
        set_dark(plugin, true)
        UIManager:setDirty(top_widget(), "ui")
    end)
    step(function()
        t:shot("dark")
        tap_card(t, find_named(t))
    end)
    step(function()
        set_dark(plugin, false)
        tap_buttons(t, plugin, "flip", "close_drawer")
        t:check("the game chosen on another page is on the board",
            session:games()[1].name == NAME)
        left, left_page = session:serialize(), page_of(plugin)
        plugin.ui:reloadDocument()
    end)
    return steps
end

return games
