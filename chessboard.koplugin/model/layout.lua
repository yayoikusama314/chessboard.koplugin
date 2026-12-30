-- Geometry of the floating window: where it is, its parts, its buttons and which part a point hits.
--
-- Rectangles are plain tables { x, y, w, h } in whole pixels. Sizes come in design pixels, the
-- pixels of a reference screen of 600 by 800, and are scaled to the screen (Layout.scaleFor).
--
-- The window is either floating over the page or split: on a part of the screen of its own, with
-- the book on the other part (model/split.lua).
local Chips = require("model/chips")
local Floating = require("model/floating")
local Rect = require("model/rect")
local Rows = require("model/rows")
local Split = require("model/split")

local Layout = {}
Layout.__index = Layout

-- The reference screen of the design pixels: its short side and its long side.
local REFERENCE_SHORT, REFERENCE_LONG = 600, 800

local FILES = 8

-- How many pixels of a screen a design pixel takes: as much as the reference screen grows to fit
-- in it, by its short and long sides, so turning the screen does not change it.
function Layout.scaleFor(screen_w, screen_h)
    local short, long = math.min(screen_w, screen_h), math.max(screen_w, screen_h)
    return math.min(short / REFERENCE_SHORT, long / REFERENCE_LONG)
end

-- A size in design pixels on a screen of a scale, in whole pixels and never under one.
function Layout.px(size, scale)
    return math.max(1, math.floor(size * scale + 0.5))
end

-- A size that may be left out: 0 when it is nil or 0.
local function optional_px(size, scale)
    return (size or 0) > 0 and Layout.px(size, scale) or 0
end


-- A layout for a screen. scale: Layout.scaleFor the screen. sizes, in design pixels: row (height
-- of the button row under the board), button (width of a button), border, side (the room left at
-- both ends of a row of buttons or chips, and under the last row, while floating; 0 or nil for
-- none), margin (to the screen edge), min_square, size_step (how much the side of a square changes
-- with each step of resize),
-- gutter (the strips around the board where the coordinates go; 0 or nil to put them on the
-- squares), notation (height of the strip with the last moves, between the board and
-- the buttons; 0 or nil for none), tools (that of the strip with the upper buttons of a row, in
-- its place; a row when nil), grid_button (the side of the buttons of every row but the main one
-- while floating; a row when nil), spacing (the gap left in place of the strip when a row has
-- none, and between the board and its buttons while split; 0 or nil for none), divider (how
-- thick the divider of the split is), split_button (the biggest side of a button while split; 0
-- or nil for no limit), split_cell (the comfortable side of a button by priority while split, the
-- least before a column of them is dropped, and what the least room beside the board in landscape
-- is made of: see Split.leastRoom), split_room (the least room beside the board in portrait),
-- split_least (the least side of a button while split), chip (the
-- height of a row of the chips of a fork while split) and chip_pad (the least room on each side of
-- the text of a chip).
-- The pixels of the screen kept free at its top and its bottom edge while split: none.
local NO_EDGES = { top = 0, bottom = 0 }

function Layout.new(args)
    local self = setmetatable({}, Layout)
    local scale = args.scale
    local sizes = args.sizes
    local px = Layout.px
    self.px = {
        row = px(sizes.row, scale),
        button = px(sizes.button, scale),
        grid_button = px(sizes.grid_button or sizes.row, scale),
        border = px(sizes.border, scale),
        side = optional_px(sizes.side, scale),
        margin = px(sizes.margin, scale),
        min_square = px(sizes.min_square, scale),
        size_step = px(sizes.size_step, scale),
        gutter = optional_px(sizes.gutter, scale),
        notation = optional_px(sizes.notation, scale),
        tools = px(sizes.tools or sizes.row, scale),
        spacing = optional_px(sizes.spacing, scale),
        divider = optional_px(sizes.divider, scale),
        -- The least room beside the board while split, by the axis of the split.
        least_room = { x = optional_px(Split.leastRoom(sizes, "x"), scale),
            y = optional_px(Split.leastRoom(sizes, "y"), scale) },
        split_button = optional_px(sizes.split_button, scale),
        split_cell = optional_px(sizes.split_cell, scale),
        split_least = optional_px(sizes.split_least, scale),
        chip = optional_px(sizes.chip, scale),
        chip_pad = optional_px(sizes.chip_pad, scale),
        minimized = px(sizes.minimized or sizes.row, scale),
    }
    self.fork = { needs = {}, current = 0 }
    self.open = false
    self.row = Rows.MAIN
    self.split = false
    self.minimized = false
    self.tile = nil -- where the tile of the window minimized was dragged to; nil: in the corner
    self.footer = 0
    self.drawer = false
    self.text_first = true
    self.text_share = Split.TEXT_SHARE
    self.free_edges = NO_EDGES
    self:setScreen(args.screen_w, args.screen_h)
    return self
end

