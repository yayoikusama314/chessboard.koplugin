-- The choices kept across books (model/preferences.lua, Layout:preferences): split or floating,
-- the size of the window, the edges of the screen kept free while split, and dark or light.
local Game = require("chess/game")
local Helper = require("helper")
local Layout = require("model/layout")
local Preferences = require("model/preferences")
local SIZES = require("model/sizes")
local News = require("model/news")
local Session = require("model/session")
local eq, test = Helper.eq, Helper.test

local PORTRAIT, BIG = { 632, 840 }, { 1072, 1448 }

local function new_layout(size)
    return Layout.new{ screen_w = size[1], screen_h = size[2],
        scale = Layout.scaleFor(size[1], size[2]), sizes = SIZES }
end

local function new_session()
    return Session.new(assert(Game.new()))
end

-- A layout and a session with every choice away from its default: split, the book second and
-- given more room, the floating board bigger, edges of the screen kept free, and dark.
local function chosen()
    local layout, session = new_layout(PORTRAIT), new_session()
    layout:resize(2)
    layout:setEdges(30, 45)
    layout:setSplit(true)
    layout:swapSplit()
    layout:moveDivider(-60)
    session:setDark(true)
    session:setGamesOrder("page")
    return layout, session
end

-- The choices of a table taken up by a new layout and session.
local function applied(prefs, size)
    local layout, session = new_layout(size or PORTRAIT), new_session()
    eq(Preferences.apply(prefs, layout, session), true)
    return layout, session
end

test("the preferences of a new window: floating, the book first, no edges kept, light", function()
    local layout = new_layout(PORTRAIT)
    eq(Preferences.of(layout, new_session()), {
        version = Preferences.VERSION,
        window = { split = false, text_first = true, text_share = 0.5,
            square_share = layout:squareSize() / PORTRAIT[1], edges = { top = 0, bottom = 0 } },
        dark = false,
        games_order = "recent",
    })
end)

test("the choices saved are taken up again, by a new layout and session", function()
    local layout, session = chosen()
    local prefs = Preferences.of(layout, session)
    local again, dark = applied(prefs)
    eq(Preferences.of(again, dark), prefs)
    eq(again:isSplit(), true)
    eq(again:isTextFirst(), false)
    eq(again:textLength(), layout:textLength())
    eq({ again:edges() }, { 30, 45 })
    eq(again:rects().window, layout:rects().window)
    eq({ dark:isDark(), dark:gamesOrder() }, { true, "page" })
end)

test("edges saved that are not whole pixels, 0 or more, are left as they were", function()
    for _, edges in ipairs({ { top = -5, bottom = 10 }, { top = 2.5, bottom = 0 },
        { top = "30", bottom = 0 }, { top = 30 }, "30" }) do
        local layout = applied({ version = Preferences.VERSION, window = { edges = edges } })
        eq({ layout:edges() }, { 0, 0 })
    end
end)

test("split, the size saved is the floating window's, and it comes back when it floats", function()
    local layout, session = chosen()
    local floating = new_layout(PORTRAIT)
    floating:resize(2)
    local again = applied(Preferences.of(layout, session))
    again:setSplit(false)
    eq(again:squareSize(), floating:squareSize())
end)

test("the size is a share of the short side, so it fits another screen", function()
    local layout = new_layout(PORTRAIT)
    layout:resize(2)
    local share = layout:squareSize() / PORTRAIT[1]
    local big = applied(Preferences.of(layout, new_session()), BIG)
    eq(big:squareSize(), math.floor(share * BIG[1] + 0.5))
end)

test("split on a turned screen, no size of the floating window is saved", function()
    local layout = new_layout(PORTRAIT)
    layout:setSplit(true)
    layout:setScreen(PORTRAIT[2], PORTRAIT[1])
    eq(layout:preferences().square_share, nil)
end)

test("nothing saved yet, the defaults stay", function()
    local layout, session = applied(nil)
    eq(Preferences.of(layout, session), Preferences.of(new_layout(PORTRAIT), new_session()))
end)

test("preferences of another version are not understood, and change nothing", function()
    local layout, session = chosen()
    local prefs = Preferences.of(layout, session)
    prefs.version = Preferences.VERSION + 1
    local fresh, light = new_layout(PORTRAIT), new_session()
    local ok, warning = Preferences.apply(prefs, fresh, light)
    eq(ok, nil)
    assert(warning:match("not understood"), warning)
    eq(Preferences.apply("broken", fresh, light), nil)
    eq(Preferences.of(fresh, light), Preferences.of(new_layout(PORTRAIT), new_session()))
end)

test("choices not understood are left as they are", function()
    local layout, session = applied({ version = Preferences.VERSION, dark = "yes",
        games_order = "name",
        window = { split = 1, text_first = "no", text_share = 3, square_share = -1 } })
    eq(Preferences.of(layout, session), Preferences.of(new_layout(PORTRAIT), new_session()))
end)

test("the book's share is kept within its limits", function()
    local layout = applied({ version = Preferences.VERSION,
        window = { split = true, text_share = 0.01 } })
    local least = new_layout(PORTRAIT)
    least:setSplit(true)
    least:moveDivider(-10000)
    eq(layout:textLength(), least:textLength())
end)

test("the version whose news were seen is saved, and taken up again", function()
    local layout, session, news = new_layout(PORTRAIT), new_session(), News.new("0.22.0")
    news:dismiss()
    local prefs = Preferences.of(layout, session, news)
    eq(prefs.news, "0.22.0")
    local again = News.new("0.22.0")
    eq(Preferences.apply(prefs, new_layout(PORTRAIT), new_session(), again), true)
    eq(again:pending(), nil)
end)

test("preferences saved before the news, the tips seen among them, show the news", function()
    local prefs = Preferences.of(new_layout(PORTRAIT), new_session())
    eq(prefs.news, nil)
    prefs.tips = { "play_moves" }
    local news = News.new("0.22.0")
    eq(Preferences.apply(prefs, new_layout(PORTRAIT), new_session(), news), true)
    eq(news:pending().version, "0.22.0")
    eq(Preferences.of(new_layout(PORTRAIT), new_session(), news).tips, nil)
end)
