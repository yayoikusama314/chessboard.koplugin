-- The floating window: paints it over the page and turns taps on it into calls to the model.
--
-- It is a view module of the reader, not a widget shown by UIManager, so that taps outside it
-- still reach the reader.
local Board = require("ui/board")
local ConfirmBox = require("ui/widget/confirmbox")
local Device = require("device")
local GamesScreen = require("ui/games")
local Geom = require("ui/geometry")
local I18n = require("i18n")
local InfoMessage = require("ui/widget/infomessage")
local Kit = require("ui/kit")
local QRMessage = require("ui/widget/qrmessage")
local Rect = require("model/rect")
local Rows = require("model/rows")
local Session = require("model/session")
local Settings = require("model/settings")
local SettingsScreen = require("ui/settings")
local Strip = require("ui/notation")
local Theme = require("ui/theme")
local UIManager = require("ui/uimanager")
local logger = require("logger")

local Screen = Device.screen

local Window = {}
Window.__index = Window

-- view: the ReaderView; layout and session: the models it shows; area: the ReaderArea that gives
-- the book its part of the screen while split; save_preferences: writes the choices kept across
-- books, at once.
function Window.new(view, layout, session, area, save_preferences)
    return setmetatable({ view = view, layout = layout, session = session, area = area,
        save_preferences = save_preferences }, Window)
end

-- Gives the book the part of the screen the layout leaves it: all of it, unless split and open;
-- and the bands of the screen kept free, to paint white.
-- The screen is painted again whole when that changed. forced: the screen turned, and KOReader
-- gave the book the whole of it.
function Window:fitReader(forced)
    self.area:fit(self.layout:readerRect(), forced, self.layout:freeRects())
end

-- A copy of a rect as a KOReader Geom: Geom:new would turn the rect itself into one, and the
-- layout keeps its rects (see Layout:rects).
local function geom(rect)
    return Geom:new{ x = rect.x, y = rect.y, w = rect.w, h = rect.h }
end

-- Asks for one repaint of a region of the screen; the page under it is painted again first. The
-- chips of the position shown and what the room of the moves shows are settled first, as painting
-- changes nothing; and a game just started is put in the list of the book, with its place.
--
-- A plain "ui" refresh does not flash, but on e-ink it leaves a ghost of the text the window
-- covers, most visible on the gray squares. When the window covers new text (opening, growing) it
-- uses "flashui": the region flashes once and the ghost goes. Uncovering text is clean without it.
function Window:refresh(rect, covers_text)
    self:refreshAs(covers_text and "flashui" or "ui", rect)
end

-- The same, with the refresh of KOReader given by its name.
function Window:refreshAs(mode, rect)
    self.session:notePlace(function() return self.area:place() end)
    self.layout:setChips(Strip.chipWidths(self.session:chips()))
    Strip.settle(self.layout:movesRoom(), self.session)
    UIManager:setDirty(self.view.dialog, mode, geom(rect))
end

-- KOReader's double tap holds every tap back for a while, and makes one gesture of two quick taps
-- close together: squares tapped in a row would be slow and some lost. It is a setting of the
-- whole reader, read by UIManager from the ReaderUI each time a dialog closes, so it is turned off
-- there while the window is open, and given back as it was when it closes.
function Window:holdDoubleTap(open)
    local ui = self.view.ui
    if open then
        self.reader_double_tap_off = ui.disable_double_tap
        ui.disable_double_tap = true
    else
        ui.disable_double_tap = self.reader_double_tap_off
    end
    Device.input.disable_double_tap = ui.disable_double_tap
end

-- Opening or closing ends an edit of the start position, as the main row shows again, and drops
-- a promotion waiting for its piece.
function Window:setOpen(open)
    self.session:interrupt()
    if open ~= self.layout:isOpen() then
        self:holdDoubleTap(open)
    end
    -- Where it was too: closing from a row of two lines of buttons shows the main one, lower.
    local before = self.layout:rects()
    self.layout:setOpen(open)
    self:refresh(self.layout:dirtyRect(before), open)
    self:fitReader()
end