-- The biggest square size of the floating window on the screen (see Floating.maxSquare).
function Layout:maxSquare()
    return Floating.maxSquare(self.screen_w, self.screen_h, self.px)
end

-- A square size within the limits of the floating window (see Floating.fittedSquare).
function Layout:fittedSquare(size)
    return Floating.fittedSquare(size, self.screen_w, self.screen_h, self.px)
end

-- The square size the floating window opens with (see Floating.defaultSquare).
function Layout:defaultSquare()
    return Floating.defaultSquare(self.screen_w, self.screen_h, self.px)
end

-- Sets the screen size. The same size keeps the window where it is, and its size; a new one (the
-- screen turned) puts it back in the default place and size, until each orientation keeps its own
-- (H14). Split, it stays split. True when the size is new.
function Layout:setScreen(screen_w, screen_h)
    local same = screen_w == self.screen_w and screen_h == self.screen_h
    self.screen_w, self.screen_h = screen_w, screen_h
    self.tile = same and self.tile or nil
    if self.split then
        -- The floating window goes back to the default place on a turned screen.
        self.floating = same and self.floating or nil
        self.drag = same and self.drag or nil
        self.drawer = same and self.drawer
        self:fitSplit()
        return not same
    elseif same then
        self.square = self:fittedSquare(self.square)
        self:moveTo(self.x, self.y)
    else
        self.square = self:defaultSquare()
        self:placeDefault()
        self.drag = nil
    end
    return not same
end

-- Puts the floating window in its default place: centred, at the bottom.
function Layout:placeDefault()
    local w, h = self:windowSize()
    self.x, self.y = Floating.defaultPlace(w, h, self.screen_w, self.screen_h, self.px)
end

-- The window rect with its top left corner at x, y, or at the nearest place that keeps it on the
-- screen.
function Layout:fittedRect(x, y)
    local w, h = self:windowSize()
    return Floating.fitted(x, y, w, h, self.screen_w, self.screen_h, self.px.margin)
end

function Layout:moveTo(x, y)
    local rect = self:fittedRect(x, y)
    self.x, self.y = rect.x, rect.y
end

-- The side of the board with the strips of coordinates around it, as wide as the rows below it.
function Layout:framedSide()
    return Floating.framedSide(self.square, self.px)
end

-- Whether the row shown has no strip between the board and its buttons: it has two rows of them
-- (see model/rows.lua).
local function strip_less(self)
    return Rows.lines(self.row) > 1
end

-- The height of the strip between the board and the buttons: that of the upper buttons of the row
-- shown, or of the moves; or, while the row leaves it out, of the gap in its place.
function Layout:stripHeight()
    if Rows.floating(self.row).upper then
        return Floating.toolsHeight(Rows.count(self.row), self.square, self.px)
    end
    return Floating.stripHeight(strip_less(self), self.px)
end

local function concat(a, b)
    local all = { unpack(a) }
    for _, id in ipairs(b) do
        all[#all + 1] = id
    end
    return all
end

-- How many rows of buttons the row shown has under the board, and how high each one is: every row
-- but the main one has bigger buttons (see Floating.gridRow).
local function button_rows(self)
    if self.row == Rows.MAIN then
        return 1, self.px.row
    end
    local row = Rows.floating(self.row)
    local lines = { concat(row.left, row.right), row.above }
    return #lines, Floating.gridRow(self.square, self.px, lines, self.screen_h,
        self:stripHeight())
end

-- The width and the height of the floating window.
function Layout:windowSize()
    return Floating.size(self.square, self.px, self:stripHeight(), button_rows(self))
end

-- Drops the drag going on, and shows the whole window with the main row, the drawer closed.
local function back_to_main(self)
    self.drag = nil
    self.row = Rows.MAIN
    self.drawer = false
    self.minimized = false
end

-- Opening or closing the window drops the drag and shows the whole window with the main row, its
-- drawer closed.
function Layout:setOpen(open)
    self.open = open and true or false
    back_to_main(self)
end

function Layout:isOpen()
    return self.open
end

function Layout:squareSize()
    return self.square
end

-- The square size after some steps of resize (negative to shrink), within the limits.
function Layout:resizedSquare(steps)
    return self:fittedSquare(self.square + steps * self.px.size_step)
end

-- True when some steps of resize would change the size: false at the limit they go towards.
function Layout:canResize(steps)
    return self:resizedSquare(steps) ~= self.square
end

-- Grows (steps > 0) or shrinks the board by some steps, up to its limits. The top left corner
-- stays where it shows, unless the window would go off the screen. True when the size changed.
function Layout:resize(steps)
    if not self:canResize(steps) then
        return false
    end
    local shown = self:fittedRect(self.x, self.y)
    self.square = self:resizedSquare(steps)
    self:moveTo(shown.x, shown.y)
    return true
end

-- Split ----------------------------------------------------------------------------------------

function Layout:isSplit()
    return self.split
end

