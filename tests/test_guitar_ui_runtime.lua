local function assertEqual(actual, expected, label)
    if actual ~= expected then
        error(string.format("%s: expected %s, got %s", label, tostring(expected), tostring(actual)))
    end
end

function require() return true end

Keyboard = {
    KEY_NONE = 0, KEY_ESCAPE = 1, KEY_K = 14,
    KEY_1 = 2, KEY_2 = 3, KEY_3 = 4, KEY_4 = 5,
    KEY_5 = 6, KEY_6 = 7, KEY_7 = 8, KEY_8 = 9,
    KEY_9 = 10, KEY_0 = 11, KEY_MINUS = 12, KEY_EQUALS = 13,
}
function getCore()
    return {
        isKey = function(_, name, key) return name == "Play Instrument" and key == Keyboard.KEY_K end,
        getKey = function(_, name) return name == "Play Instrument" and Keyboard.KEY_K or 0 end,
    }
end
function getText(key) return key end

ISPanel = {}
function ISPanel:derive(name)
    local derived = { Type = name }
    derived.__index = derived
    setmetatable(derived, { __index = self })
    return derived
end
function ISPanel:new(x, y, width, height)
    return {
        x = x, y = y, width = width, height = height,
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

dofile("PlayableGuitar/common/media/lua/shared/PlayableGuitar_Theory.lua")
dofile("PlayableGuitar/common/media/lua/shared/PlayableGuitar_Instruments.lua")

local playedChord = nil
local playedNote = nil
PlayableGuitar = {
    playChord = function(player, keyIndex, degree)
        playedChord = { player = player, keyIndex = keyIndex, degree = degree }
    end,
    playNote = function(player, noteIndex)
        playedNote = { player = player, noteIndex = noteIndex }
    end,
    getHeldInstrument = function()
        return PlayableGuitar.testInstrument, PlayableGuitar.testDefinition
    end,
    isOpenKey = function(key) return getCore():isKey("Play Instrument", key) end,
    getShortcutName = function() return "K" end,
}

dofile("PlayableGuitar/common/media/lua/client/ISUI/ISGuitarUI.lua")

local function fakeButton()
    return {
        setVisible = function(self, value) self.visible = value end,
        setEnable = function(self, value) self.enabled = value end,
        setTitle = function(self, value) self.title = value end,
    }
end
local function fakeSelector(value)
    return {
        value = value,
        setVisible = function(self, visible) self.visible = visible end,
        getSelectedData = function(self) return self.value end,
    }
end

local player = {
    isDead = function() return false end,
    getVehicle = function() return nil end,
}
local acoustic = {
    getFullType = function() return "Base.GuitarAcoustic" end,
    getDisplayName = function() return "Acoustic Guitar" end,
}
PlayableGuitar.testInstrument = acoustic
PlayableGuitar.testDefinition = PlayableGuitarInstruments.getById("acoustic_guitar")
local ui = ISGuitarUI:new(
    10, 20, 700, 310, player, acoustic, PlayableGuitar.testDefinition
)
ui.chordModeButton = fakeButton()
ui.noteModeButton = fakeButton()
ui.keySelector = fakeSelector(7)
ui.octaveSelector = fakeSelector(3)
ui.chordButtons = {}
for degree = 1, 7 do ui.chordButtons[degree] = fakeButton() end
ui.noteButtons = {}
for index = 1, 12 do ui.noteButtons[index] = fakeButton() end

ui:setMode("chord")
assertEqual(ui.mode, "chord", "chord mode selected")
assertEqual(ui.keySelector.visible, true, "key selector visible in chord mode")
assertEqual(ui.octaveSelector.visible, false, "octave selector hidden in chord mode")
assertEqual(ui.chordButtons[1].title, "I  G", "G tonic label")
assertEqual(ui.chordButtons[5].title, "V  D", "G dominant label")
assertEqual(ui:isKeyConsumed(Keyboard.KEY_7), true, "seventh chord key consumed")
assertEqual(ui:isKeyConsumed(Keyboard.KEY_8), false, "eighth key unused in chord mode")
assertEqual(ui:isKeyConsumed(Keyboard.KEY_K), true, "instrument shortcut is consumed by open UI")

ui:onKeyPress(Keyboard.KEY_5)
assertEqual(playedChord.keyIndex, 7, "keyboard chord retains selected key")
assertEqual(playedChord.degree, 5, "keyboard selects functional degree")

ui.keySelector.value = 2
ui:onKeyChanged(ui.keySelector)
assertEqual(ui.chordButtons[1].title, "I  D", "changing key transposes tonic label")
assertEqual(ui.chordButtons[7].title, "vii\194\176  C#\194\176", "changing key transposes leading-tone label")

ui:setMode("note")
ui.octaveSelector.value = 4
ui:onOctaveChanged(ui.octaveSelector)
assertEqual(ui.noteButtons[1].title, "C4", "octave selector updates first note")
assertEqual(ui.noteButtons[12].title, "B4", "octave selector updates last note")
assertEqual(ui:isKeyConsumed(Keyboard.KEY_EQUALS), true, "twelfth note key consumed")

ui:onKeyPress(Keyboard.KEY_EQUALS)
assertEqual(playedNote.noteIndex, 23, "equals key plays B4")
ui:onButton({ internal = "NOTE", pitchClass = 1 })
assertEqual(playedNote.noteIndex, 13, "note button plays C#4")

local bass = {
    getFullType = function() return "Base.GuitarElectricBass" end,
    getDisplayName = function() return "Electric Bass" end,
}
local bassUI = ISGuitarUI:new(
    10, 20, 700, 310, player, bass, PlayableGuitarInstruments.getById("electric_bass")
)
bassUI.chordModeButton = fakeButton()
bassUI.noteModeButton = fakeButton()
bassUI.keySelector = fakeSelector(0)
bassUI.octaveSelector = fakeSelector(3)
bassUI.chordButtons = {}
for degree = 1, 7 do bassUI.chordButtons[degree] = fakeButton() end
bassUI.noteButtons = {}
for index = 1, 12 do bassUI.noteButtons[index] = fakeButton() end
bassUI:setMode("chord")
assertEqual(bassUI.mode, "note", "monophonic bass cannot enter chord mode")
assertEqual(bassUI.chordModeButton.visible, false, "bass chord control hidden")
assertEqual(bassUI.noteButtons[1].title, "C2", "bass begins at C2")

local whistleDefinition = PlayableGuitarInstruments.getById("whistle")
bassUI.definition = whistleDefinition
bassUI:refreshNoteButtons()
assertEqual(bassUI.noteButtons[1].title, "C5", "whistle begins at C5")

PlayableGuitar.activeUI = ui
ui:onKeyPress(Keyboard.KEY_K)
assertEqual(PlayableGuitar.activeUI, nil, "closing clears active UI")
assertEqual(ui.removed, true, "closing removes panel")

print("PlayableGuitar UI and mode-switching runtime tests passed")
