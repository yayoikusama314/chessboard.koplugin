-- The self-test scenario minimize (see selftest/runner.lua).
local Device = require("device")
local Helpers = require("selftest/helpers")
local dump = require("dump")

local Screen = Device.screen
local new_steps = Helpers.newSteps
local reading_position = Helpers.readingPosition
local same_rect = Helpers.sameRect
local tap_buttons = Helpers.tapButtons
local tap_squares = Helpers.tapSquares

-- Issue #2: the minimize button leaves only a knight in the bottom right corner, out of the way of
-- the text; the page takes the taps around it, and a tap on it brings the window back as it was.
local function minimize(t, plugin)
    local layout, session = plugin.layout, plugin.session
    local steps, step = new_steps(plugin)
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
        t:check("the minimize button leaves the button in the corner",
            layout:mode() == "minimized")
        t:check("at the bottom right", corner.x + corner.w > Screen:getWidth() * 0.9
            and corner.y + corner.h > Screen:getHeight() * 0.9, dump(corner))
        t:repaintedOnce("minimizing repaints where the window was and the corner, once",
            layout:dirtyRect({ window = t.before }), "ui")
        t.place = reading_position(plugin.ui)
        t:tap(Screen:getWidth() * 0.9, Screen:getHeight() / 2)
    end)
    step(function()
        t:check("a tap where the window was turns the page",
            reading_position(plugin.ui) ~= t.place, t.place)
        t.repaints = {}
        t:tapRect(layout:rects().window)
    end)
    step(function()
        t:shot("restored")
        t:check("a tap on the corner brings the window back", layout:mode() == "normal")
        t:repaintedOnce("restoring repaints the corner and the window once, with a flash",
            layout:dirtyRect({ window = t.corner }), "flashui")
        t:check("in the same place and size", same_rect(layout:rects().window, t.before))
        t:check("with the same position and selection", dump(session:view()) == t.view)
        t:check("the main row shows", layout:shownRow() == "main")
        plugin:toggle()
    end)
    return steps
end

return minimize
