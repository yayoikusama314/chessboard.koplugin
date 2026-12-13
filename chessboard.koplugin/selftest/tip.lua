-- The self-test scenario tip (see selftest/runner.lua).
local Helpers = require("selftest/helpers")
local I18n = require("i18n")
local PrefsFile = require("prefsfile")
local Tips = require("model/tips")

local answer_dialog = Helpers.answerDialog
local new_steps = Helpers.newSteps
local top_widget = Helpers.topWidget

-- The tip of playing a line from the book shows over the page while not seen, whatever the
-- preferences file says (the self-test never shows it by itself), until its only button
-- dismisses it, for good: it is saved in the preferences file at once.
local function tip(t, plugin)
    local steps, step = new_steps(plugin)
    step(function()
        plugin.tips = Tips.new()
        plugin:showTip()
    end)
    step(function()
        t:shot("tip")
        t:check("the tip shows", top_widget().text == I18n.t(Tips.new():next().text),
            top_widget().text)
        answer_dialog(t, "Got it")
    end)
    step(function()
        t:shot("dismissed")
        local saved = Tips.new()
        saved:use(PrefsFile.read().tips)
        t:check("dismissed, the tip is gone and saved as seen", top_widget() == plugin.ui
            and plugin.tips:next() == nil and saved:next() == nil)
        plugin:showTip()
        t:check("and it does not show again", top_widget() == plugin.ui)
    end)
    return steps
end

return tip
