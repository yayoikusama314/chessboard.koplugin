-- Reads the moves of a line of a book, selected by the reader, to play them on the board.
--
-- Books write moves in many ways: "12.Nf3", "12 Nf3", "12...Nc6", "12…Nc6", "12 ... Nc6",
-- "12. . . Nc6", "12.–Nc6"; the pieces as letters, as Unicode figurines or as pictures, which leave
-- no letter in the text; with annotations and evaluations after them, variations between
-- parentheses or brackets, and comments that name other moves in between.
local Rules = require("chess/rules")

local Movetext = {}

-- What a book prints for something else, as it is read: the figurines as the letter of their piece
-- (a pawn has none); the spaces that do not break a line, and quotes, as plain spaces; what has no
-- width as nothing; every dash as "-", the long one, which sets a comment apart, on its own; and
-- the Cyrillic letters that look like those of a square, which some books have among the others.
local READ_AS = {
    ["♔"] = "K", ["♕"] = "Q", ["♖"] = "R", ["♗"] = "B", ["♘"] = "N", ["♙"] = "",
    ["♚"] = "K", ["♛"] = "Q", ["♜"] = "R", ["♝"] = "B", ["♞"] = "N", ["♟"] = "",
    ["\194\160"] = " ", ["\226\128\175"] = " ", ["\226\129\159"] = " ", ["\227\128\128"] = " ",
    ["\194\173"] = "", ["\226\128\139"] = "", ["\226\128\140"] = "", ["\226\128\141"] = "",
    ["\226\129\160"] = "", ["\239\187\191"] = "", ["\239\184\142"] = "", ["\239\184\143"] = "",
    ["‐"] = "-", ["‑"] = "-", ["‒"] = "-", ["–"] = "-", ["—"] = " - ", ["−"] = "-",
    ["‘"] = " ", ["’"] = " ", ["‚"] = " ", ["“"] = " ", ["”"] = " ", ["„"] = " ", ["«"] = " ",
    ["»"] = " ", ["…"] = "...", ["×"] = "x",
    ["а"] = "a", ["с"] = "c", ["е"] = "e", ["х"] = "x",
}
-- The spaces of other widths, from the en quad to the hair space.
for last = 128, 138 do
    READ_AS["\226\128" .. string.char(last)] = " "
end

local UTF8_CHAR = "[\194-\244][\128-\191]+"

local ELLIPSIS = "…"

local OPENING = { ["("] = true, ["["] = true, ["{"] = true }

-- The letters a figurine drawn as a picture may have stood for.
local PIECE_LETTERS = { "N", "B", "R", "Q", "K" }

-- The text with one way to write each thing: plain characters, castling with letters O, captures
-- with x, promotions with =, a piece next to its square, and ellipses as "..." apart.
local function normalized(text)
    -- The long dash of "0—0" and "Ng1—f3" sets nothing apart.
    text = text:gsub("0—", "0-"):gsub("O—", "O-"):gsub("([a-h][1-8])—([a-h][1-8])", "%1-%2")
    text = " " .. text:gsub(UTF8_CHAR, READ_AS):gsub("[\"']", " ")
    text = text:gsub("%f[%w]0%-0%-0", "O-O-O"):gsub("%f[%w]0%-0", "O-O")
    text = text:gsub("([%s%.][KQRBN])%s+(x?[a-h][1-8])", "%1%2")
    text = text:gsub("%f[%w]([KQRBNa-h][a-h]?[1-8]?):([a-h][1-8])", "%1x%2")
    text = text:gsub("%f[%w]([a-h]):([a-h])%f[%W]", "%1x%2")
    text = text:gsub("([a-h][18])%(([QRBN])%)", "%1=%2"):gsub("([a-h][18])/([QRBN])", "%1=%2")
    -- A dash after the number stands for White's move, as an ellipsis does: "12.-Nc6".
    text = text:gsub("%f[%w](%d+)%.?%s*%-+%s*%f[KQRBNOa-h]", "%1...")
    return (text:gsub("%.[%s%.]*%.", " ... "))
end

-- A pawn's capture written with its files alone, "cxd".
local SHORT_CAPTURE = "%f[%w][a-h]x[a-h]%f[%W]"

-- Whether a text has any move.
local function has_moves(text)
    return (text:match("[a-h][1-8]") or text:match("O%-O") or text:match(SHORT_CAPTURE)) ~= nil
end

-- What a label of an item of a list is, before its parenthesis: "1)", "2a)", "1a12)", "b)".
local LABELS = { "%s%d+%a?%d*$", "%s%l$" }

