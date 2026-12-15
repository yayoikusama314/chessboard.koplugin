-- The self-test scenario link (see selftest/runner.lua): what a diagram's link to lichess carries
-- is loaded on the board from the dialog of the link (E07). It finds a diagram seen from Black's
-- side, taps it, and loads it with the window closed; then, with a move played, asks first, Cancel
-- keeping the game and Load replacing it. It works in an EPUB and in a PDF, with links that carry
-- a position (Nunn's book) or the moves of a game.
local Device = require("device")
local Geom = require("ui/geometry")
local Helpers = require("selftest/helpers")
local I18n = require("i18n")
local LichessLink = require("model/lichesslink")
local Rules = require("chess/rules")

local answer_dialog = Helpers.answerDialog
local dialog_button = Helpers.dialogButton
local new_steps = Helpers.newSteps
local top_widget = Helpers.topWidget

local Screen = Device.screen

-- How far apart the points of the screen tried for the link are, in pixels.
local GRID = 8
-- How many pages from the first one the diagram is looked for in.
local PAGES = 40

local function is_wanted(url)
    local linked = LichessLink.read(url)
    return linked ~= nil and linked.color == "b"
end

-- The link at a point of the screen, as the reader would follow it on a tap there.
local function url_at(ui, x, y)
    local found = ui.link:getLinkFromGes({ pos = Geom:new{ x = x, y = y, w = 0, h = 0 } })
    local url = found and (ui.paging and found.link and found.link.uri or found.xpointer)
    return type(url) == "string" and url or nil
end

local function links_of(ui, page)
    return (ui.paging and ui.document:getPageLinks(page) or ui.document:getPageLinks(false)) or {}
end

-- The middle of the points of the screen whose link is url.
local function point_of(ui, url)
    local x0, y0, x1, y1
    for y = 0, Screen:getHeight() - 1, GRID do
        for x = 0, Screen:getWidth() - 1, GRID do
            if url_at(ui, x, y) == url then
                x0, y0 = math.min(x0 or x, x), math.min(y0 or y, y)
                x1, y1 = math.max(x1 or x, x), math.max(y1 or y, y)
            end
        end
    end
    return x0 and { x = math.floor((x0 + x1) / 2), y = math.floor((y0 + y1) / 2) }
end

-- Goes to the first page that shows a diagram linking to a position with Black to move (a link
-- can start at the foot of a page and its diagram show on the next one); returns its link and
-- the middle of the points that follow it.
local function goto_diagram(ui)
    local first = ui.paging and ui.paging.current_page or ui.document:getCurrentPage()
    for page = first, first + PAGES do
        if ui.paging then ui.paging:onGotoPage(page) else ui.rolling:onGotoPage(page) end
        for _, link in ipairs(links_of(ui, page)) do
            local point = link.uri and is_wanted(link.uri) and point_of(ui, link.uri)
            if point then
                return link.uri, point
            end
        end
    end
end

-- Whether the session's game is the one a link carries, at the position it shows.
local function is_loaded(session, linked)
    local data = session.game:line()
    return data.start == linked.start and #data.moves == #linked.moves
        and data.cursor == linked.shown
end

local function link(t, plugin)
    local ui, session = plugin.ui, plugin.session
    local steps, step = new_steps(plugin)
    local url, point, linked
    -- Two steps: the diagram is tapped, and the button of its link's dialog.
    local function load_diagram(shot)
        step(function()
            t:tap(point.x, point.y)
        end)
        step(function()
            t:shot(shot)
            t:check("the link's dialog shows the button",
                dialog_button(I18n.t("Load on the board")) ~= nil)
            answer_dialog(t, "Load on the board")
        end)
    end
    step(function()
        url, point = goto_diagram(ui)
        t:check("a tap on a diagram follows its link to a position seen from Black's side",
            point ~= nil, url)
        linked = LichessLink.read(url)
    end)
    load_diagram("dialog")
    step(function()
        t:shot("loaded")
        t:check("the window opens on the link's position, a new game, Black at the bottom",
            plugin.layout:isOpen() and is_loaded(session, linked) and session:flipped(),
            session.game:startFen())
        session.game:toEnd()
        assert(session.game:play(Rules.legalMoves(session.game:position())[1]))
        plugin:toggle()
    end)
    load_diagram("again")
    step(function()
        t:shot("asked")
        local loading = session:loading()
        t:check("with a move played, it asks first",
            top_widget().text == I18n.template(I18n.t(loading.text), loading.count),
            top_widget().text)
        answer_dialog(t, "Cancel")
    end)
    step(function()
        t:check("Cancel keeps the game, the window closed",
            session.game:size() == #linked.moves + 1 and not plugin.layout:isOpen())
    end)
    load_diagram("again_to_load")
    step(function()
        answer_dialog(t, "Load")
    end)
    step(function()
        t:shot("reloaded")
        t:check("Load replaces the game with the link's",
            plugin.layout:isOpen() and is_loaded(session, linked))
    end)
    return steps
end

return link
