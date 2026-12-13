-- E06: the moves of a line selected in a book, read to play them on the board
-- (model/movetext.lua), and played by the session.
local Games = require("games")
local Helper = require("helper")
local Movetext = require("model/movetext")
local Rules = require("chess/rules")
local Session = require("model/session")
local eq, test = Helper.eq, Helper.test

local START = assert(Rules.fromFen(Rules.START_FEN))

-- The moves of a text as read, without their numbers.
local function sans(text)
    local list = {}
    for i, read in ipairs(Movetext.read(text)) do
        list[i] = read.san
    end
    return list
end

-- The moves of a text, as UCI, from a position; or nil and the first that cannot be played, as
-- the book writes it.
local function ucis(position, text)
    local moves, refused = Movetext.moves(position, Movetext.read(text))
    if not moves then
        return nil, Movetext.name(refused)
    end
    local list = {}
    for _, move in ipairs(moves) do
        list[#list + 1] = Rules.moveToUci(move)
    end
    return table.concat(list, " ")
end

test("move numbers, with or without periods, and ellipses are left out", function()
    eq(sans("12.Nf3 Nc6 13.Bb5"), { "Nf3", "Nc6", "Bb5" })
    eq(sans("12...Nc6"), { "Nc6" })
    eq(sans("12…Nc6 13 Bb5"), { "Nc6", "Bb5" })
    eq(sans("11 ... Nh5! 12 Bg3?!"), { "Nh5", "Bg3" })
end)

test("variations, comments and the numbers of a list are left out", function()
    eq(sans("1…g6? (losing a vital tempo; 2…Ra2 3 a5) 2 a4 Rg2"), { "g6", "a4", "Rg2" })
    eq(sans("1) 2 Kb4 Rc4+ 3 Kxb5"), { "Kb4", "Rc4", "Kxb5" })
    eq(sans("12.f4 Nc6= [12...Nb6+–] 13.Kb1? {a mistake} Nxd4"),
        { "f4", "Nc6", "Kb1", "Nxd4" })
end)

test("figurines, castling with zeros, promotions and annotations are read", function()
    eq(sans("1.♘f3 ♞c6 2.0-0 exd1=Q+ 3.e8Q"), { "Nf3", "Nc6", "O-O", "exd1=Q", "e8=Q" })
    eq(sans("Ne4. The important"), { "Ne4" })
    eq(sans("White wins"), {})
end)

test("the moves read are played one after the other from a position", function()
    eq(ucis(START, "1.e4 e5 2.Nf3 Nc6 3.Bb5"), "e2e4 e7e5 g1f3 b8c6 f1b5")
end)

test("none is played when one cannot be, and that one is given", function()
    eq({ ucis(START, "1.e4 e5 2.Ke3 Nc6") }, { nil, "2.Ke3" })
    eq({ ucis(START, "e5") }, { nil, "e5" })
end)

test("a move without its piece letter, a figurine drawn as a picture, is read when one fits", function()
    eq(ucis(START, "1.e4 e5 2.f3 c6 3.c4"), "e2e4 e7e5 f2f3 c7c6 c2c4")
    eq(ucis(START, "1.e4 e5 2.c3 c6 3.b3"), "e2e4 e7e5 c2c3 c7c6 b2b3")
    eq(ucis(START, "1.e4 e5 2.c3 c6 3.b5"), "e2e4 e7e5 c2c3 c7c6 f1b5")
    eq({ ucis(START, "1.e4 e5 2.e2") }, { nil, "2.e2" })   -- the bishop, the queen and the king
end)

test("E06 C6: a move that fits more than one, with or without its piece letter, is not guessed",
    function()
        local knights = assert(Rules.fromFen("4k3/8/8/8/8/8/8/1N2KN2 w - - 0 1"))
        eq({ ucis(knights, "Nd2") }, { nil, "Nd2" })
        eq({ ucis(knights, "d2") }, { nil, "d2" })
        -- After 1.e4 e5 2.Nf3 Nc6 3.d3 d6, both the knight and the bishop go to g5: g5 is not
        -- read, but a pawn move that fits is, even if a piece fits too.
        local both = assert(Rules.fromFen(
            "r1bqkbnr/ppp2ppp/2np4/4p3/4P3/3P1N2/PPP2PPP/RNBQKB1R w KQkq - 0 4"))
        eq({ ucis(both, "g5") }, { nil, "g5" })
        eq(ucis(START, "c3"), "c2c3")
end)

-- A session on a game of moves in UCI from the start.
local function session_of(...)
    return Session.new(Games.of(nil, ...))
end

-- The current line of a session's game, as UCI, and the moves to the position shown.
local function line_of(session)
    local data = session.game:line()
    return table.concat(data.moves, " "), data.cursor
end

test("the moves selected are played from the position shown, as by hand", function()
    local session = session_of("e2e4", "e7e5")
    eq(session:loadMoves("2.Nf3 Nc6 3.Bb5"), 3)
    eq({ line_of(session) }, { "e2e4 e7e5 g1f3 b8c6 f1b5", 5 })
    eq(session:loadMoves("a6 4.Ba4"), 2)
    eq({ line_of(session) }, { "e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4", 7 })
end)

test("moves that differ from those after the position shown start a variation", function()
    local session = Session.new(Games.back(Games.of(nil, "e2e4", "e7e5", "g1f3", "b8c6"), 2))
    eq(session:loadMoves("2.Bc4 Nf6"), 2)
    eq({ line_of(session) }, { "e2e4 e7e5 f1c4 g8f6", 4 })
    eq(session.game:size(), 6)
end)

test("a text with a move that cannot be played plays none, and says which", function()
    local session = session_of("e2e4")
    eq({ session:loadMoves("1...e5 2.Ke3 Nc6") }, { nil,
        "%1 cannot be played on the board: nothing was loaded.", "2.Ke3" })
    eq({ session:loadMoves("White is better") }, { nil, "The text selected has no moves." })
    eq({ line_of(session) }, { "e2e4", 1 })
end)

test("E06 C3: each move read has its number and side, when the text tells them", function()
    local reads = Movetext.read("4…Re3 5 Rg8 Rd3")
    eq(reads[1], { san = "Re3", number = 4, color = "b" })
    eq(reads[2], { san = "Rg8", number = 5, color = "w" })
    eq(reads[3], { san = "Rd3", number = 5, color = "b" })
    eq(Movetext.read("…Nc6 Nf3")[2], { san = "Nf3", color = "w" })
    eq(Movetext.read("Nf3 Nc6")[2], { san = "Nc6" })
    eq(Movetext.read("12 ... Nc6")[1], { san = "Nc6", number = 12, color = "b" })
end)

test("E06 C3: a move is named as the book writes it, with its number", function()
    eq(Movetext.name({ san = "Re3", number = 4, color = "b" }), "4…Re3")
    eq(Movetext.name({ san = "Rg8", number = 5, color = "w" }), "5.Rg8")
    eq(Movetext.name({ san = "Nc6", color = "b" }), "…Nc6")
    eq(Movetext.name({ san = "Nf3" }), "Nf3")
end)

test("E06 C7: the number of an item of a list with a letter is not a variation", function()
    eq(sans("2a) 3 Kb4 Rc4"), { "Kb4", "Rc4" })
end)

test("E06 C1: a text has moves to play, or not", function()
    eq(Session.hasMoves("12.Nf3 Nc6"), true)
    eq(Session.hasMoves("White is better"), false)
end)

test("E06 C4: the side of the first move is checked, not its number", function()
    local session = session_of("e2e4")
    eq({ session:loadMoves("12.Nf3") }, { nil,
        "The line starts with a move by White, and Black is to move: nothing was loaded." })
    eq({ line_of(session) }, { "e2e4", 1 })
    eq(session:loadMoves("12...e5 13.Nf3"), 2)
    eq(session:loadMoves("Nc6"), 1)
    eq({ session:loadMoves("…Nf6") }, { nil,
        "The line starts with a move by Black, and White is to move: nothing was loaded." })
    eq({ line_of(session) }, { "e2e4 e7e5 g1f3 b8c6", 4 })
end)