-- True when the book is above the board (portrait) or on its left (landscape).
function Layout:isTextFirst()
    return self.text_first
end

-- The axis the screen is split along: "y" in portrait, "x" in landscape.
function Layout:splitAxis()
    return Split.axis(self.screen_w, self.screen_h)
end

-- What the board's part keeps free at the edges of the screen while split (see Split.edges).
function Layout:splitEdges()
    local free = self.free_edges
    return Split.edges(self:splitAxis(), free.top, free.bottom, self.text_first)
end

-- The room the book takes along the split.
function Layout:textLength()
    return Split.textLength(self.screen_w, self.screen_h, self.px, self.text_share,
        self:splitEdges())
end

-- The pixels of the screen kept free at its top and its bottom edge while split, where the board
-- touches them, for what another plugin paints there.
function Layout:edges()
    return self.free_edges.top, self.free_edges.bottom
end

-- The bands of the screen kept free at its edges while split and open (Split.freeRects), for what
-- another plugin paints there; none else.
function Layout:freeRects()
    if not (self.open and self.split) then
        return {}
    end
    return Split.freeRects(self:splitAxis(), self:rects().window, self:splitEdges())
end

-- A number of pixels to keep free at an edge: a whole number, 0 or more; nil when it is not one.
local function edge_pixels(value)
    if type(value) == "number" and value >= 0 and value == math.floor(value) then
        return value
    end
end

-- Keeps free top and bottom pixels at the top and the bottom edges of the screen while split
-- (see Layout:edges), whole numbers, 0 or more. The book keeps its share of the screen left.
-- True when they changed.
function Layout:setEdges(top, bottom)
    top, bottom = edge_pixels(top), edge_pixels(bottom)
    assert(top and bottom, "edges are whole numbers of pixels, 0 or more")
    if top == self.free_edges.top and bottom == self.free_edges.bottom then
        return false
    end
    -- A new table, never changed after, so that the kept rects see the change (see kept).
    self.free_edges = { top = top, bottom = bottom }
    if self.split then
        self:fitSplit()
    end
    return true
end

-- Minimized -------------------------------------------------------------------------------------
--
-- The window floating over the page can be taken down to a small tile in the bottom right corner
-- of the screen, out of the way of the text: a tap on it brings the window back where it was and as
-- big, and a drag takes it somewhere else, where it stays, minimized again too, until the screen
-- turns.

-- Minimizes the open floating window. True when it changed.
function Layout:minimize()
    if not self.open or self.split or self.minimized then
        return false
    end
    self.drag = nil
    self.minimized = true
    return true
end

-- Opens the window of a book opened again as it was left: "normal" or "minimized", as mode gives
-- it; anything else leaves it closed. Split, minimized is normal. True when it opened.
function Layout:reopen(mode)
    if mode ~= "normal" and mode ~= "minimized" then
        return false
    end
    self:setOpen(true)
    if mode == "minimized" then
        self:minimize()
    end
    return true
end

-- Brings the minimized window back. True when it was minimized.
function Layout:restore()
    if not self.minimized then
        return false
    end
    self.drag = nil
    self.minimized = false
    return true
end

-- Gives the layout the height of the reader's status bar at the bottom of the screen, in pixels,
-- 0 when it does not show: the minimized window keeps above it. True when the window moved for it.
function Layout:setFooter(height)
    height = edge_pixels(height) or 0
    if height == self.footer then
        return false
    end
    local before = self.minimized and self:rects().window
    self.footer = height
    return before and not Rect.same(before, self:rects().window) or false
end

-- How far from the bottom edge of the screen the minimized window keeps: the most of the reader's
-- status bar and the pixels kept free at the bottom edge for the bar of another plugin.
local function bottom_bar(self)
    return math.max(self.footer, self.free_edges.bottom)
end

-- "minimized" while the window is the small button in the corner, else "normal".
function Layout:mode()
    return self.minimized and "minimized" or "normal"
end

-- Chips -------------------------------------------------------------------------------------------
--
-- On a fork, the continuations of the position shown show as chips to tap: split, in rows between
-- the moves and the buttons; floating, in one row in the place of the strip of moves.

local function same_list(a, b)
    if #a ~= #b then
        return false
    end
    for i, value in ipairs(a) do
        if b[i] ~= value then
            return false
        end
    end
    return true
end

-- Gives the layout the chips of the position shown: the width the text of each one takes, in
-- pixels, in order (an empty list off a fork), and the number of the one of the current line. True
-- when they changed.
function Layout:setChips(widths, current)
    local needs = {}
    for i, w in ipairs(widths) do
        needs[i] = w + 2 * self.px.chip_pad
    end
    local fork = self.fork
    if fork.current == current and same_list(fork.needs, needs) then
        return false
    end
    -- A new table, never changed after, so that the kept rects see the change (see kept).
    self.fork = { needs = needs, current = current }
    return true
end

