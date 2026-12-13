-- The self-test scenario pgn (see selftest/runner.lua): the moves of a line selected in the book
-- are played on the board (E06). It sets up the position the line starts from, selects the line
-- with a finger held and dragged, and taps the button the selection's dialog shows. The book is
-- Nunn's Chess Endings, Volume 2 (EPUB, section 8.3, Novikov - Yakovenko).
local Geom = require("ui/geometry")
local Helpers = require("selftest/helpers")
local I18n = require("i18n")
local UIManager = require("ui/uimanager")
local time = require("ui/time")

local answer_dialog = Helpers.answerDialog
local dialog_button = Helpers.dialogButton
local load_position = Helpers.loadPosition
local new_steps = Helpers.newSteps
local top_widget = Helpers.topWidget

local function point(p)
    return Geom:new{ x = math.floor(p.x), y = math.floor(p.y), w = 0, h = 0 }
end

-- A text of the book is found, the book is taken to it, and its words' boxes on the screen are
-- given once it shows.
local function text_boxes(ui, text)
    local found = ui.document:findAllText(text, false, 0, 1, false)
    local line = found and found[1]
    if not line then
        return nil
    end
    ui.rolling:onGotoXPointer(line.start)
    return function()
        return ui.document:getScreenBoxesFromPositions(line.start, line["end"], true)
    end
end

-- The position the line starts from, the line, the moves it is made of, and what is said when it
-- is selected again, after them: its first move is Black's, and White is to move. prose: a text
-- of the same page with no moves.
local CASE = {
    prose = "Again the material is divided",
    fen = "8/8/8/8/6R1/5rpK/5k2/8 b - - 0 4",
    line = "4…Re3 5 Rg8 Rd3 6 Rg7 Rf3 7 Rg4! Rf8 8 Rf4+ Rxf4 ½-½",
    moves = { "f3e3", "g4g8", "e3d3", "g8g7", "d3f3", "g7g4", "f3f8", "g4f4", "f8f4" },
    refused = "The line starts with a move by Black, and White is to move: nothing was loaded.",
}

-- A finger held at the start of the first box and dragged to the end of the last one. The reader
-- takes hold_pan at a limited rate, by the time of each gesture: one at the self-test's time 0
-- would be dropped, so it carries the time now.
local function select_boxes(t, boxes)
    local first, last = boxes[1], boxes[#boxes]
    local from = { x = first.x + 1, y = first.y + first.h / 2 }
    local to = { x = last.x + last.w - 1, y = last.y + last.h / 2 }
    t:touch(from)
    t:gesture({ ges = "hold", pos = point(from) })
    t:gesture({ ges = "hold_pan", time = time.now(), start_pos = point(from), pos = point(to) })
    t:lift(from, to, "hold")
end

-- Two steps: the line is selected, and the button of the selection's dialog is tapped, after a
-- shot of the dialog.
local function play_selection(t, step, boxes, shot)
    step(function()
        select_boxes(t, boxes())
    end)
    step(function()
        t:shot(shot)
        t:check("the selection's dialog shows the button",
            dialog_button("Play on the board") ~= nil)
        answer_dialog(t, "Play on the board")
    end)
end

local function pgn(t, plugin)
    local ui, session = plugin.ui, plugin.session
    local steps, step = new_steps(plugin)
    local boxes, prose
    step(function()
        load_position(plugin, CASE.fen)
        boxes = text_boxes(ui, CASE.line)
        t:check("the line is in the book", boxes ~= nil, CASE.line)
        prose = text_boxes(ui, CASE.prose)
    end)
    step(function()
        select_boxes(t, prose())
    end)
    step(function()
        t:shot("prose")
        t:check("a text with no moves shows its dialog with no button",
            top_widget() ~= ui and dialog_button("Play on the board") == nil)
        ui.highlight:onClose()
        boxes = text_boxes(ui, CASE.line)
    end)
    play_selection(t, step, function() return boxes() end, "selected")
    step(function()
        t:shot("loaded")
        local data = session.game:line()
        t:check("the moves are played from the position shown, which is the one after them",
            plugin.layout:isOpen() and data.cursor == #CASE.moves
            and table.concat(data.moves, " ") == table.concat(CASE.moves, " "),
            table.concat(data.moves, " "))
        plugin:toggle()
    end)
    play_selection(t, step, function() return boxes() end, "selected_again")
    step(function()
        t:shot("refused")
        local data = session.game:line()
        t:check("played again they cannot be: it says why and plays none",
            top_widget().text == I18n.t(CASE.refused)
            and data.cursor == #CASE.moves and #data.moves == #CASE.moves, top_widget().text)
        UIManager:close(top_widget())
    end)
    return steps
end

return pgn