-- How high the reader's status bar is at the bottom of the screen: 0 when it does not show.
local function footer_height(view)
    return view.footer_visible and view.footer and view.footer:getHeight() or 0
end

function Window:toggle()
    self:setOpen(not self.layout:isOpen())
end

-- Opens the window of a book opened again as it was left (see Layout:reopen).
function Window:reopen(mode)
    self.layout:setFooter(footer_height(self.view))
    if self.layout:reopen(mode) then
        self:holdDoubleTap(true)
        self:refresh(self.layout:dirtyRect(), true)
        self:fitReader()
    end
end

-- Changes the window with a method of the layout that says whether it changed; when it did, the
-- window is repainted where it was and where it is, with a flash when it covers new text.
local function reshape(self, covers_text, method, ...)
    local before = self.layout:rects()
    if method(self.layout, ...) then
        self:refresh(self.layout:dirtyRect(before), covers_text)
    end
end

-- Grows (steps > 0) or shrinks the board.
local function resize(self, steps)
    reshape(self, steps > 0, self.layout.resize, steps)
end

-- Keeps the minimized window over the reader's status bar, which shows, hides or changes height.
function Window:followFooter()
    reshape(self, false, self.layout.setFooter, footer_height(self.view))
end

-- Takes the window down to the button in the corner, over the reader's status bar; the page shows
-- again where it was, with no flash, as when it closes. An edit goes on when the window is back.
local function minimize(self)
    self.layout:setFooter(footer_height(self.view))
    reshape(self, false, self.layout.minimize)
end

-- Brings the window back from the corner, over the page, with a flash as when it opens.
local function restore(self)
    reshape(self, true, self.layout.restore)
end

-- Splits the screen between the book and the board, or takes the window back over the page.
local function split(self, on)
    self.session:discardEdit()
    reshape(self, true, self.layout.setSplit, on)
end

-- Opens or closes the drawer of the split screen's buttons; only the room beside the board, its
-- buttons and its moves, is repainted. Closed, the moves show where its buttons were, and their
-- thin text over the ghost of the buttons reads badly on e-ink: the room flashes once.
local function set_drawer(self, open)
    if self.layout:setDrawer(open) then
        self:refresh(self.layout:rects().controls, not open)
    end
end

-- How long the hint on moving the window stays.
local HINT_SECONDS = 2

-- The longest link shown as a QR code. QRWidget cuts text longer than 2953 bytes, and newer
-- KOReader versions cut it into several codes; a link cut opens nothing.
local QR_MAX = 2400

-- Shows the game as a QR code that opens it on lichess, over the whole screen, or why it cannot.
-- A tap closes it.
local function show_qr(self)
    local url, err = self.session:lichessUrl(QR_MAX)
    UIManager:show(url
        and QRMessage:new{ text = url, width = Screen:getWidth(), height = Screen:getHeight() }
        or InfoMessage:new{ text = I18n.t(err) })
end

-- After loading into the board from the book: the window opens, showing it, when it loaded;
-- else a message says why, err the i18n key with %1 for what.
local function open_or_tell(self, loaded, err, what)
    if loaded then
        self:setOpen(true)
    else
        UIManager:show(InfoMessage:new{ text = I18n.template(err, what) })
    end
end

-- Plays on the board the moves of a text selected in the book and opens the window on the
-- position after them; or says why none was played.
function Window:loadMoves(text)
    open_or_tell(self, self.session:loadMoves(text))
end

-- Repaints the window when a tap changed what it shows.
local function repaint_if(self, changed)
    if changed then
        self:refresh(self.layout:dirtyRect())
    end
end

-- Asks, with a line of text, before an action that deletes something: ok (Delete, unless another
-- text is given) runs it, as the button tapped would; Cancel leaves the window as it was,
-- unpainted.
local function ask_before(self, text, name, action, ok)
    UIManager:show(ConfirmBox:new{
        text = text,
        ok_text = I18n.t(ok or "Delete"),
        cancel_text = I18n.t("Cancel"),
        ok_callback = function() self:run(name, action) end,
    })
end

local function delete_variation(self)
    repaint_if(self, self.session:deleteVariation())
end

