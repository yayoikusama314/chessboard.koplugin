-- E07: the position or game a link to lichess carries (model/lichesslink.lua), loaded by the
-- session.
local Export = require("model/export")
local Games = require("games")
local Helper = require("helper")
local LichessLink = require("model/lichesslink")
local Rules = require("chess/rules")
local Session = require("model/session")
local eq, test = Helper.eq, Helper.test

local read = LichessLink.read

-- The FEN of the start position a link carries, nil when it carries none.
local function start(url)
    local linked = read(url)
    return linked and linked.start
end

-- The moves a link carries, in coordinate notation.
local function ucis(linked)
    local list = {}
    for i, move in ipairs(linked.moves) do
        list[i] = Rules.moveToUci(move)
    end
    return list
end

-- A diagram's link in Nunn's Chess Endings, Volume 2, and its position.
local NUNN = "https://lichess.org/analysis/8/1K6/7p/8/6k1/8/4R3/8_w_-_-_0_1"
local NUNN_FEN = "8/1K6/7p/8/6k1/8/4R3/8 w - - 0 1"
local BLACK_TO_MOVE = "https://lichess.org/analysis/8/3R4/2B2p2/8/3k4/4p3/5r2/1K6_b_-_-_0_1"
-- A move's link in a PDF of chess-viewer (github.com/DavidSagan/chess-viewer): the game up to it.
local GAME = "https://lichess.org/analysis/pgn/d4_d5_Nf3_c5"

test("LichessLink: the analysis board's link of a diagram gives its position, no moves", function()
    eq(read(NUNN), { start = NUNN_FEN, moves = {}, shown = 0, color = "w" })
    eq(start(BLACK_TO_MOVE), "8/3R4/2B2p2/8/3k4/4p3/5r2/1K6 b - - 0 1")
    eq(start("https://lichess.org/analysis/r3k2r/1p2np2/p2p1b1B/3Pq2P/5R2/2P5/PP1QB3/R2K4"
        .. "_w_kq_-_0_27"), "r3k2r/1p2np2/p2p1b1B/3Pq2P/5R2/2P5/PP1QB3/R2K4 w kq - 0 27")
end)

test("LichessLink: the pages and ways of writing a position that lichess takes", function()
    for _, url in ipairs({
        "https://lichess.org/analysis/standard/8/1K6/7p/8/6k1/8/4R3/8_w_-_-_0_1",
        "https://lichess.org/editor/8/1K6/7p/8/6k1/8/4R3/8_w_-_-_0_1",
        "http://lichess.org/analysis/8/1K6/7p/8/6k1/8/4R3/8_w_-_-_0_1",
        "https://www.lichess.org/analysis/8/1K6/7p/8/6k1/8/4R3/8_w_-_-_0_1",
        "https://lichess.org/analysis/8/1K6/7p/8/6k1/8/4R3/8%20w%20-%20-%200%201",
        "https://lichess.org/analysis/8/1K6/7p/8/6k1/8/4R3/8+w+-+-+0+1",
        "https://lichess.org/analysis/8/1K6/7p/8/6k1/8/4R3/8_w_-_-_0_1?fen=x",
        "https://lichess.org/analysis/8/1K6/7p/8/6k1/8/4R3/8_w_-_-_0_1#3",
    }) do
        eq(start(url), NUNN_FEN, url)
    end
end)

test("LichessLink: a FEN with fewer fields is White to move, with no castling", function()
    eq(start("https://lichess.org/analysis/8/1K6/7p/8/6k1/8/4R3/8"), NUNN_FEN)
    eq(start("https://lichess.org/editor/8/1K6/7p/8/6k1/8/4R3/8_b"),
        "8/1K6/7p/8/6k1/8/4R3/8 b - - 0 1")
    eq(start("https://lichess.org/analysis/" .. Rules.START_FEN:gsub(" ", "_")), Rules.START_FEN)
end)

test("LichessLink: a game's link gives its moves from the usual start, all of them shown",
    function()
        local linked = read(GAME)
        eq(linked.start, Rules.START_FEN)
        eq(ucis(linked), { "d2d4", "d7d5", "g1f3", "c7c5" })
        eq(linked.shown, 4)
        eq(ucis(read("https://lichess.org/analysis/pgn/e4_e5_Nf3_Nc6_Bb5_a6_Bxc6_dxc6_O-O")),
            { "e2e4", "e7e5", "g1f3", "b8c6", "f1b5", "a7a6", "b5c6", "d7c6", "e1g1" })
    end)

test("LichessLink: a game's link as the QR code writes it, its start and position shown included",
    function()
        local game = Games.of("4k3/P7/8/8/8/8/8/4K2R w K - 0 50", "a7a8q", "e8d7", "e1g1")
        Games.back(game, 1)
        local linked = read(Export.lichessUrl(game, 2000))
        eq(linked.start, "4k3/P7/8/8/8/8/8/4K2R w K - 0 50")
        eq(ucis(linked), { "a7a8q", "e8d7", "e1g1" })
        eq(linked.shown, 2)
    end)

