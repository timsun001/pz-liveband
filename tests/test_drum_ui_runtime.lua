local function assertEqual(actual, expected, label)
    if actual ~= expected then
        error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
    end
end

function require()
    return true
end

Keyboard = {
    KEY_ESCAPE = 1,
    KEY_1 = 2,
    KEY_2 = 3,
    KEY_3 = 4,
    KEY_4 = 5,
}

function getCore()
    return { isKey = function(_, name, key) return name == "Interact" and key == 18 end }
end

function getText(key)
    return key
end

ISPanel = {}
function ISPanel:derive(name)
    local derived = { Type = name }
    derived.__index = derived
    setmetatable(derived, { __index = self })
    return derived
end
function ISPanel:new(x, y, width, height)
    return {
        x = x,
        y = y,
        width = width,
        height = height,
        setWantKeyEvents = function(self, value) self.wantsKeys = value end,
        setVisible = function(self, value) self.visible = value end,
        removeFromUIManager = function(self) self.removed = true end,
    }
end
function ISPanel.prerender() end
function ISPanel.createChildren() end

ISButton = {}
ISComboBox = {}
UIFont = { Small = 1, Medium = 2 }

local started = nil
local stopped = 0
local manualKind = nil
local autoPlaying = false
PlayableDrums = {
    startAuto = function(player, kit, pattern)
        started = { player = player, kit = kit, pattern = pattern }
        autoPlaying = true
    end,
    stopAuto = function()
        stopped = stopped + 1
        autoPlaying = false
    end,
    isAutoPlaying = function() return autoPlaying end,
    playManualHit = function(_, _, kind) manualKind = kind end,
    getHeldDrumstick = function() return true end,
    isKitValid = function() return true end,
}

dofile("PlayableDrums/common/media/lua/client/ISUI/ISDrumKitUI.lua")

local player = {}
local kit = {}
local ui = ISDrumKitUI:new(10, 20, 520, 270, player, kit)
local function fakeButton()
    return {
        setVisible = function(self, value) self.visible = value end,
        setEnable = function(self, value) self.enabled = value end,
        setTitle = function(self, value) self.title = value end,
    }
end
ui.loopSelector = {
    selected = "rock",
    setVisible = function(self, value) self.visible = value end,
    getSelectedData = function(self) return self.selected end,
}
ui.autoToggleButton = fakeButton()
ui.autoModeButton = fakeButton()
ui.manualModeButton = fakeButton()

ui:setMode("manual")
assertEqual(ui.mode, "manual", "manual mode selected")
assertEqual(ui.loopSelector.visible, false, "loop selector hidden in manual mode")
assertEqual(ui:isKeyConsumed(Keyboard.KEY_1), true, "manual key is consumed")
assertEqual(ui:isKeyConsumed(18), true, "interact key is consumed while panel is open")

ui:onKeyPress(Keyboard.KEY_3)
assertEqual(manualKind, "tom", "manual key 3 selects tom")

ui:setMode("auto")
ui:onButton({ internal = "AUTO_TOGGLE" })
assertEqual(started.pattern, "rock", "automatic mode starts selected loop")
assertEqual(started.player, player, "automatic mode keeps player")

ui.loopSelector.selected = "fill"
ui:onLoopChanged(ui.loopSelector)
assertEqual(started.pattern, "fill", "changing selector switches active loop")

ui:onButton({ internal = "AUTO_TOGGLE" })
assertEqual(autoPlaying, false, "automatic toggle stops active loop")

PlayableDrums.activeUI = ui
ui:close()
assertEqual(PlayableDrums.activeUI, nil, "closing panel clears active UI")
assertEqual(ui.removed, true, "closing panel removes it from UI manager")

print("PlayableDrums drum-kit UI runtime tests passed")