-- Asks before deleting the variation the position shown is in, naming it as the session words it.
local function cut(self)
    local deletion = self.session:deletion()
    if deletion then
        ask_before(self, I18n.template(deletion.text, deletion.moves, deletion.count), "cut",
            delete_variation)
    end
end

-- Clears the board for a new game; the one there stays among the games of the book.
local function reset(self)
    repaint_if(self, self.session:reset())
end

-- Starts a new game from the position a link of the book carries to lichess and opens the window
-- on it.
function Window:loadLink(url)
    open_or_tell(self, self.session:loadLink(url))
end

-- Shows a game of the book on the board, or says why it cannot be read.
local function open_game(self, id)
    local opened, err = self.session:openGame(id)
    if not opened then
        return GamesScreen.tell(err)
    end
    self:refresh(self.layout:dirtyRect())
end

local function delete_game(self, id)
    repaint_if(self, self.session:deleteGame(id))
end

-- Shows the screen with the games of the book.
local function show_games(self)
    UIManager:show(GamesScreen:new{
        session = self.session,
        label_of = function(place) return self.area:pageLabel(place) end,
        page_of = function(place) return self.area:pageNumber(place) end,
        on_new = function() self:run("games", reset) end,
        on_open = function(id) self:run("games", open_game, id) end,
        on_delete = function(id) self:run("games", delete_game, id) end,
    })
end

-- Takes up the settings saved: the window drawn dark or light, and the margins at the edges of the
-- screen, the window repainted and the book given its part again; they are written at once.
local function use_settings(self, values)
    local before = self.layout:rects()
    local darkened = self.session:setDark(values[Settings.DARK])
    local moved = self.layout:setEdges(values[Settings.TOP_EDGE], values[Settings.BOTTOM_EDGE])
    if darkened or moved then
        self:refresh(self.layout:dirtyRect(before), true)
    end
    self:fitReader()
    self.save_preferences()
end

-- Shows the settings screen with the settings as they are.
local function show_settings(self)
    local top, bottom = self.layout:edges()
    UIManager:show(SettingsScreen:new{
        settings = Settings.new(Screen:getWidth(), Screen:getHeight(), top, bottom,
            self.session:isDark()),
        on_save = function(values) self:guard("settings", use_settings, self, values) end,
    })
end

local ACTIONS = {
    close = function(self) self:setOpen(false) end,
    minimize = minimize,
    restore = restore,
    flip = function(self)
        self.session:flip()
        self:refresh(self.layout:dirtyRect())
    end,
    reset = reset,
    backward = function(self) repaint_if(self, self.session:navigate("back")) end,
    forward = function(self) repaint_if(self, self.session:navigate("forward")) end,
    fork = function(self) repaint_if(self, self.session:navigate("fork")) end,
    cut = cut,
    undo = function(self) repaint_if(self, self.session:takeBack()) end,
    smaller = function(self) resize(self, -1) end,
    bigger = function(self) resize(self, 1) end,
    split = function(self) split(self, true) end,
    float = function(self) split(self, false) end,
    swap = function(self) repaint_if(self, self.layout:swapSplit()) end,
    open_drawer = function(self) set_drawer(self, true) end,
    close_drawer = function(self) set_drawer(self, false) end,
    qr = show_qr,
    games = show_games,
    settings = show_settings,
    clear = function(self) repaint_if(self, self.session:clearBoard()) end,
    color = function(self) repaint_if(self, self.session:toggleColor()) end,
}
for _, id in ipairs(Session.toolButtons()) do
    ACTIONS[id] = function(self) repaint_if(self, self.session:chooseTool(id)) end
end

-- What holding a button down does, for the buttons that do something else when held: the arrows
-- go to the start or the end of the line.
local HOLD_ACTIONS = {
    backward = function(self) repaint_if(self, self.session:navigate("start")) end,
    forward = function(self) repaint_if(self, self.session:navigate("end")) end,
}

-- What showing a row does to the session: the edit row starts editing the start position, and
-- the main one drops it (save keeps it, see ACTIONS.save). Each says whether the board changed.
local ROW_ENTERED = {
    edit = function(session) return session:startEdit() end,
    main = function(session) return session:discardEdit() end,
}

