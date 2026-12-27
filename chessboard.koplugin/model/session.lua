-- What the reader does with the board and what has to be drawn for it: selecting a piece, moving
-- it with a second tap, and the marks that go with that.
local Editor = require("model/editor")
local Export = require("model/export")
local Game = require("chess/game")
local Library = require("model/library")
local LichessLink = require("model/lichesslink")
local Movetext = require("model/movetext")
local Rules = require("chess/rules")
local Scoresheet = require("model/scoresheet")

local Session = {}
Session.__index = Session

-- sheet: the moves of the game as the window shows them (model/scoresheet.lua). library: the games
-- of the book (model/library.lua), none yet. games_order: the one they are listed in.
function Session.new(game)
    return setmetatable({ game = game, sheet = Scoresheet.new(game), library = Library.new(),
        games_order = Library.RECENT, is_flipped = false, is_dark = false }, Session)
end

-- Draws the window dark (true) or light (false). Returns whether it changed.
function Session:setDark(dark)
    local changed = dark ~= self.is_dark
    self.is_dark = dark
    return changed
end

function Session:isDark()
    return self.is_dark
end

function Session:flip()
    self.is_flipped = not self.is_flipped
end

function Session:flipped()
    return self.is_flipped
end

local function select(self, sq, moves)
    self.selected, self.moves = sq, moves
end

local function clear_selection(self)
    select(self, nil, nil)
end

-- A piece letter ("k", "q", ...) in a color.
local function colored(letter, color)
    return color == "w" and letter:upper() or letter:lower()
end

-- The legal moves of the piece on a square, when it is one of the side to move and has any.
local function movable(position, sq)
    local piece = Rules.pieceAt(position, sq)
    if not piece or Rules.colorOf(piece) ~= Rules.turn(position) then
        return nil
    end
    local moves = Rules.legalMovesFrom(position, sq)
    return #moves > 0 and moves or nil
end

-- The selected piece's move to a square, if it has one. A promotion has one move per piece; the
-- first stands for them all.
local function move_to(self, sq)
    for _, move in ipairs(self.moves or {}) do
        if move.to == sq then
            return move
        end
    end
end

-- What tapSquare and choosePromotion answer.
local function answer(changed, played, needs_promotion)
    return { changed = changed, played = played, needs_promotion = needs_promotion or false }
end

-- Drops the selected piece and the promotion waiting for its piece, if any.
local function forget_choice(self)
    clear_selection(self)
    self.pending = nil
end

-- After the position shown changed: drops the selection and a pending promotion, and shows the
-- chips of a fork or not, by how it was reached (see Scoresheet:moved).
local function moved(self, shows_chips)
    forget_choice(self)
    self.sheet:moved(shows_chips)
end

-- Whether Black is at the bottom while playing: an edit turns the board only until it ends.
local function plays_flipped(self)
    if self.editor then
        return self.flipped_before_edit
    end
    return self.is_flipped
end

-- Keeps the game on the board in the library as it is now.
local function keep_game(self)
    self.library:keep(self.game:serialize(), plays_flipped(self))
end

-- Starts a new game from a FEN (the usual start when nil), valid: no selection, no chips. The one
-- on the board stays in the library.
local function start_game(self, fen)
    keep_game(self)
    self.library:leave()
    assert(self.game:reset(fen))
    moved(self, false)
    self.sheet:started()
end

local function play(self, move)
    assert(self.game:play(move))
    moved(self, true)
    return answer(true, move)
end

-- The pieces a pawn can become, in the order lichess offers them.
local PROMOTION_PIECES = { "q", "n", "r", "b" }

-- A promotion waiting for its piece: the move, and the pieces to choose from in a column of
-- squares, from the one the pawn goes to towards the middle of the board.
local function pending_promotion(move, color)
    local file, rank = Rules.fileOf(move.to), Rules.rankOf(move.to)
    local toward_middle = rank == 8 and -1 or 1
    local choices = {}
    for i, letter in ipairs(PROMOTION_PIECES) do
        choices[i] = { square = Rules.square(file, rank + (i - 1) * toward_middle),
            piece = colored(letter, color) }
    end
    return { from = move.from, to = move.to, choices = choices }
