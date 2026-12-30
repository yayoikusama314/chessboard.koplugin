-- What each version brings, shown once after installing or updating: the news not seen yet, and
-- the last version whose news were seen, to keep among the preferences.
local News = {}
News.__index = News

-- Every version with news, newest first, each with its features and changes (i18n keys). The
-- news of the next release are added here as its features are done.
local RELEASES = {
    {
        version = "0.22.1",
        items = {
            "The board over the page has rounded corners, and its buttons more room at the sides.",
        },
    },
    {
        version = "0.22.0",
        items = {
            "Every game you play and every position you set up is now saved with the book: the new "
                .. "button with the books opens the list.",
            "Open the book again and the board is as you left it.",
            "Dark mode is now in the settings.",
            "The buttons under the three dots, in a new order, and those of the position editor "
                .. "are bigger.",
            "While you set up a position you can hide, move and minimize the board, to see the "
                .. "diagram you are copying.",
            "Lines selected in the book play in more cases: a variation by itself, comments in "
                .. "between, and more ways of writing the moves.",
            "Load a diagram on the board: in books whose diagrams link to lichess, tap the "
                .. "diagram and then \"Load on the board\".",
        },
    },
}

-- "0.22.0" -> { 0, 22, 0 }; nil when it is not a version.
local function numbers(version)
    if type(version) ~= "string" or not version:match("^%d+[%.%d]*$") then
        return nil
    end
    local parts = {}
    for part in version:gmatch("%d+") do
        parts[#parts + 1] = tonumber(part)
    end
    return parts
end

-- Whether version a comes before version b; a missing part counts as 0.
local function before(a, b)
    local x, y = numbers(a), numbers(b)
    for i = 1, math.max(#x, #y) do
        local m, n = x[i] or 0, y[i] or 0
        if m ~= n then
            return m < n
        end
    end
    return false
end

-- The news of the plugin at version (as _meta.lua gives it), none seen yet: a fresh install.
function News.new(version, releases)
    return setmetatable({ version = version, releases = releases or RELEASES }, News)
end

-- Takes as seen the news up to a version, as News:seen gives it; anything else is left out.
function News:use(seen)
    if numbers(seen) then
        self.seen_version = seen
    end
end

-- Whether the news of a release are to show: after the version seen and up to the one installed;
-- with none seen, those of the one installed.
local function shows(news, release)
    if before(news.version, release.version) then
        return false
    end
    if news.seen_version then
        return before(news.seen_version, release.version)
    end
    return not before(release.version, news.version)
end

-- -> nil (nothing new) | { version = the one installed, items = { i18n key, ... } }, newest first
function News:pending()
    if not numbers(self.version) then
        return nil
    end
    local items = {}
    for _, release in ipairs(self.releases) do
        if shows(self, release) then
            for _, item in ipairs(release.items) do
                items[#items + 1] = item
            end
        end
    end
    if #items > 0 then
        return { version = self.version, items = items }
    end
end

-- The news up to the version installed taken as seen. -> whether it was not before.
function News:dismiss()
    local changed = self.seen_version ~= self.version
    self.seen_version = self.version
    return changed
end

-- -> the last version whose news were seen | nil
function News:seen()
    return self.seen_version
end

return News