-- Shows another row of buttons in place of the one shown; only the row is repainted, unless the
-- board or the size of the window changed too, or changed is given. The window flashes when it
-- covers something else.
local function show_row(self, name, changed)
    local before = self.layout:rects()
    local resized, covers = self.layout:showRow(name)
    local entered = ROW_ENTERED[name]
    local board_changed = entered and entered(self.session)
    local whole = changed or board_changed or resized
    self:refresh(whole and self.layout:dirtyRect(before) or self.layout:rects().buttons, covers)
end

-- Ends editing with the position set up, and shows the main row again; nothing while the
-- position cannot be saved.
function ACTIONS.save(self)
    if self.session:saveEdit() then
        show_row(self, Rows.MAIN, true)
    end
end

-- What to ask before showing a row, for the rows that drop something: the main one, shown by the
-- editor's back, drops the position set up. Each gives the session's question, or nil.
local ROW_ASKS = {
    main = function(session) return session:discarding() end,
}

-- Shows another row of buttons, asking first when showing it drops something (see ROW_ASKS).
local function open_row(self, name)
    local asks = ROW_ASKS[name]
    local question = asks and asks(self.session)
    if not question then
        return show_row(self, name)
    end
    ask_before(self, I18n.t(question.text), name, function() show_row(self, name) end, "Discard")
end

local function tap_square(self, sq)
    repaint_if(self, self.session:tapSquare(sq).changed)
end

local function tap_chip(self, index)
    repaint_if(self, self.session:chooseContinuation(index))
end

-- A tap off the squares while a promotion waits for its piece cancels it, and does nothing else.
local function cancel_promotion(self)
    repaint_if(self, self.session:cancelPromotion())
end

-- Calls fn. A failure of the plugin must not stop the reading: it is logged, and closes the
-- window. Returns whether fn ran, and what it returned.
function Window:guard(name, fn, ...)
    local ok, result = pcall(fn, ...)
    if not ok then
        logger.err("chessboard:", name, "failed:", result)
        pcall(self.setOpen, self, false)
    end
    return ok, result
end

-- Runs what a tap does, and gives the book the part of the screen left to it after.
function Window:run(name, action, ...)
    if self:guard(name, action, self, ...) then
        self:fitReader()
    end
end

-- Runs what pressing a button does, from actions; while a promotion waits for its piece, any
-- button only cancels it.
function Window:pressButton(hit, actions)
    if self.session:isPromoting() then
        self:run("promotion", cancel_promotion)
    elseif actions[hit.button] then
        self:run(hit.button, actions[hit.button])
    end
end

-- True when the tap was on the window, so that the reader does not get it.
function Window:onTap(ges)
    -- What was tapped, before the drop: lifting the finger from the tile of the window minimized
    -- brings the window back, with something else under the finger.
    local hit = self.layout:hit(ges.pos.x, ges.pos.y, self.session:flipped())
    -- A tap is a finger lifted where it went down: it ends the touch that started it.
    self:drop(ges.pos)
    if not hit then
        self.area:toReader(ges)
        return false
    end
    if hit.square then
        self:run("square", tap_square, hit.square)
    elseif hit.chip then
        self:run("chip", tap_chip, hit.chip)
    elseif hit.opens and not self.session:isPromoting() then
        self:run(hit.button, open_row, hit.opens)
    else
        self:pressButton(hit, ACTIONS)
    end
    return true
end

-- A finger resting on the window: on a button with a hold action, it does it at once, without
-- waiting for the finger to be lifted.
function Window:hold(pos)
    local hit = self.layout:hit(pos.x, pos.y, self.session:flipped())
    if hit and HOLD_ACTIONS[hit.button] then
        self:pressButton(hit, HOLD_ACTIONS)
    end
end

-- Drags. KOReader splits one drag into several gestures: "touch" as soon as the finger goes down;
-- "hold" when it rests before moving, then "hold_pan" and "hold_release"; else "pan" while it
-- moves, and "swipe" (or "multiswipe", if it turned) or "pan_release" when it is lifted, depending
-- on how quick it was. A finger lifted without moving makes a "tap" instead.
-- The window keeps every gesture of a drag that started on it, so that none reaches the reader.
-- The drag starts at the touch, and not at the first "pan", which only comes after the finger has
-- moved some millimetres: so the move button is marked as soon as the finger is on it.

