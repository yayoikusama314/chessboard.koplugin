-- The position a link to lichess carries, as books link their diagrams to it (E07).
--
-- lichess opens a position given in the path of its analysis board and its editor:
-- /analysis/<fen>, /analysis/standard/<fen>, /editor/<fen>, the FEN's spaces written as "_" (or
-- "+", or percent encoded). A FEN with fewer fields is filled as lichess fills it.
local Rules = require("chess/rules")

local LichessLink = {}

-- The pages of lichess that take a position in their path, before the FEN.
local PAGES = { "analysis/standard/", "analysis/", "editor/" }

-- The fields a FEN with only its first ones is given: White to move, no castling, no en passant.
local MISSING = { "w", "-", "-" }

local function decoded(text)
    return (text:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end))
end

-- The path of a lichess link after the host, without what follows "?" or "#"; nil for another link.
local function path_of(url)
    local path = url:match("^https?://lichess%.org/([^?#]*)")
        or url:match("^https?://www%.lichess%.org/([^?#]*)")
    return path
end

-- The FEN in the path of a page that takes one; nil for any other page.
local function fen_in(path)
    for _, page in ipairs(PAGES) do
        if path:sub(1, #page) == page then
            return path:sub(#page + 1)
        end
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

-- The FEN of the position a lichess link carries, as Rules.toFen writes it; nil when the link is
-- not one of lichess with a position, or the position is not one to play from (Rules.validate).
function LichessLink.fen(url)
    local path = type(url) == "string" and path_of(url)
    local fen = path and fen_in(path)
    if not fen or fen == "" then
        return nil
    end
    fen = decoded(fen):gsub("[_+]", " ")
    local position = Rules.fromFen(filled(fen))
    if not position or not Rules.validate(position) then
        return nil
    end
    return Rules.toFen(position)
end

return LichessLink