end

-- The piece of the promotion offered on a square, if any.
local function choice_on(pending, sq)
    for _, choice in ipairs(pending.choices) do
        if choice.square == sq then
            return choice.piece:lower()
        end
    end
end

-- Editing the start position (see model/editor.lua). The color button chooses at once the color
-- of the pieces to put and the side to move, so the editor's turn is that color.

function Session:isEditing()
    return self.editor ~= nil
end

-- Starts editing from the position shown; the game is left as it is until editing ends. The board
-- shows White at the bottom while editing, and turns back to how it was when editing ends.
function Session:startEdit()
    forget_choice(self)
    self.editor = Editor.new(self.game:position())
    self.flipped_before_edit = self.is_flipped
    self.is_flipped = false
    return true
end

-- The trash of the editor: puts the usual start position, and on it, empties the board.
-- Returns whether it changed.
function Session:clearBoard()
    local editor = self.editor
    if editor:isStart() then
        return editor:clear()
    end
    return editor:setStart()
end

-- Switches the color of the pieces to put, which is also the side to move.
function Session:toggleColor()
    local editor = self.editor
    local color = editor:turn() == "w" and "b" or "w"
    editor:setTurn(color)
    local piece = editor:tool()
    if piece and piece ~= Editor.ERASER then
        editor:setTool(colored(piece, color))
    end
    return true
end

-- Chooses the eraser, to empty squares. Returns whether it changed.
function Session:chooseEraser()
    return self.editor:setTool(Editor.ERASER)
end

-- Chooses the piece to put: "k", "q", "r", "b", "n" or "p". Returns whether it changed.
function Session:choosePiece(letter)
    return self.editor:setTool(colored(letter, self.editor:turn()))
end

-- The buttons of the editor's tools, by id, and what each one chooses: a piece or the eraser.
local TOOL_BUTTONS = {
    king = "k", queen = "q", rook = "r", bishop = "b", knight = "n", pawn = "p",
    erase = Editor.ERASER,
}

