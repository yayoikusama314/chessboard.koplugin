-- The self-test scenario dark (see selftest/runner.lua).
local Helpers = require("selftest/helpers")
local I18n = require("i18n")

local RUY_LOPEZ = Helpers.RUY_LOPEZ
local answer_dialog = Helpers.answerDialog
local dialog_button = Helpers.dialogButton
local new_steps = Helpers.newSteps
local set_dark = Helpers.setDark
local tap_buttons = Helpers.tapButtons
local tap_squares = Helpers.tapSquares

-- Whether the piece buttons of the editor show White's pieces, whatever the color chosen.
local function palette_white(session)
    local pieces = session:view().tool_pieces
    return pieces.king == "K" and pieces.pawn == "P"
end

-- The window drawn dark: playing, a selected piece, the editor with each color chosen, floating
-- and split, its pieces always White's on the ground of the rows; and light again, the editor with
-- the other color chosen. The color the editor starts with is the side to move, which the editor
-- floating left to Black.
local function dark(t, plugin)
    local session = plugin.session
    local steps, step = new_steps(plugin)
    local function editor_shot(name, color)
        t:shot(name)
        t:check(name .. ", " .. color .. " chosen, the palette shows White's pieces",
            session:view().edit.color == color and palette_white(session),
            session:view().edit.color)
    end
    step(function() plugin:toggle() end)
    step(function()
        tap_squares(t, plugin, unpack(RUY_LOPEZ, 1, 12))
        tap_buttons(t, plugin, "more", "settings")
    end)
    step(function()
        answer_dialog(t, "Off")
    end)
    step(function()
        t:shot("settings")
        t:check("dark mode is on, not taken up until it is saved",
            dialog_button(I18n.t("On")) ~= nil and not session:isDark())
        answer_dialog(t, "Save")
    end)
    step(function()
        t:check("saved, the window is drawn dark", session:isDark())
        tap_buttons(t, plugin, "back")
        tap_squares(t, plugin, "f3")
    end)
    step(function()
        t:shot("dark")
        tap_squares(t, plugin, "f3")
        tap_buttons(t, plugin, "more", "edit")
    end)
    step(function()
        editor_shot("editor", "w")
        tap_buttons(t, plugin, "color", "queen")
    end)
    step(function()
        editor_shot("editor_black", "b")
        tap_buttons(t, plugin, "save", "more", "split")
    end)
    step(function()
        t:shot("split")
        t:check("split, the window is still dark", session:isDark())
        tap_buttons(t, plugin, "edit")
    end)
    step(function()
        editor_shot("split_editor", "b")
        tap_buttons(t, plugin, "color", "queen")
    end)
    step(function()
        editor_shot("split_editor_white", "w")
        tap_buttons(t, plugin, "save")
        set_dark(plugin, false)
    end)
    step(function()
        t:shot("light")
        tap_buttons(t, plugin, "edit", "color", "queen")
    end)
    step(function()
        editor_shot("split_editor_light", "b")
        tap_buttons(t, plugin, "save", "float")
        plugin:toggle()
    end)
    return steps
end

return dark
