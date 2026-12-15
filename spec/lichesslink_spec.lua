-- E07: the position a link to lichess carries (model/lichesslink.lua), loaded by the session.
local Games = require("games")
local Helper = require("helper")
local LichessLink = require("model/lichesslink")
local Rules = require("chess/rules")
local Session = require("model/session")
local eq, test = Helper.eq, Helper.test

local fen = LichessLink.fen

-- A diagram's link in Nunn's Chess Endings, Volume 2, and its position.
local NUNN = "https://lichess.org/analysis/8/1K6/7p/8/6k1/8/4R3/8_w_-_-_0_1"
local NUNN_FEN = "8/1K6/7p/8/6k1/8/4R3/8 w - - 0 1"
local BLACK_TO_MOVE = "https://lichess.org/analysis/8/3R4/2B2p2/8/3k4/4p3/5r2/1K6_b_-_-_0_1"

test("LichessLink: the analysis board's link of a diagram gives its position", function()
    eq(fen(NUNN), NUNN_FEN)
    eq(fen(BLACK_TO_MOVE), "8/3R4/2B2p2/8/3k4/4p3/5r2/1K6 b - - 0 1")
end)

test("LichessLink: the pages and ways of writing it that lichess takes", function()
    for _, url in ipairs({
        "https://lichess.org/analysis/standard/8/1K6/7p/8/6k1/8/4R3/8_w_-_-_0_1",
        "https://lichess.org/editor/8/1K6/7p/8/6k1/8/4R3/8_w_-_-_0_1",
        "http://lichess.org/analysis/8/1K6/7p/8/6k1/8/4R3/8_w_-_-_0_1",
        "https://www.lichess.org/analysis/8/1K6/7p/8/6k1/8/4R3/8_w_-_-_0_1",
        "https://lichess.org/analysis/8/1K6/7p/8/6k1/8/4R3/8%20w%20-%20-%200%201",
        "https://lichess.org/analysis/8/1K6/7p/8/6k1/8/4R3/8+w+-+-+0+1",
        "https://lichess.org/analysis/8/1K6/7p/8/6k1/8/4R3/8_w_-_-_0_1?color=black",
        "https://lichess.org/analysis/8/1K6/7p/8/6k1/8/4R3/8_w_-_-_0_1#3",
    }) do
        eq(fen(url), NUNN_FEN, url)
    end
end)

test("LichessLink: a FEN with fewer fields is White to move, with no castling", function()
    eq(fen("https://lichess.org/analysis/8/1K6/7p/8/6k1/8/4R3/8"), NUNN_FEN)
    eq(fen("https://lichess.org/editor/8/1K6/7p/8/6k1/8/4R3/8_b"),
        "8/1K6/7p/8/6k1/8/4R3/8 b - - 0 1")
    eq(fen("https://lichess.org/analysis/" .. Rules.START_FEN:gsub(" ", "_")), Rules.START_FEN)
end)

test("LichessLink: other links carry no position", function()
    for _, url in ipairs({
        "https://lichess.org/abcd1234",
        "https://lichess.org/analysis",
        "https://lichess.org/analysis/",
        "https://lichess.org/analysis/pgn/1.e4_e5",
        "https://lichess.org/study/abcd1234",
        "https://example.org/analysis/8/1K6/7p/8/6k1/8/4R3/8_w_-_-_0_1",
        "https://notlichess.org/analysis/8/1K6/7p/8/6k1/8/4R3/8_w_-_-_0_1",
        "http://gambitbooks.com",
        "",
    }) do
        eq(fen(url), nil, url)
    end
    eq(fen(nil), nil)
end)

test("LichessLink: a position that is not one to play from is no position", function()
    eq(fen("https://lichess.org/analysis/8/8/8/8/8/8/8/8_w_-_-_0_1"), nil)
    eq(fen("https://lichess.org/analysis/8/1K6/7p/8/6k1/8/4R3/8_x_-_-_0_1"), nil)
    eq(fen("https://lichess.org/analysis/9/1K6/7p/8/6k1/8/4R3/8_w_-_-_0_1"), nil)
end)

-- The session

local function session_of(game)
    return Session.new(game or Games.of())
end

test("Session: a link's position is told without a session", function()
    eq(Session.linkedFen(NUNN), NUNN_FEN)
    eq(Session.linkedFen("http://gambitbooks.com"), nil)
end)

test("Session: loading a link starts a new game from its position, seen from the side to move",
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

test("Session: a link with no position loads nothing and says why", function()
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