-- The ids of the buttons that choose a tool of the editor.
function Session.toolButtons()
    local ids = {}
    for id in pairs(TOOL_BUTTONS) do
        ids[#ids + 1] = id
    end
    table.sort(ids)
    return ids
end

-- Chooses the tool of a button of the editor, by its id. Returns whether it changed.
function Session:chooseTool(id)
    local tool = TOOL_BUTTONS[id]
    if tool == Editor.ERASER then
        return self:chooseEraser()
    end
    return self:choosePiece(tool)
end

-- The piece each piece button of the editor shows: always White's, whatever the color chosen,
-- which the color button alone shows; and the tool buttons not chosen while another one is, so
-- that the chosen one stands out, in either color.
local function tools_view(editor)
    local pieces, unchosen, chosen = {}, {}, editor:tool()
    for id, tool in pairs(TOOL_BUTTONS) do
        local put = tool == Editor.ERASER and tool or colored(tool, editor:turn())
        pieces[id] = put ~= Editor.ERASER and colored(tool, "w") or nil
        unchosen[id] = (chosen ~= nil and put ~= chosen) or nil
    end
    return pieces, unchosen
end

-- Ends editing, if there was an edit going: the board turns back as it was. Returns the editor
-- that was going, or nil.
local function end_edit(self)
    local editor = self.editor
    if editor then
        self.editor = nil
        self.is_flipped = self.flipped_before_edit
    end
    return editor
end

-- Whether editing can end with the position set up: unchanged, or changed into a valid one.
local function can_save(editor)
    return not editor:isChanged() or editor:result() ~= nil
end

-- Ends editing with the position set up: when it was changed, the game starts from it; unchanged,
-- the game and its line stay as they were. False, and editing goes on, when it was changed into an
-- invalid position, or when there was nothing being edited.
function Session:saveEdit()
    local editor = self.editor
    if not editor or not can_save(editor) then
        return false
    end
    end_edit(self)
    if editor:isChanged() then
        start_game(self, Rules.toFen(assert(editor:result())))
    end
    return true
end

-- The question to ask before back drops an edit, as deletion words its own: text, the i18n key.
-- Nil when there is nothing to drop: no edit going, or the position as it was when it started.
function Session:discarding()
    if not self.editor or not self.editor:isChanged() then
        return nil
    end
    return { text = "Discard the position set up?" }
end

-- Ends editing and drops what was set up: the game and its line stay as they were. False when
-- there was nothing being edited.
function Session:discardEdit()
    return end_edit(self) ~= nil
end

-- A tap on a square of the board. It selects a piece of the side to move, plays the selected
-- one to a legal target, or clears the selection. A move that promotes waits for the piece:
-- meanwhile a tap on a piece offered completes it, and a tap anywhere else cancels it.
function Session:tapSquare(sq)
    if self.editor then
        return answer(self.editor:tapSquare(sq))
    end
    if self.pending then
        local letter = choice_on(self.pending, sq)
        if letter then
            return self:choosePromotion(letter)
        end
        return answer(self:cancelPromotion())
    end
    local move = move_to(self, sq)
    if move and move.promotion then
        clear_selection(self)
        self.pending = pending_promotion(move, Rules.turn(self.game:position()))
        return answer(true, nil, true)
    elseif move then
        return play(self, move)
    end
    local moves = sq ~= self.selected and movable(self.game:position(), sq)
    if moves then
        select(self, sq, moves)
        return answer(true)
    elseif self.selected then
        clear_selection(self)
        return answer(true)
    end
    return answer(false)
end

-- Completes a pending promotion with a piece: "q", "r", "b" or "n".
function Session:choosePromotion(letter)
    local pending = self.pending
    if not pending then
        return answer(false)
    end
    return play(self, { from = pending.from, to = pending.to, promotion = letter })
end

-- Drops a pending promotion: the pawn stays where it was and no move is played. Returns whether
-- there was one.
function Session:cancelPromotion()
    if not self.pending then
        return false
    end
    self.pending = nil
    return true
end

function Session:isPromoting()
    return self.pending ~= nil
end

-- Ends what was left going: an edit of the start position, dropped (see discardEdit), and a
-- promotion waiting for its piece. Returns whether either was going.
function Session:interrupt()
    local edited = self:discardEdit()
    local promoting = self:cancelPromotion()
    return edited or promoting
end

-- Whether the game on the board is the usual start with no moves.
local function is_blank(self)
    return self.game:size() == 0 and self.game:startFen() == Rules.START_FEN
end

-- Starts a new game from the usual start position, dropping the selection and a pending promotion;
-- the one on the board stays in the library. Returns whether anything changed: not when the board
-- has the usual start position, no moves and nothing chosen.
function Session:reset()
    if is_blank(self) and not self.selected and not self.pending then
        return false
    end
    start_game(self)
    return true
end

-- The games of the book --------------------------------------------------------------------------

-- Puts the game on the board in the library as soon as there is something in it to keep, with the
-- place of the book where it was started: what place_of, only called then, gives. Called after
-- every change.
function Session:notePlace(place_of)
    if not self.library:hasCurrent() and not is_blank(self) then
        self.library:start(self.game:serialize(), plays_flipped(self), place_of())
    end
end

-- The games of the book, the one on the board as it is now (see Library:list).
function Session:games()
    keep_game(self)
    return self.library:list()
end

-- Lists the games in an order, Library.RECENT or Library.BY_PAGE; another value changes nothing.
-- Returns whether it changed.
function Session:setGamesOrder(order)
    if order ~= Library.RECENT and order ~= Library.BY_PAGE or order == self.games_order then
        return false
    end
    self.games_order = order
    return true
end

function Session:gamesOrder()
    return self.games_order
end

-- How a game of the book starts (see Library:opening).
function Session:opening(id, count)
    return self.library:opening(id, count)
end

-- Puts a game of the library on the board: a game, seen from a side.
local function show_game(self, game, flipped)
    self.game, self.sheet = game, Scoresheet.new(game)
    self.is_flipped = flipped
    moved(self, false)
end

-- Puts a game of the book on the board as it was left; the one there stays in the library. True;
-- or nil and the i18n key of why it cannot be read, and nothing changes.
function Session:openGame(id)
    self:interrupt()
    keep_game(self)
    local game, flipped = self.library:open(id)
    if not game then
        return nil, flipped
    end
    show_game(self, game, flipped)
    return true
end

-- Names a game of the book (see Library:rename). Returns whether it changed.
function Session:renameGame(id, name)
    return self.library:rename(id, name)
end

-- The question to ask before deleting a game of the book with count moves: the i18n key, with %1
-- for the name of the game and %2 for count.
function Session.deletingGame(count)
    if count == 0 then
        return "Delete the game \"%1\"?"
    end
    return count == 1 and "Delete the game \"%1\" (%2 move)?"
        or "Delete the game \"%1\" (%2 moves)?"
end

-- Deletes a game of the book. When it is the one on the board, the board goes to the usual start
-- position. Returns whether the board changed.
function Session:deleteGame(id)
    if not self.library:remove(id) then
        return false
    end
    self:interrupt()
    show_game(self, assert(Game.new()), self.is_flipped)
    return true
end

-- A plain table to save with the book: its games (see Library:serialize) and whether the board is
-- seen from Black's side. An edit going on is not in it.
function Session:serialize()
    keep_game(self)
    local data = self.library:serialize()
    data.flipped = plays_flipped(self)
    return data
end

-- Takes up, on a new session, a table of Session:serialize: the game that was on the board is
-- there again, when it can be read.
function Session:restore(data)
    local library, current = Library.deserialize(data)
    self.library = library
    self.is_flipped = data.flipped == true
    if current then
        self:openGame(current)
    end
end

-- Whether a link of the book carries to lichess a position or a game to load (see
-- model/lichesslink.lua).
function Session.hasPosition(url)
    return LichessLink.read(url) ~= nil
end

-- Starts a new game from what a link to lichess carries, as saving an edit does: its position, or
-- its moves played from their start, the position shown the link's, and the board seen as lichess
-- shows it. True; or nil and the i18n key of why, when the link carries neither.
function Session:loadLink(url)
    local linked = LichessLink.read(url)
    if not linked then
        return nil, "The link has no position to load."
    end
    self:interrupt()
    start_game(self, linked.start)
    for _, move in ipairs(linked.moves) do
        assert(self.game:play(move))
    end
    for _ = linked.shown + 1, #linked.moves do
        self.game:back()
    end
    moved(self, false)
    self.is_flipped = linked.color == "b"
    return true
end

-- The link that opens the game on the lichess analysis board, at the current position; nil and
-- why when it is longer than max characters (see Export.lichessUrl).
function Session:lichessUrl(max)
    return Export.lichessUrl(self.game, max)
end

-- The game's step for each way to go along the line, and whether the chips of a fork reached by
-- it show.
local STEPS = {
    back = { "back", false },
    forward = { "forward", true },
    start = { "toStart", false },
    ["end"] = { "toEnd", true },
    fork = { "backToFork", true },
}

-- Goes along the line: "back", "forward" (along the current line, past forks), "start", "end"
-- (of the current line) or "fork" (back to the last position with more than one continuation;
-- see game:backToFork). It drops the selection and a pending promotion. Returns whether the
-- position changed; at the end it goes towards, nothing changes. On a fork whose chips are
-- hidden, "fork" only shows them, and returns true.
function Session:navigate(direction)
    local step = assert(STEPS[direction], "no such direction")
    if direction == "fork" and self.sheet:hidesChips() then
        self.sheet:showChips()
        return true
    end
    if not self.game[step[1]](self.game) then
        return false
    end
    moved(self, step[2])
    return true
end

-- The chips of the position shown when it is a fork (see Scoresheet:chips); nil while editing.
function Session:chips()
    if self.editor then
        return nil
    end
    return self.sheet:chips()
end

-- A tap on a chip, by its number among the continuations: it enters that one, which becomes the
-- current line, and drops the selection. While a promotion waits for its piece it only cancels it,
-- as a tap on a button does. Returns whether anything changed.
function Session:chooseContinuation(index)
    if self.pending then
        return self:cancelPromotion()
    end
    if not self.game:enter(index) then
        return false
    end
    moved(self, true)
    return true
end

-- How many moves of the variation to delete the question names, before an ellipsis when it has
-- more.
local DELETION_MOVES = 3
local ELLIPSIS = "…"

-- What to ask before deleting the variation the position shown is in, as plain texts to
-- translate: text, the question with %1 for the variation and %2 for how many moves it has, in
-- the singular or the plural by count; moves, its first moves in plain text as the PGN of lichess
-- writes them ("3. g3 fxg3 4. hxg3…", see Export.movetext); and count, how many moves deleting it
-- deletes, those of the variations inside it included (see game:variation). Nil on the main line.
function Session:deletion()
    local variation = self.game:variation(DELETION_MOVES)
    if not variation then
        return nil
    end
    local count = variation.size
    local moves = Export.movetext(variation.moves)
    return {
        text = count == 1 and "Delete the variation %1 (%2 move)?"
            or "Delete the variation %1 (%2 moves)?",
        moves = count > #variation.moves and moves .. ELLIPSIS or moves,
        count = count,
    }
end

-- Deletes the variation the position shown is in (see game:deleteVariation), and drops the
-- selection. Returns whether there was one.
function Session:deleteVariation()
    if not self.game:deleteVariation() then
        return false
    end
    moved(self, true)
    return true
end

-- Takes back the move that led to the position shown, when it is the last of its line (see
-- game:takeBack), and drops the selection. Returns whether it did.
function Session:takeBack()
    if not self.game:takeBack() then
        return false
    end
    moved(self, false)
    return true
end

-- Why the moves of a text selected cannot be played, as i18n keys: the side its first move is
-- marked as when the other one is to move.
local WRONG_SIDE = {
    w = "The line starts with a move by White, and Black is to move: nothing was loaded.",
    b = "The line starts with a move by Black, and White is to move: nothing was loaded.",
}

-- Whether a text selected in a book has any move to play (see model/movetext.lua).
function Session.hasMoves(text)
    return #Movetext.read(text) > 0
end

-- Plays the moves of a text selected in a book (see model/movetext.lua) from the position shown,
-- as if they were played on the board one by one: the position shown is the one after the last.
-- Moves that differ from the line start a variation. All or none: the number of moves played; or
-- nil, the i18n key of why none was, and the move that cannot be played as the book writes it
-- (Movetext.name), if it was that; then an edit going on stays, which playing them ends. The side
-- of the first move is checked, when the text marks it; its number is not.
function Session:loadMoves(text)
    local reads = Movetext.read(text)
    if #reads == 0 then
        return nil, "The text selected has no moves."
    end
    local position = self.game:position()
    local side = reads[1].color
    if side and side ~= Rules.turn(position) then
        return nil, WRONG_SIDE[side]
    end
    local moves, refused = Movetext.moves(position, reads)
    if not moves then
        return nil, "%1 cannot be played on the board: nothing was loaded.", Movetext.name(refused)
    end
    self:interrupt()
    for _, move in ipairs(moves) do
        assert(self.game:play(move))
    end
    moved(self, true)
    return #moves
end

-- a1 is dark.
local function is_light(sq)
    return (Rules.fileOf(sq) + Rules.rankOf(sq)) % 2 == 1
end

local function mark(squares, sq, name)
    squares[sq].marks[name] = true
end

local function mark_selection(squares, position, selected, moves)
    if not selected then
        return
    end
    mark(squares, selected, "selected")
    for _, move in ipairs(moves) do
        mark(squares, move.to, Rules.isCapture(position, move) and "capture" or "target")
    end
end

local function mark_check(squares, position)
    if Rules.isCheck(position) then
        mark(squares, Rules.kingSquare(position, Rules.turn(position)), "check")
    end
end

local function promotion_view(pending, position)
    if pending then
        return { square = Rules.squareName(pending.to), color = Rules.turn(position),
            choices = pending.choices }
    end
end

-- Each square of a position with its piece, whether it is a light one and no marks yet.
local function squares_of(position)
    local squares = {}
    for sq = 1, 64 do
        squares[sq] = { piece = Rules.pieceAt(position, sq), marks = {}, light = is_light(sq) }
    end
    return squares
end

-- While editing: the pieces put so far, the chosen color as the side to move, no marks and no
-- moves.
local function edit_view(self)
    local editor = self.editor
    local piece = editor:tool()
    local tool_pieces, unchosen = tools_view(editor)
    return {
        squares = squares_of(editor:position()),
        turn = editor:turn(),
        status = "ongoing",
        flipped = self.is_flipped,
        dark = self.is_dark,
        edit = { color = editor:turn(), piece = piece and piece:lower() },
        notation = { moves = {}, current = 0, numbered = false },
        buttons = { save = can_save(editor) },
        tool_pieces = tool_pieces,
        unchosen = unchosen,
    }
end

-- Settles the lines of moves a room of the moves shows after a change (see
-- Scoresheet:settleLines); none while editing. Called when something changed, before the window
-- is painted; returns the lines.
function Session:settleLines(width_of, room)
    if self.editor then
        return {}
    end
    return self.sheet:settleLines(width_of, room)
end

-- The lines of moves the room of the moves shows (see Scoresheet:notationLines); none while
-- editing. It changes nothing, to be called while painting.
function Session:notationLines(width_of, room)
    if self.editor then
        return {}
    end
    return self.sheet:notationLines(width_of, room)
end

-- What there is to draw: each square with its piece, its marks and whether it is a light one,
-- whose turn it is, how the game stands, its last move and the ones before it, the chips of a fork
-- (see chips), and which buttons can be used: "fork" shows the hidden chips of a fork or goes back
-- to the last fork, "cut" deletes the variation the position shown is in, "undo" takes back the
-- last move of the line. While editing, see
-- edit_view: buttons.save says whether the position set up can be saved, tool_pieces has the
-- piece each piece button of the editor shows (White's, in either color), and unchosen the tool
-- buttons to draw lighter.
function Session:view()
    if self.editor then
        return edit_view(self)
    end
    local position = self.game:position()
    local last_move = self.game:lastMove()
    local squares = squares_of(position)
    mark_check(squares, position)
    mark_selection(squares, position, self.selected, self.moves)
    return {
        squares = squares,
        turn = Rules.turn(position),
        status = Rules.status(position),
        last_move = last_move,
        notation = self.sheet:notation(),
        promotion = promotion_view(self.pending, position),
        flipped = self.is_flipped,
        dark = self.is_dark,
        chips = self:chips(),
        buttons = { close = true, flip = true, reset = true,
            backward = self.game:canBack(), forward = self.game:canForward(),
            fork = self.sheet:canFork(), cut = self.game:canDeleteVariation(),
            undo = self.game:canTakeBack() },
        tool_pieces = {},
        unchosen = {},
    }
end

return Session
