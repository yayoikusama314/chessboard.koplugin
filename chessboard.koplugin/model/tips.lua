-- The tips shown once, when a book is first opened with a version that brings them: the next one
-- to show, and those seen, as a plain list of names to keep among the preferences.
local Tips = {}
Tips.__index = Tips

Tips.PLAY_MOVES = "play_moves"

-- Every tip, in the order they show, with its text (the i18n key).
local ALL = {
    {
        name = Tips.PLAY_MOVES,
        text = "Tip: play a line from the book\n\n"
            .. "Select the moves of a line in the text, as you would to highlight them, and tap "
            .. "\"Play on the board\" in the menu that appears. The moves are played from the "
            .. "position on the board, and the board opens to show the position after them.\n\n"
            .. "It works in EPUB books, and in PDF or DjVu books that have a text layer. If a "
            .. "move can't be played, none of them is, and a message says which one.",
    },
}

-- No tip seen yet.
function Tips.new()
    return setmetatable({ seen_names = {} }, Tips)
end

-- Takes as seen the names of a list of Tips:seen; anything else is left out. Names of tips this
-- version does not know are kept, for a newer one.
function Tips:use(names)
    if type(names) ~= "table" then
        return
    end
    for _, name in ipairs(names) do
        if type(name) == "string" then
            self.seen_names[name] = true
        end
    end
end

-- -> nil (every tip seen) | { name, text }
function Tips:next()
    for _, tip in ipairs(ALL) do
        if not self.seen_names[tip.name] then
            return tip
        end
    end
end

-- -> whether it was not seen before.
function Tips:dismiss(name)
    local changed = not self.seen_names[name]
    self.seen_names[name] = true
    return changed
end

-- -> the names of the tips seen, sorted.
function Tips:seen()
    local names = {}
    for name in pairs(self.seen_names) do
        names[#names + 1] = name
    end
    table.sort(names)
    return names
end

return Tips
