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

test("an edit going on stays when no move is played, and ends when they are", function()
    local session = session_of("e2e4")
    session:startEdit()
    session:clearBoard()
    local edited = session:view()
    for _, text in ipairs({ "White is better", "2.Nf3", "1...Ke3" }) do
        eq(session:loadMoves(text), nil)
        eq(session:view(), edited)
    end
    eq(session:loadMoves("1...e5"), 1)
    eq(session:isEditing(), false)
    eq({ line_of(session) }, { "e2e4 e7e5", 2 })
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

-- A line that starts with Black's move, in the ways books write it.
local BLACK_STARTS = {
    "1...Nc6 2.Nf3 e5", "1…Nc6 2.Nf3 e5", "1 ... Nc6 2 Nf3 e5", "1. ... Nc6 2. Nf3 e5",
    "1..Nc6 2.Nf3 e5", "1....Nc6 2.Nf3 e5", "1. . . Nc6 2.Nf3 e5", "1.…Nc6 2.Nf3 e5",
    "1.–Nc6 2.Nf3 e5", "1.- Nc6 2.Nf3 e5", "1 – Nc6 2.Nf3 e5", "1...♞c6 2.♘f3 e5",
    "1...\194\160Nc6 2.\194\160Nf3 e5", "1...\226\128\137Nc6 2.\226\128\175Nf3 e5",
    "1...N c6 2.N f3 e5", "1...♘ c6 2.♘\nf3 e5", "1...♘\239\184\142c6 2.♘f3 e5",
    "1...\194\173Nc6 2.Nf3 e5", "“1...Nc6 2.Nf3 e5”", "‘1...’Nc6 2.Nf3 e5",
    "1...Nb8-c6 2.Ng1-f3 e7-e5", "1...Nb8–c6 2.Ng1–f3 e7–e5", "1...Nc6!?2.Nf3 e5",
    "1...Nс6 2.Nf3 е5",   -- the c and the last e are Cyrillic
    "(1...Nc6 2.Nf3 e5)", "(1...Nc6 2.Nf3 e5", "[1...Nc6 (1...d5) 2.Nf3 e5]",
    "1...Nc6 2.Nf3 e5) 1...c5 2.Nc3", "B) 1...Nc6 2.Nf3 e5", "2b1) 1...Nc6 2.Nf3 e5",
    "…Nc6 2.Nf3 e5", "Nc6 2.Nf3 e5", "1...Nc6 2.Nf3 1-0 2...e5",
}

test("a line that starts with Black's move is read however a book writes it", function()
    local position = assert(Rules.apply(START, { from = 13, to = 29 }))
    for _, text in ipairs(BLACK_STARTS) do
        eq({ text, ucis(position, text) }, { text, "b8c6 g1f3 e7e5" })
        eq({ text, Movetext.read(text)[1].color or "b" }, { text, "b" })
    end
end)

test("castling with any dash, captures with a cross or a colon, and promotions", function()
    eq(sans("12...0–0 13.O–O–O"), { "O-O", "O-O-O" })
    eq(sans("12...0‑0‑0 13.0—0"), { "O-O-O", "O-O" })
    eq(sans("12...N×c3 13.b:c3 R:e1"), { "Nxc3", "bxc3", "Rxe1" })
    eq(sans("12...e1(Q) 13.e8/N dxc1R 14.a8 = Q"), { "e1=Q", "e8=N", "dxc1=R", "a8" })
end)

test("a pawn's capture written with its files alone is read when one fits", function()
    local played = "e2e4 d7d5 e4d5 c7c6 d5c6 b7c6"
    for _, text in ipairs({ "1.e4 d5 2.exd c6 3.dxc bxc", "1.e4 d5 2.e:d! c6 3.d×c+ b:c",
        "1.e4 d5 2.ed c6 3.dc bc!?" }) do
        eq({ text, ucis(START, text) }, { text, played })
    end
    eq(ucis(assert(Rules.fromFen("4k3/8/8/8/2Pp4/8/8/4K3 b - c3 0 1")), "1...dxc e.p. 2.Kd1"),
        "d4c3 e1d1")
    eq(sans("(12...cxd)"), { "cxd" })
    eq(Session.hasMoves("12...cxd"), true)
end)

test("a pawn's capture with its files alone is refused when more than one fits, or none", function()
    local two = assert(Rules.fromFen("4k3/8/8/3p4/2P2p2/3p4/2P5/4K3 w - - 0 1"))
    eq({ ucis(two, "1.cxd") }, { nil, "1.cxd" })
    eq({ ucis(START, "1.e4 e5 2.exd") }, { nil, "2.exd" })
    local last = assert(Rules.fromFen("3r3k/2P5/8/8/8/8/8/4K3 w - - 0 1"))
    eq(ucis(last, "1.cxd=Q+"), "c7d8q")
    eq({ ucis(last, "1.cxd") }, { nil, "1.cxd" })
end)

test("the words that look like a capture without its cross are words in a text", function()
    eq(sans("12.Nf3 a book by de Groot, ed. 1965 12...Nc6"), { "Nf3", "Nc6" })
    eq(Session.hasMoves("de Groot, ed. 1965"), false)
    eq(sans("12.Nf3 ad"), { "Nf3" })
end)

test("the mark of a novelty is not a promotion", function()
    eq(sans("12.Nf4N Nf8N 13.b5N"), { "Nf4", "Nf8", "b5" })
end)

test("a move with the letter of another language is refused, not skipped", function()
    eq(sans("12...Cc3 13.bxc3 Sxe4 14.Kte2"), { "Cc3", "bxc3", "Sxe4", "Kte2" })
    local session = session_of("e2e4")
    eq({ session:loadMoves("1...Cc6 2.Cf3") }, { nil,
        "%1 cannot be played on the board: nothing was loaded.", "1…Cc6" })
    eq({ session:loadMoves("1...e5 2.Cf3 d6") }, { nil,
        "%1 cannot be played on the board: nothing was loaded.", "2.Cf3" })
end)

test("a pawn with its letter is read as without it", function()
    eq(sans("1.Pe4 ♟e5"), { "e4", "e5" })
end)

test("the square of a pawn or a piece, and a plan of several squares, are not moves", function()
    eq(sans("12.Nf3 Nc6 the d5-pawn and the b4–bishop"), { "Nf3", "Nc6" })
    eq(sans("with the idea of a2-a4-a5"), {})
end)

test("parentheses with a number at the end, and labels within a list, are told apart", function()
    eq(sans("12.Nf3 (Game 5) Nc6 13.Bb5"), { "Nf3", "Nc6", "Bb5" })
    eq(sans("2a2) 17 b4 Ke2"), { "b4", "Ke2" })
    eq(sans("1a12) 6…Rc2+ 7 Kb5"), { "Rc2", "Kb5" })
    eq(sans("a) 12 Nf3 Nc6 b) 12 Nd2 Nb6"), { "Nf3", "Nc6" })
end)

test("the moves and squares a comment names are not of the line", function()
    eq(sans("12…Nc3 wins the pawn on e4. 13 bxc3 dxc3"), { "Nc3", "bxc3", "dxc3" })
    eq(sans("12…Nc3 wins the pawn on e4."), { "Nc3" })
    eq(sans("10…a5 Good enough, but 10…♘e4 followed by …f7-f5 was preferable. 11.♗e2 axb4"),
        { "a5", "Be2", "axb4" })
    eq(sans("6.Re1 d5 The unsuccessful try 5 ... c6 6 Be3 d5 7 e5. 7.Nc3 h6"),
        { "Re1", "d5", "Nc3", "h6" })
    eq(sans("12.Nf3 with 3 pawns for the piece 12...Nc6"), { "Nf3", "Nc6" })
    eq(sans("25.Bxd4 a5 26.Rfe1. The passed pawn on g7 decides"), { "Bxd4", "a5", "Rfe1" })
    eq(sans("21.Bc3 Bf5+; or 21.Kb1 Bf5+ 22.Ka1 Qa6"), { "Bc3", "Bf5" })
    eq(sans("33.Rf4 and Ng5"), { "Rf4" })
end)

test("a comment after a long dash leaves the move before it", function()
    eq(sans("12.Nf3—an excellent move—12...Nc6"), { "Nf3", "Nc6" })
    eq(sans("12.Ng1—f3 Nc6–+"), { "Ng1-f3", "Nc6" })
end)

test("old signs after a move are no comment", function()
    eq(sans("12.Nf3 ch Kh8 13.exd6 e.p. Qd7 14.Bb5 dis ch c6"),
        { "Nf3", "Kh8", "exd6", "Qd7", "Bb5", "c6" })
end)

test("the line ends where two moves could go on with it after a comment", function()
    eq(sans("22.Bxd5 On 22.Nc3 there follows 22…Bxc3 23.Bxc3 d4. 22…exd5 23.Qxf5"), { "Bxd5" })
    eq(sans("8.Bg5 prevents 8...Ng6, but not here. 8...h6 9.Bh4"), { "Bg5" })
    eq(sans("after 39…Qd6 with two attacks: 40.Kh6 or 40.Rh4 Bg8"), { "Qd6", "Kh6" })
end)

test("a misprinted number of the right side does not matter; a move of the wrong one is refused",
    function()
        eq(sans("12 Qc6+! 13 ... Ke7 13 Qxb5"), { "Qc6", "Ke7", "Qxb5" })
        eq({ ucis(START, "1.e4 e5 3...Nc6") }, { nil, "3…Nc6" })
        eq({ ucis(START, "1.e4 2.d4") }, { nil, "2.d4" })
    end)

-- How books write the moves of a line: White's, with its number; Black's, when the line starts with
-- it; and the move itself, when not with letters.
local FIGURINE = { K = "♔", Q = "♕", R = "♖", B = "♗", N = "♘" }

local function with_figurine(san)
    return (san:gsub("^[KQRBN]", FIGURINE))
end

local STYLES = {
    { white = "%d.%s ", black = "%d...%s " },
    { white = "%d %s ", black = "%d ... %s " },
    { white = "%d. %s\n", black = "%d. ... %s\n" },
    { white = "%d.\194\160%s ", black = "%d…\194\160%s! ", write = with_figurine },
    { white = "%d.%s (a comment) ", black = "%d. . .%s ",
        write = function(san) return (san:gsub("O%-O", "0–0"):gsub("0–0%-O", "0–0–0")) end },
}

-- The text of moves in a style, first_ply the number of moves before them.
local function text_of(sans_played, first_ply, style)
    local text, write = {}, style.write or function(san) return san end
    for i, san in ipairs(sans_played) do
        local ply = first_ply + i - 1
        local number, is_white = math.floor(ply / 2) + 1, ply % 2 == 0
        if is_white or i == 1 then
            text[i] = (is_white and style.white or style.black):format(number, write(san))
        else
            text[i] = write(san) .. " "
        end
    end
    return table.concat(text)
end

-- A game of random moves: the position before each one, the moves as a book writes them, and as
-- UCI.
local function random_game(length)
    local position, positions, written, played = START, {}, {}, {}
    for i = 1, length do
        local legal = Rules.legalMoves(position)
        if #legal == 0 then
            break
        end
        local move = legal[math.random(#legal)]
        positions[i], written[i] = position, assert(Rules.sanText(position, move))
        played[i] = Rules.moveToUci(move)
        position = assert(Rules.apply(position, move))
    end
    return positions, written, played
end

test("lines of games of random moves, from either side, are read back in every style", function()
    math.randomseed(7)
    for _ = 1, 12 do
        local positions, written, played = random_game(60)
        local first = math.random(#written - 1)
        for from = first, first + 1 do   -- one starts with White's move, the other with Black's
            for _, style in ipairs(STYLES) do
                local text = text_of({ unpack(written, from) }, from - 1, style)
                eq({ text, ucis(positions[from], text) },
                    { text, table.concat(played, " ", from) })
            end
        end
    end
end)
