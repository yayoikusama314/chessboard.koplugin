-- What is kept with each book (H13): model/state.lua, Session:serialize and restore, and
-- Layout:reopen.
local Game = require("chess/game")
local Games = require("games")
local Helper = require("helper")
local Layout = require("model/layout")
local Rules = require("chess/rules")
local SIZES = require("model/sizes")
local Session = require("model/session")
local State = require("model/state")
local eq, test = Helper.eq, Helper.test

local function new_layout()
    return Layout.new{ screen_w = 632, screen_h = 840, scale = Layout.scaleFor(632, 840),
        sizes = SIZES }
end

local function session_of(game)
    local session = Session.new(game or assert(Game.new()))
    session:notePlace(function() return 10 end)
    return session
end

-- A new session with a state taken up, and how the window was.
local function applied(state)
    local session = session_of()
    local ok, window = State.apply(state, session)
    eq(ok, true)
    return session, window
end

test("H13 C1, C2: the games, the one on the board and the side at the bottom come back", function()
    local session = session_of(Games.notes(true))
    session:flip()
    local again = applied(State.of(new_layout(), session))
    eq(again.game:serialize(), session.game:serialize())
    eq(again:flipped(), true)
    eq(again:games(), session:games())
end)

test("H13 C1: how the window was: open, minimized or closed", function()
    local layout, session = new_layout(), session_of()
    local function left()
        local _, window = applied(State.of(layout, session))
        return window
    end
    eq(left(), nil)
    layout:setOpen(true)
    eq(left(), "normal")
    layout:minimize()
    eq(left(), "minimized")
end)

test("with no game on the board, the side at the bottom comes back, and the other games", function()
    local session = session_of(Games.of(nil, "e2e4"))
    session:reset()
    session:flip()
    local again = applied(State.of(new_layout(), session))
    eq({ again.game:size(), again:flipped() }, { 0, true })
    eq(#again:games(), 1)
end)

test("H13 C4: nothing saved yet leaves the start position, the window closed", function()
    local session, window = applied(nil)
    eq({ session.game:size(), #session:games(), window }, { 0, 0 })
end)

test("H13 C7: a state damaged or of another version changes nothing, with a warning", function()
    for _, state in ipairs({ "x", {}, { version = State.VERSION },
        { version = State.VERSION + 1, session = {} } }) do
        local session = session_of()
        local ok, warning = State.apply(state, session)
        eq({ ok, type(warning), #session:games() }, { nil, "string", 0 })
    end
end)

test("H13 C7: a game on the board that cannot be read leaves the start position, the rest kept",
    function()
        local state = { version = State.VERSION, session = { current = 1, flipped = false,
            games = { { game = { start = Rules.START_FEN, moves = { "e2e5" }, cursor = 0 } },
                { game = Games.of(nil, "e2e4"):serialize(), place = 4 } } } }
        local session = applied(state)
        eq({ session.game:size(), #session:games() }, { 0, 2 })
    end)

test("H13 C8: an edit going on is not saved, nor the side it turned the board to", function()
    local session = session_of(Games.of(nil, "e2e4"))
    session:flip()
    session:startEdit()
    session:clearBoard()
    local again = applied(State.of(new_layout(), session))
    eq({ again.game:size(), again:flipped(), again:isEditing() }, { 1, true, false })
    eq(session:isEditing(), true)
end)

test("a window is opened again as it was left; split, minimized is whole", function()
    local layout = new_layout()
    eq({ layout:reopen(nil), layout:reopen("other"), layout:isOpen() }, { false, false, false })
    eq({ layout:reopen("normal"), layout:isOpen(), layout:mode() }, { true, true, "normal" })
    eq({ new_layout():reopen("minimized") }, { true })
    layout = new_layout()
    layout:reopen("minimized")
    eq(layout:mode(), "minimized")
    layout = new_layout()
    layout:setSplit(true)
    layout:reopen("minimized")
    eq({ layout:isOpen(), layout:mode() }, { true, "normal" })
end)
