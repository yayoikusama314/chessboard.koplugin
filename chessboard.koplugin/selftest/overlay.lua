-- The self-test scenario overlay (see selftest/runner.lua): issue #1, the board split under
-- another plugin's view module that paints at the foot of the whole screen, as Bookends does its
-- status line. The bottom margin set in the settings screen leaves it room, cleared to the page's
-- white.
local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Helpers = require("selftest/helpers")
local UIManager = require("ui/uimanager")

local Screen = Device.screen
local answer_dialog = Helpers.answerDialog
local dialog_buttons = Helpers.dialogButtons
local grab = Helpers.grab
local input_dialog = Helpers.inputDialog
local new_steps = Helpers.newSteps
local square_view = Helpers.squareView
local tap_buttons = Helpers.tapButtons
local tap_squares = Helpers.tapSquares
local top_widget = Helpers.topWidget

-- The part of the screen's height the other plugin paints at its foot, as high as KOReader's
-- status bar tap zone (DTAP_ZONE_MINIBAR).
local FOOT_SHARE = 1 / 13

local function foot()
    local w, h = Screen:getWidth(), Screen:getHeight()
    local band_h = math.floor(h * FOOT_SHARE)
    return { x = 0, y = h - band_h, w = w, h = band_h }
end

-- A view module that paints a black band at the foot of the screen, over whatever is there.
local function other_module()
    return {
        paintTo = function(_, bb, x, y)
            local band = foot()
            bb:paintRect(x + band.x, y + band.y, band.w, band.h, Blitbuffer.COLOR_BLACK)
        end,
    }
end

-- Makes the view paint the other module right after the board, as it happened in issue #1.
-- The view paints its modules in the order pairs gives them, which changes from run to run, and
-- does not use their names: a list gives the order. The modules it had are returned.
local function paint_after_board(view)
    local modules = view.view_modules
    view.view_modules = { modules.chessboard, other_module() }
    return modules
end

-- How many pixels of a rect are not of a gray (0 black, 255 white).
local function not_of(rect, gray)
    local count = 0
    for _, value in ipairs(grab(rect)) do
        if value ~= gray then
            count = count + 1
        end
    end
    return count
end

local BLACK, WHITE = 0, 255

local function repaint_reader(ui)
    UIManager:setDirty(ui.dialog, "full")
end

-- The lowest button of the dialog shown whose text is label: the one of the last setting.
local function lowest_button(label)
    local lowest
    for _, button in ipairs(dialog_buttons(label)) do
        if not lowest or button.dimen.y > lowest.dimen.y then
            lowest = button
        end
    end
    return lowest
end

local function overlay(t, plugin)
    local ui, layout = plugin.ui, plugin.layout
    local steps, step = new_steps(plugin)
    step(function()
        plugin:toggle()
        tap_buttons(t, plugin, "more", "split")
    end)
    step(function()
        t.view_modules = paint_after_board(ui.view)
        repaint_reader(ui)
    end)
    step(function()
        t:shot("other_module")
        local window = layout:rects().window
        t:check("without a margin, the other module paints over the foot of the board",
            window.y + window.h == Screen:getHeight() and not_of(foot(), BLACK) == 0)
        ui.view.view_modules = t.view_modules
        tap_buttons(t, plugin, "settings")
    end)
    step(function()
        t:shot("settings")
        t:check("split, the gear in the drawer opens the settings screen, both margins at 0",
            #dialog_buttons("0 px") == 2, tostring(top_widget()))
        t:tapRect(lowest_button("0 px").dimen)
    end)
    step(function()
        t:shot("keyboard")
        input_dialog():setInputText(tostring(foot().h))
        answer_dialog(t, "OK")
    end)
    step(function()
        t:shot("written")
        t:check("the bottom margin written shows", lowest_button(foot().h .. " px") ~= nil)
        answer_dialog(t, "Save")
    end)
    step(function()
        t:shot("saved")
        local window = layout:rects().window
        t:check("saved, the board's part ends above the bottom margin",
            window.y + window.h == foot().y, (window.y + window.h) .. " " .. foot().y)
        local free = layout:freeRects()
        t:check("and the band kept free is the page's white", #free == 1
            and not_of(free[1], WHITE) == 0, #free .. " bands")
        paint_after_board(ui.view)
        repaint_reader(ui)
    end)
    step(function()
        t:shot("other_module_margin")
        t:check("the other module's band shows whole under the board", not_of(foot(), BLACK) == 0)
        tap_squares(t, plugin, "g1")
    end)
    step(function()
        t:check("a tap on the first rank reaches the board",
            square_view(plugin, "g1").marks.selected == true)
        ui.view.view_modules = t.view_modules
        layout:setEdges(0, 0)
        tap_buttons(t, plugin, "float")
        plugin:toggle()
    end)
    return steps
end

return overlay
