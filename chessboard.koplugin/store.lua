-- Reads and writes what is kept with each book (model/state.lua) in the settings KOReader keeps for
-- it, under a key of the plugin.
local Store = {}

local KEY = "chessboard"

-- The table saved last with a book, or nil when there is none.
function Store.read(doc_settings)
    return doc_settings:readSetting(KEY)
end

-- Leaves the table in the settings of the book; KOReader writes them to the file.
function Store.write(doc_settings, state)
    doc_settings:saveSetting(KEY, state)
end

-- Forgets what is kept with a book.
function Store.forget(doc_settings)
    doc_settings:delSetting(KEY)
end

return Store
