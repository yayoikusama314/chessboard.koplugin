-- The games of a book (H12): model/library.lua, and what model/session.lua does with it.
local Games = require("games")
local Game = require("chess/game")
local Helper = require("helper")
local Library = require("model/library")
local Rules = require("chess/rules")
local Session = require("model/session")
local eq, test = Helper.eq, Helper.test

local ENDING = "8/8/8/4k3/8/4K3/4P3/8 b - - 0 1"
local ENDING_LINK = "https://lichess.org/analysis/standard/8/8/8/4k3/8/4K3/4P3/8_b_-_-_0_1"
local BLANK = { start = Rules.START_FEN, moves = {}, cursor = 0 }

-- A field of each game of a list, in order; a missing one as false.
local function each(list, field)
    local values = {}
    for i, game in ipairs(list) do
        values[i] = game[field] or false
    end
    return values
end

-- A library with a game of some moves started at each place, the last one on the board.
local function library_of(...)
    local library = Library.new()
    for _, place in ipairs({ ... }) do
        library:leave()
        library:start(Games.of(nil, "e2e4"):serialize(), false, place)
    end
    return library
end

local function new_session()
    return Session.new(assert(Game.new()))
end

-- Plays moves in coordinate notation by tapping their squares, and notes the place after them, as
-- the window does after every change.
local function play(session, place, ...)
    for _, uci in ipairs({ ... }) do
        session:tapSquare(Rules.squareFromName(uci:sub(1, 2)))
        session:tapSquare(Rules.squareFromName(uci:sub(3, 4)))
        session:notePlace(function() return place end)
    end
end

-- A session with 1. e4 e5 started at page 10 and, on the board, 1. d4 at page 20.
local function two_games()
    local session = new_session()
    play(session, 10, "e2e4", "e7e5")
    session:reset()
    play(session, 20, "d2d4")
    return session
end

-- The library alone -------------------------------------------------------------------------------

test("a game started goes first in the list, the one on the board", function()
    local library = library_of(10, 20)
    eq(library:hasCurrent(), true)
    eq(library:list(), { { id = 2, place = 20, count = 1, current = true },
        { id = 1, place = 10, count = 1, current = false } })
    library:leave()
    eq(library:hasCurrent(), false)
    eq(each(library:list(), "current"), { false, false })
end)

test("keeping the game on the board takes it as it is now, and lists it if it was not", function()
    local library = library_of(10)
    library:keep(Games.of(nil, "e2e4", "e7e5", "g1f3"):serialize(), true)
    eq(each(library:list(), "count"), { 3 })
    local _, flipped = library:open(1)
    eq(flipped, true)
    library:leave()
    library:keep(Games.of(ENDING):serialize(), false)
    eq(each(library:list(), "count"), { 0, 3 })
end)

test("a blank game is not kept, and one left blank goes; a named one stays", function()
    eq(Library.isBlank(BLANK), true)
    eq(Library.isBlank(Games.of(ENDING):serialize()), false)
    local library = Library.new()
    library:keep(BLANK, false)
    eq(library:list(), {})
    library = library_of(10)
    library:keep(BLANK, false)
    eq(library:list(), {})
    eq(library:hasCurrent(), false)
    library = library_of(10)
    library:rename(1, "Mine")
    library:keep(BLANK, false)
    eq(each(library:list(), "name"), { "Mine" })
end)

