-- The choices kept across books, in the plugin's own preferences file: the window split or
-- floating and its size (Layout:preferences), the window drawn dark or light, the order of the
-- list of games, and the last version whose news were seen (model/news.lua). A plain
-- table, to save and to read back.
local Preferences = {}

Preferences.VERSION = 1

-- The choices of a layout and a session, and the news seen when news are given, to save.
function Preferences.of(layout, session, news)
    return {
        version = Preferences.VERSION,
        window = layout:preferences(),
        dark = session:isDark(),
        games_order = session:gamesOrder(),
        news = news and news:seen(),
    }
end

-- Takes up on a new layout and session, and news when given, the choices of a table of
-- Preferences.of; nil (nothing saved yet) leaves them as they are. -> true | nil, warning when the
-- table is not understood.
function Preferences.apply(prefs, layout, session, news)
    if prefs == nil then
        return true
    end
    if type(prefs) ~= "table" or prefs.version ~= Preferences.VERSION then
        return nil, "preferences not understood: " .. tostring(type(prefs) == "table"
            and prefs.version or prefs)
    end
    if type(prefs.window) == "table" then
        layout:usePreferences(prefs.window)
    end
    if type(prefs.dark) == "boolean" then
        session:setDark(prefs.dark)
    end
    session:setGamesOrder(prefs.games_order)
    if news then
        news:use(prefs.news)
    end
    return true
end

return Preferences