-- Where the finger went down, as the name of the field of the gesture that has it, for the
-- gestures that can start a drag. A swipe reports its start as its position.
local START_FIELD = {
    touch = "pos", hold = "pos", pan = "start_pos", swipe = "pos", multiswipe = "pos",
}

-- Where the finger was lifted, for the gestures that end a drag.
local LIFT_FIELD = {
    swipe = "end_pos", multiswipe = "end_pos", pan_release = "pos", hold_release = "pos",
}

local function point_of(ges, fields)
    local field = fields[ges.ges]
    return field and ges[field]
end

-- True when the gesture is part of a drag that started on the window: one it starts, or one going
-- on. While a promotion waits for its piece the window does not move.
function Window:ownsDrag(ges)
    local start = point_of(ges, START_FIELD)
    if start then
        return self.layout:startDrag(start.x, start.y, self.session:flipped(),
            self.session:isPromoting())
    end
    return self.layout:isDragging()
end

-- True when the gesture belongs to a drag of the window. The button held down to drag it is
-- marked once, when the drag starts, and not repainted again until the finger is lifted. A drag
-- that starts on the eye takes the window off the page until the finger is lifted.
function Window:onDrag(ges)
    local marked = self.layout:pressedButton()
    local hidden = self.layout:isHidden()
    local dividing = self.layout:isDividing()
    if not self:ownsDrag(ges) then
        self.area:toReader(ges)
        return false
    end
    if self.layout:isDividing() and not dividing then
        self:repaintDivider()
    end
    if self.layout:isHidden() and not hidden then
        self:refresh(self.layout:dirtyRect())
    end
    if ges.ges == "hold" then
        self:hold(ges.pos)
    end
    local lift = point_of(ges, LIFT_FIELD)
    local pressed = self.layout:pressedButton()
    if lift then
        self:drop(lift)
    elseif pressed ~= marked then
        self:repaintButton(pressed or marked)
    end
    return true
end

-- Tells how to move the window, after its move button was let go where it was.
local function hint_move()
    UIManager:show(InfoMessage:new{ text = I18n.t("Drag the cross of arrows to move the window."),
        timeout = HINT_SECONDS })
end

-- Ends the drag with the finger lifted at pos, if there is one. A window that moved is repainted
-- whole, in the old place and the new one, and so is one that was hidden; one held by its move
-- button and let go where it was loses its marks, and tells how it is moved.
--
-- A move uncovers the board and covers text at once. "flashui" leaves the driver to choose the
-- waveform, which may not clean the old place; "full", kept to the region, always cleans it.
function Window:drop(pos)
    local before = self.layout:rects()
    local hidden = self.layout:isHidden()
    local dividing = self.layout:isDividing()
    local moved, still, hint = self.layout:endDrag(pos.x, pos.y)
    if moved or hidden then
        local mode = self.layout:hasMoved(before) and "full" or "flashui"
        self:refreshAs(mode, self.layout:dirtyRect(before))
        self:fitReader()
    elseif still then
        self:refresh(self.layout:dirtyRect())
        if hint then
            hint_move()
        end
    elseif dividing then
        self:repaintDivider()
    end
end

-- The color button: a disc of the color of the pieces put, like the turn in the corner of the
-- board.
local function paint_color(bb, face, side, color, ink)
    Kit.side(bb, face, math.floor(side * 0.4), Theme.px(Theme.BUTTON.stroke), color, ink)
end

-- The file of the icon of a button: the one that swaps the book and the board points the way the
-- screen is split.
local function icon_name(id, axis)
    return (id == "swap" and axis == "x") and "swap-x" or id
end

-- The icon of a button, in ink; in the edit row, the pieces show in the color they are put in.
-- axis: the one the screen is split along. view is the session view.
local function paint_icon(bb, id, face, side, view, ink, axis)
    local piece = view.tool_pieces[id]
    if id == "color" then
        paint_color(bb, face, side, view.edit.color, ink)
    elseif piece then
        Kit.bitmap(bb, Theme.pieceIcon(piece, side), face)
    else
        Kit.mask(bb, Theme.iconMask(icon_name(id, axis), side), face, ink)
    end
