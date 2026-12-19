-- The games of a book: each one as it was left, with its name and the place of the book where it
-- was started, the last started or opened first, and which one is on the board. The games are kept
-- as game:serialize gives them; model/session.lua owns the library and the game being played.
local Game = require("chess/game")
local Rules = require("chess/rules")

local Library = {}
Library.__index = Library

-- entries: the games, each { id, game, flipped, place, name }. current: the one on the board, nil
-- while the game there is none to keep (see Library.isBlank).
function Library.new()
    return setmetatable({ entries = {}, current = nil, last_id = 0 }, Library)
end

-- Whether a saved game is the usual start with no moves: nothing to keep.
function Library.isBlank(game)
    return game.start == Rules.START_FEN and #game.moves == 0
end

-- The entry of an id, and its place in the list.
local function find(self, id)
    for index, entry in ipairs(self.entries) do
        if entry.id == id then
            return entry, index
        end
    end
    error("no game " .. tostring(id))
end

local function new_id(self)
    self.last_id = self.last_id + 1
    return self.last_id
end

-- Whether the game on the board is in the list yet.
function Library:hasCurrent()
    return self.current ~= nil
end

-- Puts the game on the board, not in the list yet, first in it. place: the place of the book where
-- it was started, a plain value only the interface reads.
function Library:start(game, flipped, place)
    self.current = { id = new_id(self), game = game, flipped = flipped, place = place }
    table.insert(self.entries, 1, self.current)
end

-- Keeps the game on the board as it is now, in the list if it was not. A blank one with no name
-- leaves the list: there is nothing in it to go back to.
function Library:keep(game, flipped)
    local current = self.current
    if Library.isBlank(game) and not (current and current.name) then
        if current then
            self:remove(current.id)
        end
    elseif current then
        current.game, current.flipped = game, flipped
    else
        self:start(game, flipped)
    end
end

-- The game on the board leaves it, and stays in the list as it was kept last.
function Library:leave()
    self.current = nil
end

-- Puts a game of the list on the board, first in the list. -> the game and whether it is seen from
-- Black's side | nil, the i18n key of why it cannot be read
function Library:open(id)
    local entry, index = find(self, id)
    local game = Game.deserialize(entry.game)
    if not game then
        return nil, "The game cannot be read."
    end
    table.remove(self.entries, index)
    table.insert(self.entries, 1, entry)
    self.current = entry
    return game, entry.flipped
end

-- Gives a game a name; an empty one takes it away. Returns whether it changed.
function Library:rename(id, name)
    local entry = find(self, id)
    name = name:match("^%s*(.-)%s*$")
    name = name ~= "" and name or nil
    local changed = name ~= entry.name
    entry.name = name
    return changed
end

-- Takes a game out of the list. Returns whether it was the one on the board.
function Library:remove(id)
    local entry, index = find(self, id)
    table.remove(self.entries, index)
    if entry ~= self.current then
        return false
    end
    self.current = nil
    return true
end

-- How many moves a saved line has, those of its variations included.
local function count_moves(line)
    local count = #line.moves
    for _, variation in ipairs(line.variations or {}) do
        count = count + count_moves(variation)
    end
    return count
end

-- The games, in order: { { id, name, place, count = its moves, those of every variation included,
-- current = whether it is on the board }, ... }; name and place nil when it has none.
function Library:list()
    local list = {}
    for i, entry in ipairs(self.entries) do
        list[i] = { id = entry.id, name = entry.name, place = entry.place,
            count = count_moves(entry.game), current = entry == self.current }
    end
    return list
end

-- How a game starts: { moves = the first ones of its main line, count at most, each as
-- game:lastMove gives it, numbered = whether to write move numbers (only from the usual start),
-- turn = the side to move at its start, more = whether the line goes on }; no moves when the game
-- cannot be read.
function Library:opening(id, count)
    local data = find(self, id).game
    local first = { unpack(data.moves, 1, count) }
    local game = Game.deserialize({ start = data.start, moves = first, cursor = 0 })
    return { moves = game and game:nextMoves(count) or {},
        numbered = data.start == Rules.START_FEN,
        turn = game and Rules.turn(game:position()) or "w", more = #data.moves > count }
end

-- A plain table to save: games, each { game, flipped, place, name }, and current, the number of
-- the one on the board.
function Library:serialize()
    local data = { games = {} }
    for i, entry in ipairs(self.entries) do
        data.games[i] = { game = entry.game, flipped = entry.flipped, place = entry.place,
            name = entry.name }
        if entry == self.current then
            data.current = i
        end
    end
    return data
end

-- Whether a value saved has the form of a game. Its moves are read when it is opened, as reading
-- those of every game would make a book with many slow to open.
local function is_game(game)
    return type(game) == "table" and type(game.start) == "string" and type(game.moves) == "table"
end

-- The library a table of Library:serialize stands for, none of its games on the board yet, and the
-- id of the one that was, or nil. What is not understood is left out.
function Library.deserialize(data)
    local library, current = Library.new(), nil
    for i, saved in ipairs(type(data.games) == "table" and data.games or {}) do
        if type(saved) == "table" and is_game(saved.game) then
            local entry = { id = new_id(library), game = saved.game,
                flipped = saved.flipped == true, place = saved.place,
                name = type(saved.name) == "string" and saved.name or nil }
            library.entries[#library.entries + 1] = entry
            if i == data.current then
                current = entry.id
            end
        end
    end
    return library, current
end

return Library
