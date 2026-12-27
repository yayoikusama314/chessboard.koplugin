-- The self-test scenario readme (see selftest/runner.lua).
local Event = require("ui/event")
local Helpers = require("selftest/helpers")

local RUY_LOPEZ = Helpers.RUY_LOPEZ
local new_steps = Helpers.newSteps
local play_moves = Helpers.playMoves
local set_dark = Helpers.setDark
local tap_buttons = Helpers.tapButtons
local tap_squares = Helpers.tapSquares
local top_widget = Helpers.topWidget

-- Screenshots for the README: a board nearly as big as it gets, in the middle of the screen, with
-- the Marshall Attack (Capablanca-Marshall, New York 1918); a selected pawn; the editor; and the
-- smallest board in a corner, to read beside it; the window minimized to its tile; split, the tree
-- of moves with 8...d6, the Chigorin, as a variation, back on its fork with the chips; and the list
-- of games, dark too, with lines of the Sicilian. Run it on a book in the public domain.
local README_SHRINK_STEPS = 2
local VARIATION = "d7d6 h2h3 c6a5"
-- The games of the list, from the first started, each some pages after the one before.
local SICILIANS = {
    { name = "Smith-Morra Gambit", pages = 0,
        moves = "1.e4 c5 2.d4 cxd4 3.c3 dxc3 4.Nxc3 Nc6 5.Nf3 d6 6.Bc4 e6 7.O-O Nf6" },
    { name = "Alapin", pages = 4,
        moves = "1.e4 c5 2.c3 d5 3.exd5 Qxd5 4.d4 Nf6 5.Nf3 e6 6.Bd3 Be7" },
    { name = "Taimanov", pages = 7,
        moves = "1.e4 c5 2.Nf3 e6 3.d4 cxd4 4.Nxd4 Nc6 5.Nc3 Qc7 6.Be3 a6 7.Qd2 Nf6 8.O-O-O Bb4" },
    { name = "Scheveningen, Keres Attack", pages = 5,
        moves = "1.e4 c5 2.Nf3 d6 3.d4 cxd4 4.Nxd4 Nf6 5.Nc3 e6 6.g4 h6 7.h4 Nc6 8.Rg1 h5" },
    { name = "Sveshnikov", pages = 6,
        moves = "1.e4 c5 2.Nf3 Nc6 3.d4 cxd4 4.Nxd4 Nf6 5.Nc3 e5 6.Ndb5 d6 7.Bg5 a6 8.Na3 b5 "
            .. "9.Bxf6 gxf6 10.Nd5 f5" },
    { name = "Dragon, Yugoslav Attack", pages = 8,
        moves = "1.e4 c5 2.Nf3 d6 3.d4 cxd4 4.Nxd4 Nf6 5.Nc3 g6 6.Be3 Bg7 7.f3 O-O 8.Qd2 Nc6 "
            .. "9.Bc4 Bd7 10.O-O-O Rc8" },
    { name = "Najdorf, 6.Bg5", pages = 5,
        moves = "1.e4 c5 2.Nf3 d6 3.d4 cxd4 4.Nxd4 Nf6 5.Nc3 a6 6.Bg5 e6 7.f4 Be7 8.Qf3 Qc7 "
            .. "9.O-O-O Nbd7" },
}

local function readme(t, plugin)
    local layout = plugin.layout
    local steps, step = new_steps(plugin)
    -- Moves the window to x, y (kept inside the screen) and repaints it.
    local function move_window(x, y)
        local before = layout:rects()
        layout:moveTo(x, y)
        plugin.window:refresh(layout:dirtyRect(before))
    end
    -- Taps a size button until it is disabled.
    local function resize_fully(button, steps_back)
        while layout:canResize(steps_back) do
            tap_buttons(t, plugin, button)
        end
    end
    -- Plays the lines of the Sicilian as games of the book, in the place of the ones it has.
    local function play_sicilians()
        local session = plugin.session
        for _, game in ipairs(session:games()) do
            session:deleteGame(game.id)
        end
        for _, line in ipairs(SICILIANS) do
            plugin.ui:handleEvent(Event:new("GotoViewRel", line.pages))
            session:reset()
            t:check("the moves of " .. line.name .. " are played", session:loadMoves(line.moves))
            plugin.window:refresh(layout:dirtyRect())
            session:renameGame(session:games()[1].id, line.name)
        end
    end
    step(function()
        plugin:toggle()
        tap_buttons(t, plugin, "more", "size")
        resize_fully("bigger", 1)
        for _ = 1, README_SHRINK_STEPS do
            tap_buttons(t, plugin, "smaller")
        end
        tap_buttons(t, plugin, "back")
        local w, h = layout:windowSize()
        move_window(math.floor((layout.screen_w - w) / 2), math.floor((layout.screen_h - h) / 2))
    end)
    step(function()
        tap_squares(t, plugin, unpack(RUY_LOPEZ))
    end)
    step(function()
        t:shot("game")
        tap_squares(t, plugin, "e4")
    end)
    step(function()
        t:shot("play")
        tap_squares(t, plugin, "e4")
        tap_buttons(t, plugin, "more", "edit")
    end)
    step(function()
        t:shot("editor")
        tap_buttons(t, plugin, "back", "more", "size")
        resize_fully("smaller", -1)
        tap_buttons(t, plugin, "back")
        move_window(layout.screen_w, layout.screen_h)
    end)
    step(function()
        t:shot("reading")
        tap_buttons(t, plugin, "minimize")
    end)
    step(function()
        t:shot("minimized")
        t:tapRect(layout:rects().window)
    end)
    step(function()
        tap_buttons(t, plugin, "more", "split", "backward")
        play_moves(t, plugin, VARIATION)
        tap_buttons(t, plugin, "fork")
    end)
    step(function()
        t:shot("split")
        set_dark(plugin, true)
    end)
    step(function()
        t:shot("dark")
        tap_buttons(t, plugin, "float")
        play_sicilians()
        tap_buttons(t, plugin, "more", "games")
    end)
    step(function()
        t:shot("games")
        t:tapRect(top_widget().list:rects().close)
        set_dark(plugin, false)
        plugin:toggle()
    end)
    return steps
end

return readme