end

-- Disabled by the layout (a size at its limit) or by the session (an arrow at the end of the line).
local function is_disabled(button, view)
    return not button.enabled or view.buttons[button.id] == false
end

-- How much lighter a button is drawn: when disabled, or when it is a tool not chosen; nil if not.
local function lightening(button, view)
    if is_disabled(button, view) then
        return Theme.BUTTON.disabled
    elseif view.unchosen[button.id] then
        return Theme.BUTTON.unchosen
    end
end

-- The buttons of the editor's tools, the pieces and the eraser, by id.
local TOOLS = {}
for _, id in ipairs(Session.toolButtons()) do
    TOOLS[id] = true
end

-- Whether a button is drawn bare, with no card: the upper ones (the color and the pieces of the
-- editor) and the editor's tools, so that the eraser looks like the pieces it goes with.
local function is_bare(button)
    return button.upper or TOOLS[button.id] or false
end

-- How a button looks: its card darker while it is held, lighter as lightening says, and bare.
local function look_of(button, pressed, view)
    return { down = button.id == pressed, dim = lightening(button, view), bare = is_bare(button) }
end

-- The side of the icons of the bare buttons of a row: the least that fits them all, so that the
-- eraser, in a taller cell under the board, is as big as the pieces above it.
local function bare_side(buttons)
    local side
    for _, button in ipairs(buttons) do
        if is_bare(button) then
            local each = Kit.iconSide(button.rect, true)
            side = math.min(side or each, each)
        end
    end
    return side
end

-- The sides of the icons of the buttons shown: bare, that of the bare ones (see bare_side), and
-- share, that of the card the others take, bigger in the main row of the floating window.
local function icon_sides(layout)
    local main = layout:shownRow() == Rows.MAIN and not layout:isSplit()
    return { bare = bare_side(layout:buttons()), share = main and Theme.BUTTON.main_icon or nil }
end

-- One button of the row, whole. view is the session view; sides: as icon_sides gives them.
local function paint_button(bb, button, layout, view, sides)
    local side = is_bare(button) and sides.bare or Kit.iconSide(button.rect, false, sides.share)
    local look = look_of(button, layout:pressedButton(), view)
    Kit.button(bb, button.rect, look, function(target, face, ink)
        paint_icon(target, button.id, face, side, view, ink, layout:splitAxis())
    end)
end

-- The inside of the window, within its thin frame.
local function inside_frame(rects)
    return Rect.inset(rects.window, Theme.px(Theme.SIZES.border))
end

-- The divider of the split screen: the ground of the window with a short grip in the middle, laid
-- along it; gray while held. The thin frame of the window is left as the line next to the book.
local function paint_divider(bb, rects, held)
    local style = Theme.DIVIDER
    local rect = geom(rects.divider):intersect(geom(inside_frame(rects)))
    Kit.fill(bb, rect, held and style.held or Theme.GRAY.row)
    local long, thick = Theme.px(style.grip_length), Theme.px(style.grip_width)
    local w, h = long, thick
    if rect.h > rect.w then
        w, h = thick, long
    end
    local x, y = Rect.centred(rect, w, h)
    Kit.fill(bb, { x = x, y = y, w = w, h = h }, style.grip)
end

-- Shows a part of the window just painted straight on the screen at once, without painting the
-- page again: the way KOReader's own buttons show a press (Button:_doFeedbackHighlight). A whole
-- repaint would make the mark wait for the page. The part lies on the window, so nothing of the
-- page is in it.
local function show_now(rect)
    UIManager:setDirty(nil, "fast", geom(rect))
    UIManager:forceRePaint()
end

-- The window held by its move button: a thick frame, so that it is seen to be what is dragged.
local function paint_lift(bb, rects)
    local lift, color = Theme.px(Theme.SIZES.lift), Theme.GRAY.frame
    if rects.divider then
        return Kit.frame(bb, rects.window, lift, color)
    end
    local border = Theme.px(Theme.SIZES.border)
    Kit.thicken(bb, rects.window, Kit.windowRadius(border), border, lift, color)
