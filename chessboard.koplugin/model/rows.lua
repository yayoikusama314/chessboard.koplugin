-- The rows of buttons of the window, by name: which buttons each has, floating and split, and
-- which buttons show another row instead of acting. model/layout.lua places them.
local Split = require("model/split")

local Rows = {}

-- The row shown first, and the buttons the layout itself answers to: "peek" hides the window while
-- the finger is on it, "move" is the one to drag the window by, and "back" shows the main row.
Rows.MAIN = "main"
Rows.MOVE = "move"
Rows.PEEK = "peek"
Rows.BACK = "back"
-- The button that takes the window down to a small one in the corner of the screen, and the one
-- that small window is, which brings it back.
Rows.MINIMIZE, Rows.RESTORE = "minimize", "restore"
-- The three dots that open the drawer of the split screen, and the back button they turn into,
-- which closes it.
Rows.OPEN_DRAWER, Rows.CLOSE_DRAWER = "open_drawer", "close_drawer"

-- The rows of buttons under the board, by name. Each has its buttons from the left edge and from
-- the right edge, in order. The main row shows first; a button of OPENS shows another row instead
-- of acting, and the back button of any row shows the main one again (in the editor's, dropping
-- the position set up, which "save" keeps). "fork" goes back to the last
-- fork of the line of moves, and "backward" and "forward" step along it; "undo" takes back the last
-- move of the line; "games" opens the list of the games of the book (model/gamelist.lua);
-- "minimize" leaves only a small button in the corner of the screen, which brings
-- the window back; "more" opens a row with
-- the buttons used less often, among them "cut", which deletes the variation shown, "qr", which
-- shows the game as a QR code that opens it on lichess, "settings", which opens the settings
-- screen (model/settings.lua), and "close". The spare button of a row is left out while they do
-- not all fit at their usual width, as another row has it too. A row with upper buttons puts
-- them after the left ones when they all fit there at their usual width, and the window has no
-- strip of moves while it shows; else, from the left, in the place of the strip. The editor's has
-- the eye, move and minimize where the main row has them, to see the diagram of the book that is
-- being copied. A row with above buttons is a grid of two rows, those above and the left ones under
-- them, together from the left on the same columns, and has no strip either.
local FLOATING = {
    main = { left = { Rows.PEEK, Rows.MOVE, Rows.MINIMIZE, "more" },
        right = { "forward", "backward", "fork", "undo", "games" }, spare = "games" },
    more = { above = { "games", "edit", "reset", "qr", "settings", "close" },
        left = { Rows.BACK, "flip", "cut", "split", "size" }, right = {} },
    size = { left = { Rows.BACK, "smaller", "bigger" }, right = {} },
    edit = { left = { Rows.PEEK, Rows.MOVE, Rows.MINIMIZE, Rows.BACK },
        right = { "save", "erase", "clear" },
        upper = { "color", "king", "queen", "rook", "bishop", "knight", "pawn" } },
}
local OPENS = { size = "size", edit = "edit", more = "more" }

-- The buttons of each row while split, beside the board, by priority (Split.priorityGrid), with
-- navigation, those of them that step along the line, from the left: they go at the right end of
-- the bottom row of the grid. "swap" puts the book and the board the other way round, and "float"
-- takes the window back over the page. The eye has no page under the board to show, and the
-- window is moved and sized by the divider. In the main row those that fit at a comfortable size
-- show, the rest go in a drawer behind the three dots; the editor's shows all its buttons (all).
-- Close, the last, is at the top right of the drawer, away from the others used while reading.
-- beside: the one that goes next to the navigation, whatever the grid. order: how they go in the
-- grid (see Split.arrange), by priority from the bottom, or, for the
-- editor's palette, read from the top left.
local SPLIT = {
    main = { ids = { "forward", "backward", "fork", "undo", "games", "flip", "reset", "cut",
        "float", "swap", "edit", "qr", "settings", "close" },
        navigation = { "fork", "backward", "forward" }, beside = "undo",
        order = Split.BY_PRIORITY },
    edit = { ids = { "color", "king", "queen", "rook", "bishop", "knight", "pawn", Rows.BACK,
        "clear", "erase", "save" }, navigation = {}, all = true, order = Split.READING },
}

-- Buttons that resize the board, with how many steps each takes. Each is disabled at the limit it
-- goes towards.
local RESIZES = { smaller = -1, bigger = 1 }

local function contains_id(ids, id)
    for _, each in ipairs(ids or {}) do
        if each == id then
            return true
        end
    end
    return false
end

-- A row under the board, by name: { left, right, upper, above, spare }; nil when there is none.
function Rows.floating(name)
    return FLOATING[name]
end

-- A row beside the board while split, by name: { ids, navigation, beside, all, order }; nil when
-- the row does not show split.
function Rows.split(name)
    return SPLIT[name]
end

-- How many buttons a row under the board has, the upper ones and the spare one included.
function Rows.count(name)
    local row = FLOATING[name]
    return #row.left + #row.right + #(row.upper or {}) + #(row.above or {})
end

-- How many rows of buttons a row has under the board: two with above buttons, else one.
function Rows.lines(name)
    return FLOATING[name].above and 2 or 1
end

-- Whether a button is one of the upper ones of a row (see FLOATING), wherever it goes.
function Rows.isUpper(name, id)
    return contains_id(FLOATING[name].upper, id)
end

-- The name of the row a button shows when tapped, or nil when the button acts instead.
function Rows.openedBy(id)
    return OPENS[id] or (id == Rows.BACK and Rows.MAIN or nil)
end

-- How many steps of resize a button takes, or nil for one that does not resize.
function Rows.resizeSteps(id)
    return RESIZES[id]
end

return Rows