test("opening a game puts it on the board and first", function()
    local library = library_of(10, 20, 30)
    local game, flipped = library:open(1)
    eq({ #game:line().moves, flipped }, { 1, false })
    eq(each(library:list(), "place"), { 10, 30, 20 })
    eq(each(library:list(), "current"), { true, false, false })
end)

test("a game that cannot be read is not opened, and nothing changes", function()
    local library = library_of(10)
    library:leave()
    library:start({ start = Rules.START_FEN, moves = { "e2e5" }, cursor = 0 }, false, 20)
    library:open(1)
    eq({ library:open(2) }, { nil, "The game cannot be read." })
    eq(each(library:list(), "current"), { true, false })
    eq(library:opening(2, 4).moves, {})
end)

test("a name is trimmed, and an empty one takes the name away", function()
    local library = library_of(10)
    eq(library:rename(1, "  Petroff  "), true)
    eq(library:rename(1, "Petroff"), false)
    eq(each(library:list(), "name"), { "Petroff" })
    eq(library:rename(1, "  "), true)
    eq(each(library:list(), "name"), { false })
end)

test("removing a game says whether it was the one on the board", function()
    local library = library_of(10, 20)
    eq(library:remove(1), false)
    eq(library:remove(2), true)
    eq(library:hasCurrent(), false)
    eq(library:list(), {})
    eq(pcall(library.remove, library, 2), false)
end)

test("the moves of a game are counted with those of its variations", function()
    local library, game = Library.new(), Games.notes(true)
    library:start(game:serialize(), false, 10)
    eq(library:list()[1].count, game:size())
end)

test("the opening of a game: its first moves, whether there are more, and the side to move",
    function()
        local library = Library.new()
        library:start(Games.of(nil, "e2e4", "e7e5", "g1f3"):serialize(), false, 10)
        local opening = library:opening(1, 2)
        eq({ #opening.moves, opening.numbered, opening.turn, opening.more }, { 2, true, "w", true })
        eq(opening.moves[2].san.text, "e5")
        eq(library:opening(1, 3).more, false)
        library:leave()
        library:start(Games.of(ENDING):serialize(), false, 10)
        eq(library:opening(2, 3), { moves = {}, numbered = false, turn = "b", more = false })
    end)

test("a library saved is read back, its names, places and the one on the board", function()
    local library = library_of(10, "xpointer", 30)
    library:rename(2, "Mine")
    library:open(2)
    local data = library:serialize()
    eq(data.current, 1)
    local again, current = Library.deserialize(data)
    eq(current, 2)
    eq(again:hasCurrent(), false)
    again:open(current)
    eq(again:serialize(), data)
    eq(each(again:list(), "place"), { "xpointer", 30, 10 })
end)

test("by page, the games of the same one go as they were started, also once saved", function()
    local library, pages = library_of("c", "a", "b", "a", nil), { a = 5, b = 7, c = 12 }
    local function by_page(listed)
        return each(Library.inOrder(listed:list(), Library.BY_PAGE,
            function(place) return pages[place] end), "id")
    end
    eq(each(Library.inOrder(library:list(), Library.RECENT), "id"), { 4, 3, 2, 1 })
    eq(by_page(library), { 2, 4, 3, 1 })
    library:open(2)
    library:open(4)
    eq(by_page(library), { 2, 4, 3, 1 })
    local again = Library.deserialize(library:serialize())
    eq(by_page(again), { 2, 4, 3, 1 })
    again:start(Games.of(nil, "d2d4"):serialize(), false)
    eq(by_page(again), { 2, 4, 3, 1, 5 })
end)

test("a game saved with no id, or with that of another, gets one after the others", function()
    local game = Games.of(nil, "e2e4"):serialize()
    local library, current = Library.deserialize({ current = 1,
        games = { { game = game }, { id = 7, game = game }, { id = 7, game = game },
            { id = 1.5, game = game } } })
    eq(each(library:list(), "id"), { 8, 7, 9, 10 })
    eq(current, 8)
end)

test("what is not understood of a library saved is left out", function()
    local good = { game = Games.of(nil, "e2e4"):serialize(), place = 5, name = 3 }
    local library, current = Library.deserialize({ current = 4,
        games = { "x", { game = 1 }, { game = { start = "x" } }, good } })
    eq(library:list(), { { id = 1, place = 5, count = 1, current = false } })
    eq(current, 1)
    eq(Library.deserialize({}):list(), {})
    eq(Library.deserialize({ games = "x" }):list(), {})
end)

test("the order of the list is one of the two there are, the last game first until chosen",
    function()
        local session = new_session()
        eq(session:gamesOrder(), Library.RECENT)
        eq({ session:setGamesOrder("name"), session:setGamesOrder(nil) }, { false, false })
        eq(session:setGamesOrder(Library.BY_PAGE), true)
        eq(session:setGamesOrder(Library.BY_PAGE), false)
        eq(session:gamesOrder(), Library.BY_PAGE)
    end)

-- The session -------------------------------------------------------------------------------------

test("H12 C1: a game is listed from its first move, with the place it was started at", function()
    local session = new_session()
    local asked = 0
    local function place() asked = asked + 1; return 10 end
    session:notePlace(place)
    eq({ asked, #session:games() }, { 0, 0 })
    play(session, 10, "e2e4", "e7e5")
    session:notePlace(place)
    eq(asked, 0)
    eq(session:games(), { { id = 1, place = 10, count = 2, current = true } })
end)

test("H12 C5, C7: a new game leaves the one on the board in the list", function()
    local list = two_games():games()
    eq(each(list, "place"), { 20, 10 })
    eq(each(list, "count"), { 1, 2 })
    eq(each(list, "current"), { true, false })
end)

test("H12 C7: so do a link loaded and a position set up", function()
    local session = new_session()
    play(session, 10, "e2e4")
    eq(session:loadLink(ENDING_LINK), true)
    session:notePlace(function() return 20 end)
    session:startEdit()
    session:chooseEraser()
    session:tapSquare(Rules.squareFromName("e2"))
    session:choosePiece("r")
    session:tapSquare(Rules.squareFromName("a1"))
    eq(session:saveEdit(), true)
    session:notePlace(function() return 30 end)
    eq(each(session:games(), "place"), { 30, 20, 10 })
end)

test("H12 C4: a game opened is as it was left: position, variations and side", function()
    local session = new_session()
    play(session, 10, "e2e4", "e7e5")
    session:navigate("back")
    play(session, 10, "c7c5")
    session:navigate("back")
    session:flip()
    local before = session.game:serialize()
    session:reset()
    session:flip()
    play(session, 20, "d2d4")
    eq(session:openGame(1), true)
    eq(session.game:serialize(), before)
    eq(session:flipped(), true)
    eq(session:chips(), nil)
    eq(each(session:games(), "place"), { 10, 20 })
    eq(session:openGame(2), true)
    eq(session:flipped(), false)
end)

test("opening a game drops an edit, a selection and a pending promotion", function()
    local session = two_games()
    session:tapSquare(Rules.squareFromName("d7"))
    session:startEdit()
    eq(session:openGame(1), true)
    eq(session:isEditing(), false)
    eq(session:view().squares[Rules.squareFromName("d7")].marks, {})
end)

test("a game that cannot be read leaves the board as it was", function()
    local session = new_session()
    session:restore({ games = { { game = { start = "x", moves = {} } } } })
    play(session, 10, "e2e4")
    eq({ session:openGame(1) }, { nil, "The game cannot be read." })
    eq(session.game:size(), 1)
end)

test("H12 C6: deleting the game on the board clears it; another one leaves it", function()
    local session = two_games()
    eq(session:deleteGame(1), false)
    eq(session.game:size(), 1)
    session:flip()
    eq(session:deleteGame(2), true)
    eq({ session.game:size(), session:flipped(), #session:games() }, { 0, true, 0 })
end)

test("H12 C6: a game is renamed, and deleting it asks with how many moves go", function()
    local session = two_games()
    eq(session:renameGame(1, "Petroff"), true)
    eq(each(session:games(), "name"), { false, "Petroff" })
    eq(Session.deletingGame(0), "Delete the game \"%1\"?")
    eq(Session.deletingGame(1), "Delete the game \"%1\" (%2 move)?")
    eq(Session.deletingGame(2), "Delete the game \"%1\" (%2 moves)?")
end)

test("the session gives how a game starts", function()
    eq(#two_games():opening(1, 8).moves, 2)
end)