-- A text without the label of an item of a list at its end; nil when it ends with none.
local function without_label(text)
    for _, label in ipairs(LABELS) do
        local at = text:find(label)
        if at then
            return text:sub(1, at)
        end
    end
end

-- The text without what lies between parentheses, brackets or braces, the variations and the
-- comments, nor the labels of the items of a list. A selection made inside a variation ends where
-- the variation does.
local function outside_brackets(text)
    local kept, depth, from = "", 0, 1
    for at, bracket in text:gmatch("()([%(%)%[%]{}])") do
        if depth == 0 then
            kept = kept .. text:sub(from, at - 1) .. " "
        end
        if OPENING[bracket] then
            depth = depth + 1
        elseif depth > 0 then
            depth = depth - 1
        else
            local unlabelled = without_label(kept:sub(1, -2))
            if not unlabelled and has_moves(kept) then
                return kept
            end
            kept = unlabelled or kept
        end
        from = at + 1
    end
    return depth == 0 and kept .. text:sub(from) or kept
end

-- The line of a selection: what is outside brackets; or, when all its moves are inside, as when a
-- whole variation is selected, what is inside the first of them.
local function main_line(text)
    local line = outside_brackets(text)
    while not has_moves(line) do
        local opening = text:find("[%(%[{]")
        if not opening then
            break
        end
        text = text:sub(opening + 1)
        line = outside_brackets(text)
    end
    return line
end

-- How a move is written: from one square to another, and short, with a letter for the piece, if
-- any, or two, as in some languages.
local MOVE_FORMS = { "^%u?%l?[a-h][1-8]%-[a-h][1-8]", "^%u?[a-h]?[1-8]?x?[a-h][1-8]",
    "^%u%l[a-h]?[1-8]?x?[a-h][1-8]" }