-- Kept rects ------------------------------------------------------------------------------------
--
-- The rects of the window are worked out once and kept, the same tables, until the state they
-- depend on changes: those who ask for them must not change them.

-- The state of the layout the rects depend on: fork, the least width of each chip of the position
-- shown and the number of the current one, and free_edges are replaced, never changed, when they
-- change.
local SHAPE = { "screen_w", "screen_h", "split", "minimized", "tile", "footer", "text_first",
    "text_share", "row", "drawer", "square", "x", "y", "fork", "free_edges" }

-- Whether what was kept was kept for the state the layout is in.
local function still_holds(self, keep)
    for _, field in ipairs(SHAPE) do
        if keep.state[field] ~= self[field] then
            return false
        end
    end
    return true
end

-- What is kept for the state the layout is in: what was kept before while it still holds, else a
-- new keep with nothing in it yet but that state. The one place where the kept rects are
-- forgotten.
local function kept(self)
    local keep = self.keep
    if not (keep and still_holds(self, keep)) then
        keep = { state = {} }
        for _, field in ipairs(SHAPE) do
            keep.state[field] = self[field]
        end
        self.keep = keep
    end
    return keep
end

-- The split placed for the state the layout is in, as Split.rects gives it, kept.
function Layout:splitRects()
    local keep = kept(self)
    if not keep.split then
        local row = Rows.split(self.row)
        keep.split = Split.rects{ screen_w = self.screen_w, screen_h = self.screen_h,
            px = self.px, text_first = self.text_first, text = self:textLength(),
            count = #row.ids, navigation = #row.navigation, all = row.all, drawer = self.drawer,
            chips = self.fork.needs, current = self.fork.current, edges = self:splitEdges() }
    end
    return keep.split
end

-- The board takes the biggest square that fits its part of the screen.
function Layout:fitSplit()
    self.square = self:splitRects().square
end

-- Splits the screen (true) or takes the window back over the page (false), with the main row.
-- The floating window comes back where it was and as big, unless the screen turned meanwhile.
-- True when it changed.
function Layout:setSplit(split)
    split = split and true or false
    if split == self.split then
        return false
    end
    back_to_main(self)
    self.split = split
    if split then
        self.floating = { square = self.square, x = self.x, y = self.y }
        self:fitSplit()
        return true
    end
    local floating = self.floating
    self.floating = nil
    if floating then
        self.square = self:fittedSquare(floating.square)
        self:moveTo(floating.x, floating.y)
    else
        self.square = self:defaultSquare()
        self:placeDefault()
    end
    return true
end

-- Puts the book and the board the other way round. True when split.
function Layout:swapSplit()
    if not self.split then
        return false
    end
    self.text_first = not self.text_first
    -- The board's part touches the other edge of the screen now, which may keep another room.
    self:fitSplit()
    return true
end

-- Gives the book a room along the split, within its limits. True when the divider moved; then the
-- drawer of the buttons is closed.
function Layout:setTextLength(text)
    local before = self:textLength()
    local edges = self:splitEdges()
    local fitted = Split.fitText(self.screen_w, self.screen_h, self.px, text, edges)
    self.text_share = Split.shareOf(self.screen_w, self.screen_h, fitted, edges)
    self:fitSplit()
    local moved = self:textLength() ~= before
    self.drawer = self.drawer and not moved
    return moved
end

-- True while the drawer of the buttons hidden by priority is open, split.
function Layout:isDrawerOpen()
    return self.drawer
end

-- Opens or closes the drawer of the buttons hidden by priority, while split and showing a row by
-- priority that hides some. True when it changed.
function Layout:setDrawer(open)
    open = open and true or false
    if open == self.drawer or (open and not self:button(Rows.OPEN_DRAWER)) then
        return false
    end
    self.drawer = open
    return true
end

-- A share of a screen, a number above 0 and up to 1; nil when it is anything else.
local function share(value)
    if type(value) == "number" and value > 0 and value <= 1 then
        return value
    end
end

-- The side of a square of the floating window: kept aside while split, unless the screen turned.
local function floating_square(self)
    if self.split then
        return self.floating and self.floating.square
    end
    return self.square
end

-- The choices of the window kept across books: split or floating, the book first or second and its
-- share of the screen while split, the side of a square of the floating window as a share of
-- the short side of the screen, so that it fits a turned or another screen too, and the pixels
-- kept free at the edges of the screen while split (see Layout:edges).
function Layout:preferences()
    local square = floating_square(self)
    return {
        split = self.split,
        text_first = self.text_first,
        text_share = self.text_share,
        square_share = square and square / math.min(self.screen_w, self.screen_h),
        edges = { top = self.free_edges.top, bottom = self.free_edges.bottom },
    }
end

-- Takes up the edges of Layout:preferences, when both are understood.
local function use_edges(self, edges)
    if type(edges) == "table" then
        local top, bottom = edge_pixels(edges.top), edge_pixels(edges.bottom)
        if top and bottom then
            self:setEdges(top, bottom)
        end
    end
