-- The tips shown once (model/tips.lua).
local Helper = require("helper")
local Tips = require("model/tips")
local eq, test = Helper.eq, Helper.test

-- Tips that have seen the given names.
local function seen(names)
    local tips = Tips.new()
    tips:use(names)
    return tips
end

test("with none seen, the tip of playing a line from the book shows", function()
    local tip = Tips.new():next()
    eq(tip.name, Tips.PLAY_MOVES)
    assert(tip.text:match("^Tip: play a line from the book\n\n"), tip.text)
    assert(tip.text:match("\"Play on the board\""), tip.text)
    eq(Tips.new():seen(), {})
end)

test("a tip dismissed does not show again", function()
    local tips = Tips.new()
    eq(tips:dismiss(Tips.PLAY_MOVES), true)
    eq(tips:next(), nil)
    eq(tips:seen(), { Tips.PLAY_MOVES })
    eq(tips:dismiss(Tips.PLAY_MOVES), false)
end)

test("the tips seen are taken up from their list", function()
    local tips = seen(Tips.new():seen())
    eq(tips:next().name, Tips.PLAY_MOVES)
    tips:dismiss(Tips.PLAY_MOVES)
    eq(seen(tips:seen()):next(), nil)
end)

test("names of tips not known are kept, and what is not a name is left out", function()
    eq(seen({ "later", 3, Tips.PLAY_MOVES, {} }):seen(), { "later", Tips.PLAY_MOVES })
    eq(seen({ "later" }):next().name, Tips.PLAY_MOVES)
    eq(seen("broken"):seen(), {})
    eq(seen(nil):seen(), {})
end)
