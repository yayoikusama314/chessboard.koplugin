-- What each version brings, shown once after installing or updating (model/news.lua).
local Helper = require("helper")
local News = require("model/news")
local eq, test = Helper.eq, Helper.test

-- Three versions with news, newest first; 0.3.0 had none.
local RELEASES = {
    { version = "0.10.0", items = { "ten a", "ten b" } },
    { version = "0.4.1", items = { "four" } },
    { version = "0.2.0", items = { "two" } },
}

-- The news of version, with the given version seen (none when nil).
local function news(version, seen)
    local result = News.new(version, RELEASES)
    result:use(seen)
    return result
end

test("a fresh install shows only the news of the version installed", function()
    eq(news("0.10.0"):pending(), { version = "0.10.0", items = { "ten a", "ten b" } })
    eq(news("0.4.1"):pending(), { version = "0.4.1", items = { "four" } })
    eq(news("0.4.1"):seen(), nil)
end)

test("an update shows the news of every version since the one seen, newest first", function()
    eq(news("0.10.0", "0.2.0"):pending(),
        { version = "0.10.0", items = { "ten a", "ten b", "four" } })
    eq(news("0.10.0", "0.1.9"):pending().items, { "ten a", "ten b", "four", "two" })
    eq(news("0.10.0", "0.4.1"):pending().items, { "ten a", "ten b" })
end)

test("versions are compared by their numbers, not as text", function()
    eq(news("0.10.0", "0.9.0"):pending().items, { "ten a", "ten b" })
    eq(news("0.4.1", "0.4"):pending().items, { "four" })
    eq(news("0.4.1", "0.4.1.0"):pending(), nil)
end)

test("a version with no news shows nothing", function()
    eq(news("0.3.0"):pending(), nil)
    eq(news("0.3.0", "0.2.0"):pending(), nil)
    eq(news("0.4.0", "0.2.0"):pending(), nil)
end)

test("news dismissed do not show again until a newer version", function()
    local seen = news("0.4.1", "0.2.0")
    eq(seen:dismiss(), true)
    eq(seen:pending(), nil)
    eq(seen:seen(), "0.4.1")
    eq(seen:dismiss(), false)
    eq(news("0.10.0", seen:seen()):pending().items, { "ten a", "ten b" })
end)

test("a version seen newer than the one installed shows nothing", function()
    eq(news("0.4.1", "0.10.0"):pending(), nil)
end)

test("what is not a version is left out", function()
    eq(news("0.10.0", { "0.2.0" }):seen(), nil)
    eq(news("0.10.0", "new"):seen(), nil)
    eq(news("0.10.0", "0.2.0-beta"):pending().items, { "ten a", "ten b" })
    eq(news(nil, "0.2.0"):pending(), nil)
end)

test("the news of the plugin are of versions up to the one in _meta.lua", function()
    local meta = assert(io.open(Helper.dir .. "/../chessboard.koplugin/_meta.lua")):read("*a")
    local version = assert(meta:match('version = "([%d%.]+)"'))
    local news = News.new(version)
    news:use("0.0.0")
    assert(news:pending(), "no news up to " .. version)
    local newest = News.new("999.0.0")
    newest:use(version)
    eq(newest:pending(), nil)
end)