end

-- Takes up the choices of Layout:preferences, on a new layout; what is missing or not understood
-- is left as it is. The floating window goes to its default place.
function Layout:usePreferences(prefs)
    local square_share = share(prefs.square_share)
    if square_share and not self.split then
        local short = math.min(self.screen_w, self.screen_h)
        self.square = self:fittedSquare(math.floor(square_share * short + 0.5))
        self:placeDefault()
    end
    if type(prefs.text_first) == "boolean" then
        self.text_first = prefs.text_first
    end
    use_edges(self, prefs.edges)
    local text_share = share(prefs.text_share)
    if text_share then
        local w, h, edges = self.screen_w, self.screen_h, self:splitEdges()
        self.text_share = Split.shareOf(w, h, Split.textLength(w, h, self.px, text_share, edges),
            edges)
    end
    if type(prefs.split) == "boolean" then
        self:setSplit(prefs.split)
    end
end

-- Moves the divider by some pixels along the split, towards the board when positive.
function Layout:moveDivider(travel)
    local text = self:textLength()
    return self:setTextLength(self.text_first and text + travel or text - travel)
end

-- The part of the screen the book is to be shown in while split and open; nil when it has the
-- whole screen.
function Layout:readerRect()
    if self.open and self.split then
        return self:splitRects().rects.reader
    end
end

-- The name of the row of buttons shown.
function Layout:shownRow()
    return self.row
end

-- Shows a row of buttons by its name. The window is as high as the row needs (see
-- model/rows.lua): with no room below for a higher one it goes up, and comes back to its place
-- with the next. Returns whether the window changed size, or its buttons their place while split
-- (they take more or less room from the moves), and whether it covers something else: it grew, or
-- the board is in another place.
function Layout:showRow(name)
    assert(Rows.floating(name) and (Rows.split(name) or not self.split), "no such row")
    local _, before = self:windowSize()
    local rects = self:rects()
    self.row = name
    self.drawer = false
    local _, after = self:windowSize()
    local now = self:rects()
    local moved = not Rect.same(rects.buttons, now.buttons) and self.split
    return after ~= before or moved, after > before or not Rect.same(rects.board, now.board)
end

-- False for a button that would do nothing now, such as shrinking a board at its minimum.
function Layout:isEnabled(id)
    local steps = Rows.resizeSteps(id)
    return steps == nil or self:canResize(steps)
end

-- Adds to rects the board with the strips of coordinates around it, in frame: ranks left and
-- right, files under and over it. g: the width of a strip.
local function add_gutters(rects, frame, g)
    if g <= 0 then
        return
    end
    local left, top, side = frame.x, frame.y, frame.w - 2 * g
    rects.board_frame = frame
    rects.ranks = { x = left, y = top + g, w = g, h = side }
    rects.ranks_right = { x = left + g + side, y = top + g, w = g, h = side }
    rects.files = { x = left + g, y = top + g + side, w = side, h = g }
    rects.files_top = { x = left + g, y = top, w = side, h = g }
    -- The corner where the left and the bottom strips meet shows whose turn it is.
    rects.status = { x = left, y = top + g + side, w = g, h = g }
end

-- The rects of the window while split: those of Split.rects, in a table of their own so that
-- those kept by splitRects stay as they are, and the strips of coordinates.
local function split_rects(self)
    local split = self:splitRects()
    local rects = {}
    for name, rect in pairs(split.rects) do
        rects[name] = rect
    end
    add_gutters(rects, split.frame, self.px.gutter)
    return rects
end

-- What the strip of the floating window between the board and the buttons holds: "chips" on a
-- fork, unless the row shown has upper buttons to put there; "notation" else; nil when there is
-- no strip.
local function strip_kind(self)
    if self:stripHeight() <= 0 or strip_less(self) then
        return nil
    end
    local forked = #self.fork.needs > 0 and not Rows.floating(self.row).upper
    return forked and "chips" or "notation"
end

-- The rects of the floating window, with the strips of coordinates.
local function floating_rects(self)
    local rects, frame = Floating.rects(self:fittedRect(self.x, self.y), self.square, self.px,
        self:stripHeight(), strip_kind(self), button_rows(self))
    add_gutters(rects, frame, self.px.gutter)
    return rects
end

-- The tile of the window minimized with its top left corner at x, y, or at the nearest place
-- that keeps it on the screen, over the bars at its bottom.
local function fitted_tile(self, x, y)
    local side = self.px.minimized
    return Floating.fitted(x, y, side, side, self.screen_w, self.screen_h - bottom_bar(self),
        self.px.margin)
end

-- The rects of the minimized window: the tile is the whole of it, where it was dragged to, or in
-- the corner.
local function minimized_rects(self)
    local tile = self.tile and fitted_tile(self, self.tile.x, self.tile.y)
        or Floating.minimized(self.screen_w, self.screen_h, self.px, bottom_bar(self))
    return { window = tile, inner = tile, buttons = tile }