end

-- What the session shows, with the theme set to its look, light or dark, before painting it.
function Window:sessionView()
    local view = self.session:view()
    Theme.useDark(view.dark)
    return view
end

-- The window minimized: a tile with a knight, so that it reads as the chess board. Held, to be
-- dragged, its frame thickens as that of the window held by its move button.
local function paint_minimized(bb, rect, held)
    local style = Theme.MINIMIZED
    local radius = math.floor(rect.w * style.round + 0.5)
    local border = Theme.px(held and Theme.SIZES.lift or style.border)
    Kit.tile(bb, rect, radius, border, Theme.BUTTON.face, Theme.GRAY.frame)
    Kit.bitmap(bb, Theme.pieceIcon(style.knight, math.floor(rect.w * style.piece + 0.5)), rect)
end

-- Paints the button held down straight on the screen and shows it at once, with the frame of the
-- window held by it; minimized, the tile, held or let go.
function Window:repaintButton(id)
    local rects = self.layout:rects()
    local view = self:sessionView()
    if self.layout:mode() == "minimized" then
        paint_minimized(Screen.bb, rects.window, self.layout:pressedButton())
    else
        paint_button(Screen.bb, self.layout:button(id), self.layout, view, icon_sides(self.layout))
        paint_lift(Screen.bb, rects)
    end
    show_now(rects.window)
end

-- The divider, marked while held, the same way.
function Window:repaintDivider()
    local rects = self.layout:rects()
    self:sessionView()
    paint_divider(Screen.bb, rects, self.layout:isDividing())
    show_now(rects.divider)
end

-- The chips of a fork, each on its card. view is the session view.
local function paint_chips(bb, chips, view)
    for _, chip in ipairs(chips) do
        Kit.chip(bb, chip.rect, function(target, card, ink)
            Strip.paintChip(target, card, view.chips, chip.index, ink)
        end)
    end
end

-- The floating window: rounded corners, the page showing outside them, the strips of coordinates
-- following the top ones.
local function paint_floating_frame(bb, rects)
    local gray = Theme.GRAY
    local border = Theme.px(Theme.SIZES.border)
    local radius = Kit.windowRadius(border)
    Kit.tile(bb, rects.window, radius, border, gray.row, gray.frame)
    if rects.board_frame then
        Kit.roundedTop(bb, rects.board_frame, radius - border, gray.gutter)
    end
end

-- The split screen reaches the edges of the screen: square corners.
local function paint_split_frame(bb, rects)
    local gray = Theme.GRAY
    Kit.fill(bb, rects.window, gray.frame)
    -- The whole inside, so the gap between the board and the buttons too, when there is one.
    Kit.fill(bb, inside_frame(rects), gray.row)
    if rects.board_frame then
        Kit.fill(bb, rects.board_frame, gray.gutter)
    end
end

-- Called by ReaderView after it paints the page.
function Window:paintTo(bb)
    if not self.layout:isOpen() or self.layout:isHidden() then
        return
    end
    local rects = self.layout:rects()
    local view = self:sessionView()
    if self.layout:mode() == "minimized" then
        return paint_minimized(bb, rects.window, self.layout:pressedButton())
    end
    if rects.divider then
        paint_split_frame(bb, rects)
        paint_divider(bb, rects, self.layout:isDividing())
    else
        paint_floating_frame(bb, rects)
    end
    local strip = rects.notation
    if strip and view.edit then
        -- While editing, the strip holds the upper buttons of the edit row.
        Kit.fill(bb, strip, Theme.BUTTON.tray)
    elseif strip then
        Strip.paint(bb, self.layout:movesRoom(), self.session)
    end
    paint_chips(bb, self.layout:chips(), view)
    local pressed = self.layout:pressedButton()
    local sides = icon_sides(self.layout)
    for _, button in ipairs(self.layout:buttons()) do
        paint_button(bb, button, self.layout, view, sides)
    end
    Board.paint(bb, self.layout, view)
    if pressed then
        paint_lift(bb, rects)
    end
end

return Window
