-- The game a link to lichess carries, as books link their diagrams and moves to it (E07).
--
-- lichess opens a position given in the path of its analysis board and its editor:
-- /analysis/<fen>, /analysis/standard/<fen>, /editor/<fen>, the FEN's spaces written as "_" (or
-- "+", or percent encoded); a FEN with fewer fields is filled as lichess fills it. It opens a game
-- given as PGN in /analysis/pgn/<pgn> (see model/export.lua), "#<ply>" the position shown. Either
-- takes "?color=black" or "?color=white" for the side at the bottom; without it, lichess shows a
-- position from the side to move and a game from White's.
local Export = require("model/export")
local Movetext = require("model/movetext")
local Rules = require("chess/rules")

local LichessLink = {}

-- The pages of lichess that take a position in their path, before the FEN.
local POSITION_PAGES = { "analysis/standard/", "analysis/", "editor/" }
local GAME_PAGE = "analysis/pgn/"

-- The fields a FEN with only its first ones is given: White to move, no castling, no en passant.
local MISSING = { "w", "-", "-" }

local COLORS = { white = "w", black = "b" }

local function decoded(text)
    return (text:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end))
end

-- What a path holds as text: "_" and "+" are spaces, then the rest percent decoded, as lichess
-- reads it.
local function text_of(path)
    return decoded(path:gsub("[_+]", " "))
end

-- The parts of a lichess link: the path after the host, the query and the fragment; nil for
-- another link.
local function parts_of(url)
    local path, rest = url:match("^https?://lichess%.org/([^?#]*)(.*)$")
    if not path then
        path, rest = url:match("^https?://www%.lichess%.org/([^?#]*)(.*)$")
    end
    if not path then
        return nil
    end
    return path, rest:match("^%?([^#]*)") or "", rest:match("#(.*)$")
end

-- What follows a page's name in a path, when it is that page's.
local function after(path, page)
    if path:sub(1, #page) == page then
        return path:sub(#page + 1)
    end
    return nil
end

-- A FEN with its missing fields filled, up to the four Rules.fromFen needs.
local function filled(fen)
    local fields = {}
    for field in fen:gmatch("%S+") do
        fields[#fields + 1] = field
    end
    for i = #fields + 1, #MISSING + 1 do
        fields[i] = MISSING[i - 1]
    end
    return table.concat(fields, " ")
end

-- A position to play from, from a FEN; nil when it is none (Rules.validate).
local function playable(fen)
    local position = Rules.fromFen(fen)
    if not position or not Rules.validate(position) then
        return nil
    end
    return position
end

-- The game a position's path carries: no moves.
local function position_game(text)
    local position = playable(filled(text))
    return position and { start = Rules.toFen(position), moves = {}, shown = 0,
        color = position.turn }
end

-- How many of count moves after start the ply of a link shows; all of them without it.
local function shown(start, count, fragment)
    local ply = fragment and tonumber(fragment:match("^%d+$"))
    if not ply then
        return count
    end
    return math.max(0, math.min(count, ply - Export.ply(start, 0)))
end

-- The game a PGN's path carries: its start position from its FEN header, the usual one without,
-- and every move of it legal.
local function pgn_game(text, fragment)
    local start = text:match('%[FEN%s+"([^"]*)"%]') or Rules.START_FEN
    local position = playable(start)
    local moves = position and Movetext.moves(position, Movetext.read(text))
    if not moves or #moves == 0 then
        return nil
    end
    start = Rules.toFen(position)
    return { start = start, moves = moves, shown = shown(start, #moves, fragment), color = "w" }
end

-- The game a link to lichess carries: { start = FEN as Rules.toFen writes it, moves = { move, ...
-- } from it, shown = how many of them lead to the position shown, color = the side at the bottom,
-- "w" or "b" }; nil when the link is not one of lichess with a position or a game, or when they
-- are not ones to play (Rules.validate, moves not legal).
function LichessLink.read(url)
    local path, query, fragment = parts_of(type(url) == "string" and url or "")
    if not path then
        return nil
    end
    local game
    local pgn = after(path, GAME_PAGE)
    if pgn then
        game = pgn ~= "" and pgn_game(text_of(pgn), fragment)
    else
        for _, page in ipairs(POSITION_PAGES) do
            local fen = after(path, page)
            if fen then
                game = fen ~= "" and position_game(text_of(fen))
                break
            end
        end
    end
    if not game then
        return nil
    end
    game.color = COLORS[("&" .. query):match("&color=(%a+)")] or game.color
    return game
end

return LichessLink