-- The move a word starts with, in the usual notation without checks nor annotations, a dash
-- between the squares of a long one kept ("Ng1-f3"); nil when it starts with none. A move with a
-- letter that is not of an English piece ("Cc3") is one too, which names no legal move: left out,
-- those after it would be played in its place.
local function san_of(word)
    local castling = word:match("^O%-O%-O") or word:match("^O%-O")
    if castling then
        return castling
    end
    local san
    for _, form in ipairs(MOVE_FORMS) do
        san = san or word:match(form)
    end
    san = san or word:match("^" .. SHORT_CAPTURE)
    if not san then
        return nil
    end
    local rest = word:sub(#san + 1)
    -- The squares of "the f5-pawn" and of a plan such as "f7-f5-f4".
    if rest:match("^%-%w") then
        return nil
    end
    san = san:gsub("^P", "")
    local promotion = san:match("^[a-h].*[18]$") and rest:match("^=?([QRBN])")
        or san:match("^[a-h]x[a-h]$") and rest:match("^=([QRBN])")
    return san .. (promotion and ("=" .. promotion) or "")
end

-- The other side.
local OTHER = { w = "b", b = "w" }

-- Which move of the game a move is: one more for each move by either side.
local function ply_of(number, color)
    return 2 * number + (color == "b" and 1 or 0)
end

-- What old books write after a move that gives check, discovered or not, or takes en passant: no
-- prose.
local AFTER_MOVE = { ch = true, dis = true, ep = true }

-- The capture "cd" stands for, "cxd", when a word is one; nil when it is not. Some are words too
-- ("de", "ed"): only for one right after a number or another move.
local function bare_capture(word)
    local from, to = word:match("^([a-h])([a-h])%f[%W]")
    return from and math.abs(from:byte() - to:byte()) == 1 and from .. "x" .. to or nil
end

-- The moves of a text, whatever line they are of, each { san, number, color, after_words,
-- is_other }: number and color as marked right before the move, nil when they are not; after_words,
-- whether there is prose between the move before and it; is_other, whether its last word is "or".
local function marked_moves(text)
    local moves, number, color, last_word = {}, nil, nil, nil
    for word in text:gsub("%f[%w](%d+)%.*", " %1 "):gmatch("[^%s,;:]+") do
        local san = san_of(word)
        if not san and not last_word and (number or color or #moves > 0) then
            san = bare_capture(word)
        end
        if word:match("^%d+$") then
            number, color = tonumber(word), "w"
        elseif word == "..." then
            color = "b"
        elseif san then
            moves[#moves + 1] = { san = san, number = number, color = color,
                after_words = last_word ~= nil, is_other = last_word == "or" }
            number, color, last_word = nil, nil, nil
        elseif word:match("%a%a") and not AFTER_MOVE[word:match("%a+")] then
            -- A number before a word is not of a move: "with 3 pawns for the piece".
            number, color, last_word = nil, nil, word
        end
    end
    return moves
end

-- Whether a move follows the last one of the line, whose next one is next_ply (nil until a move has
-- its number). ply: its own, when it has its number. aside: the comment being read, if any.
-- A number that leaves moves out with no words before it is taken as misprinted.
local function follows(move, ply, next_ply, aside)
    if not next_ply then
        return true
    elseif not ply then
        return not aside and not move.after_words
            and (move.color == nil or move.color == (next_ply % 2 == 1 and "b" or "w"))
    elseif ply == next_ply then
        return move.after_words or not aside or aside.next_ply ~= ply
    end
    return ply > next_ply and not aside and not move.after_words
end

-- Where a line has a move that came after words, not its first one, as another move with the same
-- number does: either can be of a comment. nil when it has none.
local function doubtful(line, move, ply)
    if not ply or move.is_other then
        return nil
    end
    for i = 2, #line do
        if line[i].ply == ply and line[i].after_words then
            return i
        end
    end
end

-- The moves of the line among those of a text, as the comments name others: once one has its
-- number, after some words only the move with the number that follows goes on with the line, and
-- one with another number starts an aside ("but 10...Ne4 11 Be2 was better"), up to the move with
-- the number that follows after words again. When two moves could go on with it, the line ends
-- before them: it is not guessed.
local function line_moves(marked)
    local line, next_ply, aside = {}, nil, nil
    for _, move in ipairs(marked) do
        local ply = move.number and ply_of(move.number, move.color)
        local doubt = doubtful(line, move, ply)
        if doubt then
            return { unpack(line, 1, doubt - 1) }
        elseif follows(move, ply, next_ply, aside) then
            aside = nil
            move.ply = next_ply or ply
            next_ply = move.ply and move.ply + 1
            line[#line + 1] = move
        else
            local before = aside and aside.next_ply
            aside = { next_ply = ply and ply + 1 or before and before + 1 }
        end
    end
    return line
end

-- The moves of a text: { { san = "Nf3", number = 12, color = "w" }, ... }, each in the usual
-- notation without checks nor annotations, with its number and side when the text tells them: a
-- number marks White's move, and an ellipsis Black's; the moves after a marked one take turns.
-- Words that are not moves are left out, and so are the moves a comment names (see line_moves).
function Movetext.read(text)
    local moves, number, color = {}, nil, nil
    for i, move in ipairs(line_moves(marked_moves(main_line(normalized(text))))) do
        number, color = move.number or number, move.color or color
        moves[i] = { san = move.san, number = number, color = color }
        if color == "b" and number then
            number = number + 1
        end
        color = OTHER[color]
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

-- The legal capture of a pawn from a file on another, "cxd" or "cxd=Q"; nil when there is none or
-- more than one.
local function short_capture(position, from, to, promotion)
    local found
    for _, move in ipairs(Rules.legalMoves(position)) do
        if Rules.pieceAt(position, move.from):lower() == "p"
            and Rules.fileOf(move.from) == from:byte() - ("a"):byte() + 1
            and Rules.fileOf(move.to) == to:byte() - ("a"):byte() + 1
            and move.promotion == promotion then
            if found then
                return nil
            end
            found = move
        end
    end
    return found
end

-- The legal move a move of a book names, or nil, also when it fits more than one. Without a piece
-- letter and when no pawn move fits, the one piece whose letter makes it legal: a figurine drawn
-- as a picture leaves no letter.
function Movetext.parse(position, san)
    local from, to, promotion = san:match("^([a-h])x([a-h])=?([QRBN]?)$")
    if from then
        return short_capture(position, from, to, promotion ~= "" and promotion:lower() or nil)
    end
    if not san:match("^O") then
        san = san:gsub("%-", "")
    end
    local move, err = Rules.parseSan(position, san)
    if move or err == "ambiguous" or san:match("^%u") then
        return move
    end
    return piece_move(position, san)
end

-- The legal moves the moves read name (see read), one after the other from a position; nil and
-- the first move read that names none, when one does not, or is not of the side to move there.
function Movetext.moves(position, reads)
    local moves = {}
    for _, read in ipairs(reads) do
        local fits = not read.color or read.color == Rules.turn(position)
        local move = fits and Movetext.parse(position, read.san)
        if not move then
            return nil, read
        end
        moves[#moves + 1] = move
        position = assert(Rules.apply(position, move))
    end
    return moves
end

return Movetext
