-- The self-test scenario tip (see selftest/runner.lua).
local Helpers = require("selftest/helpers")
local I18n = require("i18n")
local PrefsFile = require("prefsfile")
local Tips = require("model/tips")

local answer_dialog = Helpers.answerDialog
local new_steps = Helpers.newSteps
local top_widget = Helpers.topWidget

-- The tip of playing a line from the book, not seen yet whatever the preferences file says, does
-- not show with the book alone; it shows over the board once opened, until its only button
-- dismisses it for good: it is saved in the preferences file at once, and opening the board again
-- shows none.
local function tip(t, plugin)
    local steps, step = new_steps(plugin)
    step(function()
        plugin.hides_tips = false
        plugin.tips = Tips.new()
        t:check("the book alone shows no tip", top_widget() == plugin.ui)
        plugin:toggle()
    end)
    step(function()
        t:shot("tip")
        t:check("the board opened shows the tip", plugin.layout:isOpen()
            and top_widget().text == I18n.t(Tips.new():next().text), top_widget().text)
        answer_dialog(t, "Got it")
    end)
    step(function()
        t:shot("dismissed")
        local saved = Tips.new()
        saved:use(PrefsFile.read().tips)
        t:check("dismissed, the tip is gone and saved as seen", top_widget() == plugin.ui
            and plugin.tips:next() == nil and saved:next() == nil)
        plugin:toggle()
        plugin:toggle()
        t:check("and opening the board again shows none", plugin.layout:isOpen()
            and top_widget() == plugin.ui)
    end)
    return steps
end

return tip
