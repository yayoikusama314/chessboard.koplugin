-- Reads the moves of a line of a book, selected by the reader, to play them on the board.
--
-- Books write moves in many ways: "12.Nf3", "12 Nf3", "12...Nc6", "12…Nc6", "12 ... Nc6"; the
-- pieces as letters, as Unicode figurines or as pictures, which leave no letter in the text; with
-- annotations and evaluations after them, and variations between parentheses or brackets.
local Rules = require("chess/rules")

local Movetext = {}

-- The Unicode figurines, as the letter of their piece; a pawn has none.
local FIGURINES = {
    ["♔"] = "K", ["♕"] = "Q", ["♖"] = "R", ["♗"] = "B", ["♘"] = "N", ["♙"] = "",
    ["♚"] = "K", ["♛"] = "Q", ["♜"] = "R", ["♝"] = "B", ["♞"] = "N", ["♟"] = "",
}

local ELLIPSIS = "…"

local OPENING = { ["("] = true, ["["] = true, ["{"] = true }
local CLOSING = { [")"] = true, ["]"] = true, ["}"] = true }

-- The letters a figurine drawn as a picture may have stood for.
local PIECE_LETTERS = { "N", "B", "R", "Q", "K" }

-- The text without what lies between parentheses, brackets or braces: the variations and the
-- comments. A number with a parenthesis after it numbers an item of a list ("1) 2 Kb4", "2a)"),
-- and is dropped before.
local function main_line(text)
    text = (" " .. text):gsub("(%s)%d+%a?%)", "%1")
    local kept, depth = {}, 0
    for char in text:gmatch(".") do
        if OPENING[char] then
            depth = depth + 1
        elseif CLOSING[char] then
            depth = math.max(depth - 1, 0)
        end
        kept[#kept + 1] = (depth == 0 and not CLOSING[char]) and char or " "
    end
    return table.concat(kept)
end

-- The text with figurines as letters, castling with letters O, and move numbers and ellipses as
-- words of their own.
local function normalized(text)
    text = text:gsub(ELLIPSIS, "...")
    for figurine, letter in pairs(FIGURINES) do
        text = text:gsub(figurine, letter)
    end
    text = text:gsub("0%-0%-0", "O-O-O"):gsub("0%-0", "O-O"):gsub("%.%.%.", " ... ")
    return (text:gsub("%f[%w](%d+)%.*", " %1 "))
end

-- The move a word starts with, in the usual notation without checks nor annotations; nil when it
-- starts with none.
local function san_of(word)
    local castling = word:match("^O%-O%-O") or word:match("^O%-O")
    if castling then
        return castling
    end
    local san = word:match("^[KQRBN]?[a-h]?[1-8]?x?[a-h][1-8]")
    if not san then
        return nil
    end
    local promotion = word:sub(#san + 1):match("^=?([QRBN])")
    return san .. (promotion and ("=" .. promotion) or "")
end

-- The other side.
local OTHER = { w = "b", b = "w" }

-- The moves of a text: { { san = "Nf3", number = 12, color = "w" }, ... }, each in the usual
-- notation without checks nor annotations, with its number and side when the text tells them: a
-- number marks White's move, and an ellipsis Black's; the moves after a marked one take turns.
-- Words that are not moves are left out.
function Movetext.read(text)
    local moves, number, color = {}, nil, nil
    for word in normalized(main_line(text)):gmatch("[^%s,;:]+") do
        local san = san_of(word)
        if word:match("^%d+$") then
            number, color = tonumber(word), "w"
        elseif word == "..." then
            color = "b"
        elseif san then
            moves[#moves + 1] = { san = san, number = number, color = color }
            if color == "b" and number then
                number = number + 1
            end
            color = OTHER[color]
        end
    end
    return moves
end

-- A move read as the book writes it, with its number when the text gives it: "4…Re3", "5.Rg8",
-- "…Nc6" or "Nf3".
function Movetext.name(read)
    local mark = read.color == "b" and ELLIPSIS or (read.number and "." or "")
    return (read.number or "") .. mark .. read.san
end

-- The move a move without its piece letter names as a piece's: the one piece whose letter makes it
-- legal; nil when none or more than one does.
local function piece_move(position, san)
    local found
    for _, letter in ipairs(PIECE_LETTERS) do
        local move, err = Rules.parseSan(position, letter .. san)
        if err == "ambiguous" or (move and found) then
            return nil
        end
        found = found or move
    end
    return found
end

-- The legal move a move of a book names, or nil, also when it fits more than one. Without a piece
-- letter and when no pawn move fits, the one piece whose letter makes it legal: a figurine drawn
-- as a picture leaves no letter.
function Movetext.parse(position, san)
    local move, err = Rules.parseSan(position, san)
    if move or err == "ambiguous" or san:match("^[KQRBNO]") then
        return move
    end
    return piece_move(position, san)
end

-- The legal moves the moves read name (see read), one after the other from a position; nil and
-- the first move read that names none, when one does not.
function Movetext.moves(position, reads)
    local moves = {}
    for _, read in ipairs(reads) do
        local move = Movetext.parse(position, read.san)
        if not move then
            return nil, read
        end
        moves[#moves + 1] = move
        position = assert(Rules.apply(position, move))
    end
    return moves
end

return Movetext
