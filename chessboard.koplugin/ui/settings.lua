-- The settings screen: paints the list of model/settings.lua, a row for each setting with its
-- label and a button that turns it on or off, or, for a number, - and + and the value between them
-- (tapped, it is written with the keyboard), and the
-- buttons to go back to the default values, to cancel and to save.
--
-- Built as KOReader's DoubleSpinWidget: a FocusManager made again whole each time it changes.
local Blitbuffer = require("ffi/blitbuffer")
local Button = require("ui/widget/button")
local ButtonTable = require("ui/widget/buttontable")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local FocusManager = require("ui/widget/focusmanager")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local I18n = require("i18n")
local InfoMessage = require("ui/widget/infomessage")
local InputDialog = require("ui/widget/inputdialog")
local LeftContainer = require("ui/widget/container/leftcontainer")
local MovableContainer = require("ui/widget/container/movablecontainer")
local Size = require("ui/size")
local TextBoxWidget = require("ui/widget/textboxwidget")
local Theme = require("ui/theme")
local TitleBar = require("ui/widget/titlebar")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local WidgetContainer = require("ui/widget/container/widgetcontainer")

local Screen = Device.screen

local SettingsScreen = FocusManager:extend{
    settings = nil, -- model/settings.lua
    on_save = nil, -- called with the values saved, by name
}

function SettingsScreen:init()
    local sizes = Theme.SETTINGS
    self.width = math.floor(math.min(Screen:getWidth(), Screen:getHeight()) * sizes.width_share)
    self.step_width = Theme.px(sizes.step_width)
    self.value_width = Theme.px(sizes.value_width)
    self.gap = Theme.px(sizes.gap)
    self.face = Font:getFace("cfont")
    if Device:hasKeys() then
        self.key_events.Close = { { Device.input.group.Back } }
    end
    if Device:isTouchDevice() then
        self.ges_events.TapClose = { GestureRange:new{ ges = "tap",
            range = Geom:new{ w = Screen:getWidth(), h = Screen:getHeight() } } }
    end
    self:update()
end

-- Makes the screen again for the settings as they are now.
function SettingsScreen:changed(changed)
    if changed then
        self:update()
    end
end

-- Asks for a value with the keyboard; one the setting does not take is said, and left out.
function SettingsScreen:write(row)
    local dialog
    dialog = InputDialog:new{
        title = I18n.t(row.label),
        input = tostring(row.value),
        input_type = "number",
        buttons = { {
            { text = I18n.t("Cancel"), id = "close",
                callback = function() UIManager:close(dialog) end },
            { text = I18n.t("OK"), is_enter_default = true, callback = function()
                local changed, err, least, most = self.settings:write(row.name,
                    dialog:getInputText())
                if err then
                    UIManager:show(InfoMessage:new{ text = I18n.template(err, least, most) })
                    return
                end
                UIManager:close(dialog)
                self:changed(changed)
            end },
        } },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

-- A button of the row of a setting, that it may be tapped on whether or not it can act.
function SettingsScreen:button(text, width, enabled, callback, hold_callback)
    return Button:new{ text = text, width = width, enabled = enabled, callback = callback,
        hold_callback = hold_callback, show_parent = self }
end

-- The - or + button of a setting: a step at a time, a big step when held.
function SettingsScreen:stepButton(row, text, steps, enabled)
    local settings = self.settings
    return self:button(text, self.step_width, enabled,
        function() self:changed(settings:step(row.name, steps)) end,
        function() self:changed(settings:step(row.name, steps, true)) end)
end

-- The button of a setting that is on or off, as wide as those of a number.
function SettingsScreen:switchOf(row)
    return HorizontalGroup:new{
        self:button(I18n.t(row.value and "On" or "Off"),
            2 * self.step_width + self.value_width, true,
            function() self:changed(self.settings:toggle(row.name)) end),
    }
end

-- The buttons of a number: -, the value and +.
function SettingsScreen:numberOf(row)
    return HorizontalGroup:new{
        align = "center",
        self:stepButton(row, "−", -1, row.less),
        self:button(row.value .. " " .. row.unit, self.value_width, true,
            function() self:write(row) end),
        self:stepButton(row, "+", 1, row.more),
    }
end

-- The row of a setting: its label, then its buttons.
function SettingsScreen:rowOf(row)
    local controls = row.switch and self:switchOf(row) or self:numberOf(row)
    local label_width = self.width - controls:getSize().w - 3 * self.gap
    local label = TextBoxWidget:new{ text = I18n.t(row.label), face = self.face,
        width = label_width }
    local h = math.max(label:getSize().h, controls:getSize().h)
    local group = HorizontalGroup:new{
        align = "center",
        HorizontalSpan:new{ width = self.gap },
        LeftContainer:new{ dimen = Geom:new{ w = label_width, h = h }, label },
        HorizontalSpan:new{ width = self.gap },
        controls,
    }
    self:mergeLayoutInVertical(controls)
    return group
end

-- The buttons under the list: the default values; cancel and save, which is only enabled when
-- something changed.
function SettingsScreen:buttonTable()
    local settings = self.settings
    local table_widget = ButtonTable:new{
        width = self.width - 2 * Size.padding.default,
        zero_sep = true,
        show_parent = self,
        buttons = {
            { { text = I18n.t("Default values"),
                callback = function() self:changed(settings:reset()) end } },
            {
                { text = I18n.t("Cancel"), callback = function() self:onClose() end },
                { text = I18n.t("Save"), enabled = settings:isChanged(), callback = function()
                    local values = settings:save()
                    self:onClose()
                    self.on_save(values)
                end },
            },
        },
    }
    self:mergeLayoutInVertical(table_widget)
    return table_widget
end

function SettingsScreen:update()
    self.layout = {}
    local list = VerticalGroup:new{ align = "left" }
    for _, row in ipairs(self.settings:rows()) do
        list[#list + 1] = VerticalSpan:new{ width = self.gap }
        list[#list + 1] = self:rowOf(row)
    end
    list[#list + 1] = VerticalSpan:new{ width = self.gap }
    local title = TitleBar:new{ width = self.width, align = "left", with_bottom_line = true,
        title = I18n.t("Settings"), show_parent = self }
    local buttons = self:buttonTable()
    self.frame = FrameContainer:new{
        radius = Size.radius.window,
        padding = 0,
        margin = 0,
        background = Blitbuffer.COLOR_WHITE,
        VerticalGroup:new{
            align = "left",
            title,
            list,
            CenterContainer:new{ dimen = Geom:new{ w = self.width, h = buttons:getSize().h },
                buttons },
        },
    }
    self[1] = WidgetContainer:new{
        align = "center",
        dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() },
        MovableContainer:new{ self.frame },
    }
    self:refocusWidget()
    UIManager:setDirty(self, function() return "ui", self.frame.dimen end)
end

function SettingsScreen:onShow()
    UIManager:setDirty(self, function() return "ui", self.frame.dimen end)
    return true
end

function SettingsScreen:onCloseWidget()
    UIManager:setDirty(nil, function() return "ui", self.frame.dimen end)
end

-- A tap outside the screen closes it, as Cancel does.
function SettingsScreen:onTapClose(_, ges)
    if ges.pos:notIntersectWith(self.frame.dimen) then
        self:onClose()
    end
    return true
end

function SettingsScreen:onClose()
    UIManager:close(self)
    return true
end

return SettingsScreen
