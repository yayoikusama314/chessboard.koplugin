-- The rows of buttons of the window (model/rows.lua): which buttons each row has, floating and
-- split, and which buttons show another row. Where they go is in layout_spec.lua.
local Helper = require("helper")
local Rows = require("model/rows")
local Split = require("model/split")
local eq, test = Helper.eq, Helper.test

test("H05 C2: only the buttons that show a row open one, and back always opens the main row",
    function()
        eq(Rows.openedBy("size"), "size")
        eq(Rows.openedBy("edit"), "edit")
        eq(Rows.openedBy("more"), "more")
        eq(Rows.openedBy("back"), Rows.MAIN)
        for _, id in ipairs({ "move", "flip", "close", "smaller", "bigger", "nothing" }) do
            eq(Rows.openedBy(id), nil, id)
        end
    end)

test("every row a button opens is a row under the board", function()
    for _, id in ipairs({ "size", "edit", "more", "back" }) do
        assert(Rows.floating(Rows.openedBy(id)), id)
    end
    eq(Rows.floating("nothing"), nil)
end)

test("the main row, by priority, and the editor's, read as a palette, show split; no other does",
    function()
        eq(Rows.split("main").navigation, { "fork", "backward", "forward" })
        eq(#Rows.split("edit").ids, 11)
        eq(Rows.split("edit").all, true)
        eq(Rows.split("main").order, Split.BY_PRIORITY)
        eq(Rows.split("edit").order, Split.READING)
        eq(Rows.split("main").all, nil)
        eq(Rows.split("size"), nil)
        eq(Rows.split("more"), nil)
    end)

test("each split row has every button of its navigation", function()
    for _, name in ipairs({ "main", "edit" }) do
        local row, ids = Rows.split(name), {}
        for _, id in ipairs(row.ids) do
            ids[id] = true
        end
        for _, id in ipairs(row.navigation) do
            assert(ids[id], name .. " lacks " .. id)
        end
    end
end)

test("a row counts its buttons, the upper ones included", function()
    eq(Rows.count("main"), 9)
    eq(Rows.count("size"), 3)
    eq(Rows.count("edit"), 14)
    eq(Rows.count("more"), 11)
end)

test("the spare button of a row is one of it, and another row has it too", function()
    local main = Rows.floating("main")
    eq(main.spare, "games")
    eq(main.right[#main.right], main.spare)
    eq(Rows.floating("more").above[1], main.spare)
    for _, name in ipairs({ "more", "size", "edit" }) do
        eq(Rows.floating(name).spare, nil, name)
    end
end)

test("the eye, move and minimize are in the editor's row floating too, where the main row has them,"
    .. " and not split", function()
        local main, edit = Rows.floating("main").left, Rows.floating("edit").left
        for i, id in ipairs({ Rows.PEEK, Rows.MOVE, Rows.MINIMIZE }) do
            eq({ main[i], edit[i] }, { id, id })
        end
        eq(#Rows.split("edit").ids, Rows.count("edit") - 3)
    end)

test("only the more row has two rows of buttons under the board", function()
    eq(Rows.lines("more"), 2)
    eq(Rows.lines("main"), 1)
    eq(Rows.lines("edit"), 1)
end)

test("only the color and the pieces of the editor are upper", function()
    eq(Rows.isUpper("edit", "color"), true)
    eq(Rows.isUpper("edit", "pawn"), true)
    eq(Rows.isUpper("edit", "clear"), false)
    eq(Rows.isUpper("main", "flip"), false)
end)

test("only the size buttons resize, one step each way", function()
    eq(Rows.resizeSteps("smaller"), -1)
    eq(Rows.resizeSteps("bigger"), 1)
    eq(Rows.resizeSteps("flip"), nil)
end)
