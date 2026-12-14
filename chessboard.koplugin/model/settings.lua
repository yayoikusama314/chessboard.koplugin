-- The settings screen: a list of numbers, each with its label, changed in steps or written, and
-- saved together. Today the pixels kept free at the top and the bottom edges of the screen while
-- split (Layout:setEdges).
local Settings = {}
Settings.__index = Settings

-- The names of the settings.
Settings.TOP_EDGE, Settings.BOTTOM_EDGE = "top_edge", "bottom_edge"

-- How much the - and + buttons change a number, and how much they do when held.
Settings.STEP, Settings.BIG_STEP = 5, 25
-- The most of the short side of the screen an edge can keep free.
local MOST_EDGE_SHARE = 1 / 4

-- The i18n key of what is said when what is written is not a number the setting takes.
Settings.NOT_A_NUMBER = "Write a whole number from %1 to %2."

-- The settings of the edges of a screen while split, with the pixels kept now, in order; more than
-- a screen takes (kept on a bigger one) shows as its most.
local function edge_fields(screen_w, screen_h, top, bottom)
    local most = math.floor(math.min(screen_w, screen_h) * MOST_EDGE_SHARE)
    return {
        { name = Settings.TOP_EDGE, label = "Top margin (split screen)", unit = "px",
            value = math.min(top, most), default = 0, least = 0, most = most },
        { name = Settings.BOTTOM_EDGE, label = "Bottom margin (split screen)", unit = "px",
            value = math.min(bottom, most), default = 0, least = 0, most = most },
    }
end

-- The settings screen for a screen, with the pixels kept free at its top and its bottom edges
-- (Layout:edges).
function Settings.new(screen_w, screen_h, top, bottom)
    local self = setmetatable({ fields = edge_fields(screen_w, screen_h, top, bottom) }, Settings)
    self.saved = self:values()
    return self
end

local function field_of(self, name)
    for _, field in ipairs(self.fields) do
        if field.name == name then
            return field
        end
    end
    error("no setting " .. tostring(name))
end

-- Gives a setting a value within its limits; true when it changed.
local function set_value(field, value)
    value = math.max(field.least, math.min(field.most, value))
    if value == field.value then
        return false
    end
    field.value = value
    return true
end

-- The settings as the screen lists them, in order: { name, label (the i18n key), unit, value,
-- less, more (whether the - and + buttons can change it) }.
function Settings:rows()
    local rows = {}
    for i, field in ipairs(self.fields) do
        rows[i] = { name = field.name, label = field.label, unit = field.unit,
            value = field.value, less = field.value > field.least,
            more = field.value < field.most }
    end
    return rows
end

-- Changes a setting by some steps of Settings.STEP (big: of Settings.BIG_STEP), within its
-- limits. True when it changed.
function Settings:step(name, steps, big)
    local field = field_of(self, name)
    return set_value(field, field.value + steps * (big and Settings.BIG_STEP or Settings.STEP))
end

-- Gives a setting what was written for it. -> whether it changed | nil, the i18n key of
-- Settings.NOT_A_NUMBER, the least and the most it takes, when it is not a whole number between
-- them.
function Settings:write(name, text)
    local field = field_of(self, name)
    local value = tonumber((tostring(text):gsub("^%s+", ""):gsub("%s+$", "")))
    if not value or value ~= math.floor(value) or value < field.least or value > field.most then
        return nil, Settings.NOT_A_NUMBER, field.least, field.most
    end
    return set_value(field, value)
end

-- Gives every setting its default value. True when any changed.
function Settings:reset()
    local changed = false
    for _, field in ipairs(self.fields) do
        changed = set_value(field, field.default) or changed
    end
    return changed
end

-- The values, by name.
function Settings:values()
    local values = {}
    for _, field in ipairs(self.fields) do
        values[field.name] = field.value
    end
    return values
end

-- Whether any value is not the one saved last.
function Settings:isChanged()
    for name, value in pairs(self:values()) do
        if self.saved[name] ~= value then
            return true
        end
    end
    return false
end

-- Saves the values: they are the ones saved last now. -> the values, by name.
function Settings:save()
    self.saved = self:values()
    return self:values()
end

return Settings