test("LichessLink: the ply of a game's link is kept within its moves", function()
    eq(read(GAME .. "#0").shown, 0)
    eq(read(GAME .. "#1").shown, 1)
    eq(read(GAME .. "#40").shown, 4)
    eq(read(GAME .. "#x").shown, 4)
end)

test("LichessLink: the side at the bottom: the link's color, else lichess's own", function()
    eq(read(NUNN).color, "w")
    eq(read(BLACK_TO_MOVE).color, "b")
    eq(read(NUNN .. "?color=black").color, "b")
    eq(read(BLACK_TO_MOVE .. "?color=white").color, "w")
    eq(read(GAME).color, "w")
    eq(read(GAME .. "?color=black").color, "b")
    eq(read(GAME .. "?x=1&color=black#2").color, "b")
    eq(read(GAME .. "?xcolor=black").color, "w")
end)

test("LichessLink: other links carry nothing", function()
    for _, url in ipairs({
        "https://lichess.org/abcd1234",
        "https://lichess.org/analysis",
        "https://lichess.org/analysis/",
        "https://lichess.org/analysis/pgn/",
        "https://lichess.org/study/abcd1234",
        "https://example.org/analysis/8/1K6/7p/8/6k1/8/4R3/8_w_-_-_0_1",
        "https://notlichess.org/analysis/8/1K6/7p/8/6k1/8/4R3/8_w_-_-_0_1",
        "http://gambitbooks.com",
        "",
    }) do
        eq(read(url), nil, url)
    end
    eq(read(nil), nil)
end)

test("LichessLink: a position or a game that cannot be played is none", function()
    eq(read("https://lichess.org/analysis/8/8/8/8/8/8/8/8_w_-_-_0_1"), nil)
    eq(read("https://lichess.org/analysis/8/1K6/7p/8/6k1/8/4R3/8_x_-_-_0_1"), nil)
    eq(read("https://lichess.org/analysis/9/1K6/7p/8/6k1/8/4R3/8_w_-_-_0_1"), nil)
    eq(read("https://lichess.org/analysis/pgn/d4_d5_Nf6"), nil)
    eq(read("https://lichess.org/analysis/pgn/%2A"), nil)
end)

-- The session

local function session_of(game)
    return Session.new(game or Games.of())
end

test("Session: whether a link carries something to load is told without a session", function()
    eq(Session.hasPosition(NUNN), true)
    eq(Session.hasPosition(GAME), true)
    eq(Session.hasPosition("http://gambitbooks.com"), false)
end)

test("Session: loading a position's link starts a new game from it, seen from the side to move",
    function()
        local session = session_of(Games.of(nil, "e2e4", "e7e5"))
        session:flip()
        eq(session:loadLink(NUNN), true)
        eq(session.game:serialize(), { start = NUNN_FEN, moves = {}, cursor = 0 })
        eq(session:flipped(), false)
        eq(session:loadLink(BLACK_TO_MOVE), true)
        eq(Rules.turn(session.game:position()), "b")
        eq(session:flipped(), true)
    end)

test("Session: loading a game's link plays its moves, shows its position and turns the board",
    function()
        local session = session_of()
        eq(session:loadLink(GAME .. "?color=black#2"), true)
        eq(session.game:serialize(), { start = Rules.START_FEN,
            moves = { "d2d4", "d7d5", "g1f3", "c7c5" }, cursor = 2 })
        eq(session:flipped(), true)
        eq(session:chips(), nil)
    end)

test("Session: a link with nothing to load loads nothing and says why", function()
    local session = session_of(Games.of(nil, "e2e4"))
    local before = session.game:serialize()
    eq({ session:loadLink("http://gambitbooks.com") },
        { nil, "The link has no position to load." })
    eq(session.game:serialize(), before)
end)

test("Session: loading a link ends an edit and a pending promotion", function()
    local editing = session_of()
    editing:startEdit()
    eq(editing:loadLink(NUNN), true)
    eq(editing:isEditing(), false)
    eq(editing.game:startFen(), NUNN_FEN)
    local promoting = session_of(Games.of("8/P7/8/8/8/8/8/k6K w - - 0 1"))
    promoting:tapSquare(Rules.squareFromName("a7"))
    promoting:tapSquare(Rules.squareFromName("a8"))
    eq(promoting:isPromoting(), true)
    eq(promoting:loadLink(NUNN), true)
    eq(promoting:isPromoting(), false)
end)

test("Session: the question before loading says how many moves go; none with no moves",
    function()
        eq(session_of():loading(), nil)
        eq(session_of(Games.of(nil, "e2e4")):loading(),
            { text = "Load the position? The game's %1 move is deleted.", count = 1 })
        eq(session_of(Games.of(nil, "e2e4", "e7e5")):loading(),
            { text = "Load the position? The game's %1 moves are deleted.", count = 2 })
    end)