end

local function shape_rects(self)
    if self.minimized then
        return minimized_rects(self)
    end
    return self.split and split_rects(self) or floating_rects(self)
end

-- The rects of the window: window, board, buttons (the row or the grid of buttons), inner (inside
-- the border, where a point is taken to the nearest part), and notation, chips (the block of the
-- chips of a fork), board_frame and the strips of coordinates when there are. While split, also
-- reader (the book's part of the screen) and divider. Floating, the chips take the place of the
-- strip of moves, unless the row shown has upper buttons to put there. Minimized, only window,
-- inner and buttons, all the button in the corner. Kept: the same table comes back until the
-- layout changes, and must not be changed.
function Layout:rects()
    local keep = kept(self)
    if not keep.rects then
        keep.rects = shape_rects(self)
    end
    return keep.rects
end

-- The room of the moves, when the window has one (rects().notation): rect, line (how high a line
-- of moves is: as the strip under the board, or as the room when it is lower), rows (how many
-- whole lines fit in it, at least one), tree (whether it shows the tree of moves, as it does
-- split, or the current line, as the strip under the board does) and, split, ends: the cells at
-- the two ends of the bottom row of the grid of buttons under it, as wide as it, so that what is
-- drawn in it can line up with what is drawn in them.
function Layout:movesRoom()
    local rect = self:rects().notation
    if not rect then
        return nil
    end
    local line = math.max(1, math.min(rect.h, self.px.notation))
    local room = { rect = rect, line = line, rows = math.floor(rect.h / line), tree = self.split }
    if self.split then
        local grid = self:splitRects().grid
        room.ends = { Split.cell(grid, 1, 1), Split.cell(grid, grid.columns, 1) }
    end
    return room
end

-- A button as buttons() gives it, at the end of list.
local function add_button(self, list, id, rect)
    list[#list + 1] = { id = id, enabled = self:isEnabled(id), rect = rect }
end

-- Adds to list the buttons placed, each { id, rect }.
local function add_placed(self, list, all_placed)
    for _, placed in ipairs(all_placed) do
        add_button(self, list, placed.id, placed.rect)
    end
end

-- The part of a row or a strip of the floating window where its buttons or its chips go.
local function between_sides(self, rect)
    return Rect.narrowed(rect, self.px.side)
end

-- Adds to list the buttons side by side in rect, at the width of those of the row shown, square
-- but in the main one, or narrower (see Floating.placeButtons).
local function add_buttons(self, list, rect, left, right)
    local width = self.row == Rows.MAIN and self.px.button or self:rects().buttons.h
    add_placed(self, list,
        Floating.placeButtons(between_sides(self, rect), left, right, width))
end

-- The buttons at the right of a floating row, from the edge: without its spare one while the row
-- does not fit under the board with it (see model/rows.lua).
local function right_buttons(self, row)
    if not row.spare or Floating.fitsOneRow(Rows.count(self.row), self.square, self.px) then
        return row.right
    end
    local list = {}
    for _, id in ipairs(row.right) do
        if id ~= row.spare then
            list[#list + 1] = id
        end
    end
    return list
end

-- The buttons of the row shown while split, in the grid beside the board in the order its row
-- says (Split.arrange): those that show in the grid, the three dots, or the back button they turn
-- into, and, open, those of the drawer. The upper ones of the row (see model/rows.lua) are marked
-- upper.
local function split_buttons(self)
    local grid = self:splitRects().grid
    local row = Rows.split(self.row)
    local placed = Split.arrange(grid, row.ids, row.navigation, row.order, row.beside)
    local list = {}
    local function add(id, at)
        add_button(self, list, id, Split.cell(grid, at.column, at.row))
        list[#list].upper = Rows.isUpper(self.row, id) or nil
    end
    for _, at in ipairs(placed.shown) do
        add(at.id, at)
    end
    if placed.more then
        add(self.drawer and Rows.CLOSE_DRAWER or Rows.OPEN_DRAWER, placed.more)
    end
    for _, at in ipairs(self.drawer and placed.drawer or {}) do
        add(at.id, at)
    end
    return list
end

-- Every button of the row shown, with its id, its rect and whether it is enabled: those of the
-- row under the board from left to right, then the upper ones (see model/rows.lua), marked upper
-- wherever they go. Split, those of the grid beside the board (see split_buttons). Minimized, the
-- one that brings the window back.
function Layout:buttons()
    if self.minimized then
        local list = {}
        add_button(self, list, Rows.RESTORE, self:rects().buttons)
        return list
    elseif self.split then
        return split_buttons(self)
    end
    local rects, list, row = self:rects(), {}, Rows.floating(self.row)
    if row.above then
        add_placed(self, list, Floating.placeGrid(between_sides(self, rects.buttons),
            { row.above, row.left }))
        return list
    end
    add_buttons(self, list, rects.buttons, row.left, right_buttons(self, row))
    if row.upper then
        add_buttons(self, list, rects.notation, row.upper, {})
    end
    for _, button in ipairs(list) do
        button.upper = Rows.isUpper(self.row, button.id) or nil
    end
    return list
end

-- One button of the row shown, as buttons() gives it, or nil when the row has no such button.
function Layout:button(id)
    for _, button in ipairs(self:buttons()) do
        if button.id == id then
            return button
        end
    end
end

function Layout:buttonRect(id)
    local button = self:button(id)
    return button and button.rect
end

-- The chips of the position shown, each as { index, rect }: index, its number among the
-- continuations. Those that do not fit are left out, never the one of the current line. Empty off
-- a fork.
function Layout:chips()
    if self.split then
        return self:splitRects().chips or {}
    end
    local strip = self:rects().chips
    if not strip then
        return {}
    end
    local block = between_sides(self, strip)
    local fork = self.fork
    return Chips.place(Chips.fit(fork.needs, block.w, 1, fork.current), block)
end

-- The column and row on screen (0 to 7, from the top left) of a square.
local function cell(sq, flipped)
    local file, rank = (sq - 1) % FILES, math.floor((sq - 1) / FILES)
    if flipped then
        return FILES - 1 - file, rank
    end
    return file, FILES - 1 - rank
end

function Layout:squareRect(sq, flipped)
    local board = self:rects().board
    local col, row = cell(sq, flipped)
    local s = self.square
    return { x = board.x + col * s, y = board.y + row * s, w = s, h = s }
end

-- The squares that carry the coordinate labels: the bottom row shows its file and the left column
-- its rank, whichever way round the board is.
function Layout.labelSquares(flipped)
    local list = {}
    for i = 1, FILES do
        local bottom = flipped and (FILES * FILES + 1 - i) or i
        local left = flipped and (FILES * FILES - (i - 1) * FILES) or ((i - 1) * FILES + 1)
        list[#list + 1] = { square = bottom, kind = "file" }
        list[#list + 1] = { square = left, kind = "rank" }
    end
    return list
end

-- The cell of a gutter strip next to a square: in line with its column for a strip of files, with
-- its row for one of ranks.
local function gutter_cell(strip, sq, kind)
    if kind == "file" then
        return { x = sq.x, y = strip.y, w = sq.w, h = strip.h }
    end
    return { x = strip.x, y = sq.y, w = strip.w, h = sq.h }
end

-- The strips each kind of label goes in when there are gutters: both sides of the board.
local STRIPS = { file = { "files", "files_top" }, rank = { "ranks", "ranks_right" } }

-- Each coordinate label with its square, its kind and the rect it is centred in: without gutters
-- the square itself; with them, the cell next to the square in each strip of its kind, so every
-- file shows over and under the board and every rank on its left and its right.
function Layout:labels(flipped)
    local r = self:rects()
    local list = {}
    for _, label in ipairs(Layout.labelSquares(flipped)) do
        local sq = self:squareRect(label.square, flipped)
        if not r.files then
            list[#list + 1] = { square = label.square, kind = label.kind, rect = sq }
        else
            for _, strip in ipairs(STRIPS[label.kind]) do
                list[#list + 1] = { square = label.square, kind = label.kind,
                    rect = gutter_cell(r[strip], sq, label.kind) }
            end
        end
    end
    return list
end

local function square_at(board, square, x, y, flipped)
    local col, row = math.floor((x - board.x) / square), math.floor((y - board.y) / square)
    if flipped then
        return row * FILES + (FILES - 1 - col) + 1
    end
    return (FILES - 1 - row) * FILES + col + 1
end

-- Which part of the window a point falls on, or nil when the window is closed or the point is
-- outside it. The thin border counts as the part next to it, as the room at both ends of a row
-- and under the last one does as the button or the chip there, and the gutters as the board,
-- without a square; the strip of moves is its own zone, which does nothing. A disabled button is
-- like the row between buttons; one that shows another row says which, in opens. A chip of a fork
-- says the number of its continuation, in chip.
function Layout:hit(x, y, flipped)
    local r = self:rects()
    if not (self.open and Rect.hasPoint(r.window, x, y)) then
        return nil
    elseif r.divider and Rect.hasPoint(r.divider, x, y) then
        return { zone = "divider" }
    end
    local board, inner = r.board, r.inner
    x = Rect.clamp(x, inner.x, inner.x + inner.w - 1)
    y = Rect.clamp(y, inner.y, inner.y + inner.h - 1)
    local side = self.split and 0 or self.px.side
    local across = Rect.clamp(x, inner.x + side, inner.x + inner.w - 1 - side)
    y = math.min(y, inner.y + inner.h - 1 - side) -- the room under the last row
    for _, button in ipairs(self:buttons()) do
        if Rect.hasPoint(button.rect, across, y) and button.enabled then
            return { zone = "button", button = button.id, opens = Rows.openedBy(button.id) }
        end
    end
    for _, chip in ipairs(self:chips()) do
        if Rect.hasPoint(chip.rect, across, y) then
            return { zone = "chip", chip = chip.index }
        end
    end
    if Rect.hasPoint(board, x, y) then
        return { zone = "board", square = square_at(board, self.square, x, y, flipped) }
    elseif r.notation and Rect.hasPoint(r.notation, x, y) then
        return { zone = "notation" }
    elseif not Rect.hasPoint(r.buttons, x, y) then
        return { zone = "board" }
    end
    return { zone = "button" }
end

-- Drags. A drag runs from the finger down to the finger up and is the window's when it starts on
-- the window, wherever the finger goes after. Only a drag that starts on the move button moves the
-- window, or, minimized, on its tile, and one that starts on the divider of the split screen moves the divider; one that
-- starts on the eye hides the window until the finger is lifted; from anywhere else it does
-- nothing, and from the board above all, which is for playing.

-- Starts a drag with the finger down at x, y. False when the point is off the window: the drag is
-- the reader's. Called again with the same point, it goes on with the drag already started. With
-- locked, not even the move button moves the window, as while a promotion waits for its piece.
function Layout:startDrag(x, y, flipped, locked)
    local d = self.drag
    if d and d.x == x and d.y == y then
        return true
    end
    local hit = self:hit(x, y, flipped)
    if not hit then
        self.drag = nil
        return false
    end
    local moves = not locked and (hit.button == Rows.MOVE or hit.button == Rows.RESTORE)
    self.drag = { x = x, y = y, moves = moves, button = hit.button,
        divides = not locked and hit.zone == "divider", hides = hit.button == Rows.PEEK }
    return true
end

function Layout:isDragging()
    return self.drag ~= nil
end

-- Whether a drag is going on that started as name says ("moves", "divides" or "hides").
local function drag_is(self, name)
    local d = self.drag
    return d ~= nil and d[name]
end

-- True while the finger that went down on the divider of the split screen is still down, so that
-- it can be marked.
function Layout:isDividing()
    return drag_is(self, "divides")
end

-- True while the finger that went down on the eye is still down: the window is not shown.
function Layout:isHidden()
    return drag_is(self, "hides")
end

-- The id of the button held down to drag the window, the move button or the tile of the window
-- minimized, so that it can be marked while the finger is on it; nil when no drag that moves the
-- window is going on.
function Layout:pressedButton()
    return drag_is(self, "moves") and self.drag.button or nil
end

-- Where the window would be if the finger, now at x, y, were lifted: a window rect, kept on the
-- screen. Nil when no drag that moves the window is going on.
function Layout:dragRect(x, y)
    if not drag_is(self, "moves") then
        return nil
    end
    local d = self.drag
    local from = self:rects().window
    local to_x, to_y = from.x + x - d.x, from.y + y - d.y
    return self.minimized and fitted_tile(self, to_x, to_y) or self:fittedRect(to_x, to_y)
end

-- Ends the drag with the finger lifted at x, y, and leaves the window, its tile while minimized,
-- or the divider, there. True when it moved; else false, then true when what was held to move it
-- is let go where it was, so that its mark goes, and true after that for the move button, whose
-- hint tells how it is dragged: the reader may not know. The tile let go with the finger still on
-- it is a tap, held or not and however the finger shook: it brings the window back, and the
-- window changed (true); dragged against the edge it rests on, it stays, with no hint.
function Layout:endDrag(x, y)
    local d = self.drag
    local target = self:dragRect(x, y)
    local from = self:rects().window
    self.drag = nil
    if d and d.divides then
        return self:moveDivider(Split.travel(self.screen_w, self.screen_h, d.x, d.y, x, y))
    elseif target and self.minimized and Rect.hasPoint(from, x, y) then
        return self:restore()
    elseif not target or (target.x == from.x and target.y == from.y) then
        return false, target ~= nil, target ~= nil and d.button == Rows.MOVE
    elseif self.minimized then
        -- A new table, never changed after, so that the kept rects see the change (see kept).
        self.tile = { x = target.x, y = target.y }
        return true
    end
    self:moveTo(target.x, target.y)
    return true
end

-- The smallest rect that covers both the window as it was (rects taken before a change) and as
-- it is now. Without previous rects, the window as it is.
function Layout:dirtyRect(previous)
    local now = self:rects().window
    return Rect.union(now, previous and previous.window or now)
end

-- Whether the window is the one of previous rects in another place: as big, so that it was
-- neither restored nor resized.
function Layout:hasMoved(previous)
    local now, before = self:rects().window, previous.window
    return now.w == before.w and now.h == before.h
        and (now.x ~= before.x or now.y ~= before.y)
end

return Layout
