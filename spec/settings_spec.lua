-- The settings screen (model/settings.lua): the margins kept at the screen's edges while split.
local Helper = require("helper")
local Settings = require("model/settings")
local eq, test = Helper.eq, Helper.test

local DARK, TOP, BOTTOM = Settings.DARK, Settings.TOP_EDGE, Settings.BOTTOM_EDGE
-- Where the margins are in the list.
local TOP_ROW, BOTTOM_ROW = 2, 3
-- On the emulator's screen, an edge keeps at most a quarter of its short side.
local W, H, MOST = 632, 840, 158

local function new(top, bottom, dark)
    return Settings.new(W, H, top or 0, bottom or 0, dark or false)
end

local function value_of(settings, name)
    return settings:values()[name]
end

test("the screen lists dark mode, a switch, as it is now", function()
    eq(new(0, 0, true):rows()[1], { name = DARK, label = "Dark mode", switch = true, value = true })
end)

test("a switch is turned on and off, and is a change until it is as saved", function()
    local settings = new()
    eq(settings:toggle(DARK), true)
    eq(value_of(settings, DARK), true)
    eq(settings:isChanged(), true)
    eq(settings:toggle(DARK), true)
    eq(settings:isChanged(), false)
end)

test("the screen lists the top and the bottom margins, with the pixels kept now", function()
    local rows = new(10, 40):rows()
    eq(#rows, 3)
    eq(rows[TOP_ROW], { name = TOP, label = "Top margin (split screen)", unit = "px", value = 10,
        less = true, more = true })
    eq(rows[BOTTOM_ROW].name, BOTTOM)
    eq(rows[BOTTOM_ROW].label, "Bottom margin (split screen)")
    eq(rows[BOTTOM_ROW].value, 40)
end)

test("- and + change a margin by a step, a big one when held, within its limits", function()
    local settings = new()
    eq(settings:rows()[TOP_ROW].less, false)
    eq(settings:step(TOP, -1), false)
    eq(settings:step(TOP, 1), true)
    eq(value_of(settings, TOP), Settings.STEP)
    eq(settings:step(TOP, 1, true), true)
    eq(value_of(settings, TOP), Settings.STEP + Settings.BIG_STEP)
    eq(settings:step(TOP, 100), true)
    eq(value_of(settings, TOP), MOST)
    eq(settings:rows()[TOP_ROW].more, false)
    eq(settings:step(TOP, 1), false)
end)

test("a margin can be written, a whole number within its limits", function()
    local settings = new()
    eq(settings:write(BOTTOM, " 42 "), true)
    eq(value_of(settings, BOTTOM), 42)
    eq(settings:write(BOTTOM, "42"), false)
    for _, text in ipairs({ "", "abc", "4.5", "-1", tostring(MOST + 1) }) do
        eq({ settings:write(BOTTOM, text) }, { nil, Settings.NOT_A_NUMBER, 0, MOST }, text)
    end
    eq(value_of(settings, BOTTOM), 42)
end)

test("the default values are light and none kept", function()
    local settings = new(30, 45, true)
    eq(settings:reset(), true)
    eq(settings:values(), { [DARK] = false, [TOP] = 0, [BOTTOM] = 0 })
    eq(settings:reset(), false)
end)

test("the screen knows whether anything changed since saved, and saving gives the values",
    function()
        local settings = new(30, 45)
        eq(settings:isChanged(), false)
        settings:step(BOTTOM, 1)
        eq(settings:isChanged(), true)
        settings:step(BOTTOM, -1)
        eq(settings:isChanged(), false)
        settings:reset()
        eq(settings:save(), { [DARK] = false, [TOP] = 0, [BOTTOM] = 0 })
        eq(settings:isChanged(), false)
    end)

test("more than the screen takes, kept on a bigger one, shows as its most", function()
    eq(value_of(new(500, 0), TOP), MOST)
end)

test("a setting not known is a programming error", function()
    eq(pcall(new().step, new(), "left_edge", 1), false)
end)
