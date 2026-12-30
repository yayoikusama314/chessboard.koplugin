-- The self-test scenario news (see selftest/runner.lua).
local Helpers = require("selftest/helpers")
local News = require("model/news")
local PrefsFile = require("prefsfile")

local answer_dialog = Helpers.answerDialog
local new_steps = Helpers.newSteps
local top_widget = Helpers.topWidget

local VERSION = "0.22.0" -- one with news, as the one installed may have none

-- The news of that version, as on a fresh install whatever the preferences file says, do
-- not show with the book alone; they show over the board once opened, until their only button
-- dismisses them for good: the version is saved as seen in the preferences file at once, and
-- opening the board again shows none.
local function news(t, plugin)
    local steps, step = new_steps(plugin)
    step(function()
        plugin.hides_news = false
        plugin.news = News.new(VERSION)
        t:check("the book alone shows no news", top_widget() == plugin.ui)
        plugin:toggle()
    end)
    step(function()
        t:shot("news")
        local pending = News.new(VERSION):pending()
        t:check("the board opened shows the news of " .. VERSION, plugin.layout:isOpen()
            and top_widget().text == plugin.newsText(pending), top_widget().text)
        answer_dialog(t, "Got it")
    end)
    step(function()
        t:shot("dismissed")
        local saved = News.new(VERSION)
        saved:use(PrefsFile.read().news)
        t:check("dismissed, the news are gone and saved as seen", top_widget() == plugin.ui
            and plugin.news:pending() == nil and saved:pending() == nil)
        plugin:toggle()
        plugin:toggle()
        t:check("and opening the board again shows none", plugin.layout:isOpen()
            and top_widget() == plugin.ui)
    end)
    return steps
end

return news
