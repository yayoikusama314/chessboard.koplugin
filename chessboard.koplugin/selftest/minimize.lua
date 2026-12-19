-- The self-test scenario minimize (see selftest/runner.lua).
local Device = require("device")
local Helpers = require("selftest/helpers")
local dump = require("dump")

local Screen = Device.screen
local center = Helpers.center
local new_steps = Helpers.newSteps
local offset = Helpers.offset
local reading_position = Helpers.readingPosition
local same_rect = Helpers.sameRect
local set_dark = Helpers.setDark
local tap_buttons = Helpers.tapButtons
local tap_squares = Helpers.tapSquares
local top_widget = Helpers.topWidget

-- How far the tile is dragged, up and to the left.
local DRAG_X, DRAG_Y = -250, -300

-- Issue #2: the minimize button leaves only a knight in the bottom right corner, over the status
-- bar, out of the way of the text; the page takes the taps around it, a drag takes it elsewhere,
-- and a tap on it brings the window back as it was.
local function minimize(t, plugin)
    local layout, session = plugin.layout, plugin.session
    local steps, step = new_steps(plugin)
    -- Checks that the tap on the tile at rect marked it at once and then brought the window back,
    -- with a flash.
    local function restored(rect)
        local r = t.repaints
        t:check("a tap on the tile brings the window back", layout:mode() == "normal")
        t:check("marking the tile, then repainting it and the window once, with a flash",
            #r == 2 and r[1].refresh == "fast" and r[2].refresh == "flashui"
            and same_rect(r[2], layout:dirtyRect({ window = rect })), #r)
        t:check("in the same place and size", same_rect(layout:rects().window, t.before))
    end
    step(function()
        plugin:toggle()
        tap_squares(t, plugin, "e2", "e4", "g8")
    end)
    step(function()
        t:shot("open")
        t.before = layout:rects().window
        t.view = dump(session:view())
        t:watchRepaints()
        tap_buttons(t, plugin, "minimize")
    end)
    step(function()
        t:shot("minimized")
        local corner = layout:rects().window
        t.corner = corner
        t:check("the minimize button leaves the tile in the corner",
            layout:mode() == "minimized")
        t:check("at the bottom right", corner.x + corner.w > Screen:getWidth() * 0.9
            and corner.y + corner.h > Screen:getHeight() * 0.9, dump(corner))
        local view = plugin.ui.view
        local bar = view.footer_visible and view.footer:getHeight() or 0
        t:check("over the reader's status bar", bar > 0
            and corner.y + corner.h <= Screen:getHeight() - bar, bar)
        t:repaintedOnce("minimizing repaints where the window was and the corner, once",
            layout:dirtyRect({ window = t.before }), "ui")
        t.place = reading_position(plugin.ui)
        t:tap(Screen:getWidth() * 0.9, Screen:getHeight() / 2)
    end)
    step(function()
        t:check("a tap where the window was turns the page",
            reading_position(plugin.ui) ~= t.place, t.place)
        local from = center(t.corner)
        t:drag(from, offset(from, -DRAG_X, -DRAG_Y), "pan_release")
    end)
    step(function()
        t:check("dragged against its corner, the tile stays, with no hint on moving the window",
            layout:mode() == "minimized" and same_rect(layout:rects().window, t.corner)
            and top_widget() == plugin.ui)
        local from = center(t.corner)
        t:drag(from, offset(from, DRAG_X, DRAG_Y), "pan_release")
    end)
    step(function()
        t:shot("dragged")
        local tile = layout:rects().window
        t.dragged = tile
        t:check("a drag takes the tile elsewhere, still minimized", layout:mode() == "minimized"
            and tile.x == t.corner.x + DRAG_X and tile.y == t.corner.y + DRAG_Y, dump(tile))
        t.repaints = {}
        t:tapRect(tile)
    end)
    step(function()
        t:shot("restored")
        restored(t.dragged)
        t:check("with the same position and selection", dump(session:view()) == t.view)
        t:check("the main row shows", layout:shownRow() == "main")
        set_dark(plugin, true)
        tap_buttons(t, plugin, "minimize")
    end)
    step(function()
        t:shot("minimized_dark")
        t:check("minimized again, the tile is where it was dragged",
            same_rect(layout:rects().window, t.dragged))
        local tile = center(layout:rects().window)
        t:drag(tile, offset(tile, 2, 1), "hold")
    end)
    step(function()
        t:check("held and let go on the tile, it brings the window back too",
            layout:mode() == "normal")
        set_dark(plugin, false)
        plugin:toggle()
    end)
    return steps
end

return minimize
