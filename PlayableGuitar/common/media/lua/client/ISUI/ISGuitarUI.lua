require "ISUI/ISPanel"
require "ISUI/ISButton"
require "ISUI/ISComboBox"
require "PlayableGuitar_Theory"
require "PlayableGuitar_Instruments"

ISGuitarUI = ISPanel:derive("ISGuitarUI")

local PERFORMANCE_KEYS = {
    [Keyboard.KEY_1] = 0,
    [Keyboard.KEY_2] = 1,
    [Keyboard.KEY_3] = 2,
    [Keyboard.KEY_4] = 3,
    [Keyboard.KEY_5] = 4,
    [Keyboard.KEY_6] = 5,
    [Keyboard.KEY_7] = 6,
    [Keyboard.KEY_8] = 7,
    [Keyboard.KEY_9] = 8,
    [Keyboard.KEY_0] = 9,
    [Keyboard.KEY_MINUS] = 10,
    [Keyboard.KEY_EQUALS] = 11,
}

local function makeButton(parent, x, y, width, title, internal)
    local button = ISButton:new(x, y, width, 30, title, parent, ISGuitarUI.onButton)
    button.internal = internal
    button:initialise()
    button:instantiate()
    parent:addChild(button)
    return button
end

function ISGuitarUI:createChildren()
    ISPanel.createChildren(self)

    self.chordModeButton = makeButton(
        self, 20, 54, 150, getText("UI_PlayableGuitar_ChordMode"), "CHORD_MODE"
    )
    self.noteModeButton = makeButton(
        self, 180, 54, 150, getText("UI_PlayableGuitar_NoteMode"), "NOTE_MODE"
    )

    self.keySelector = ISComboBox:new(380, 54, 140, 30, self, ISGuitarUI.onKeyChanged)
    self.keySelector:initialise()
    self.keySelector:instantiate()
    for keyIndex = 0, 11 do
        self.keySelector:addOptionWithData(PlayableGuitarTheory.KeyNames[keyIndex + 1], keyIndex)
    end
    self:addChild(self.keySelector)

    self.octaveSelector = ISComboBox:new(540, 54, 140, 30, self, ISGuitarUI.onOctaveChanged)
    self.octaveSelector:initialise()
    self.octaveSelector:instantiate()
    self.octaveSelector:addOptionWithData(
        getText("UI_PlayableGuitar_Octave" .. tostring(self.definition.baseOctave)), 3
    )
    self.octaveSelector:addOptionWithData(
        getText("UI_PlayableGuitar_Octave" .. tostring(self.definition.baseOctave + 1)), 4
    )
    self:addChild(self.octaveSelector)

    self.chordButtons = {}
    for degree = 1, 7 do
        local button = makeButton(self, 20 + (degree - 1) * 94, 124, 84, "", "CHORD")
        button.degree = degree
        self.chordButtons[degree] = button
    end

    self.noteButtons = {}
    for pitchClass = 0, 11 do
        local row = math.floor(pitchClass / 6)
        local column = pitchClass % 6
        local button = makeButton(
            self,
            20 + column * 110,
            116 + row * 46,
            100,
            PlayableGuitarTheory.NoteNames[pitchClass + 1],
            "NOTE"
        )
        button.pitchClass = pitchClass
        self.noteButtons[pitchClass + 1] = button
    end

    self.closeButton = makeButton(
        self,
        self.width - 120,
        self.height - 44,
        100,
        getText("UI_PlayableGuitar_Close"),
        "CLOSE"
    )
    self.closeButton:enableCancelColor()

    self:setMode(self.definition.polyphonic and "chord" or "note")
end

function ISGuitarUI:refreshChordButtons()
    local keyIndex = self.keySelector:getSelectedData() or 0
    for degree = 1, 7 do
        local chord = PlayableGuitarTheory.getChord(keyIndex, degree)
        self.chordButtons[degree]:setTitle(chord.functionalName .. "  " .. chord.chordName)
    end
end

function ISGuitarUI:refreshNoteButtons()
    local octave = self.octaveSelector:getSelectedData() or 3
    for pitchClass = 0, 11 do
        local noteIndex = pitchClass + (octave - 3) * 12
        self.noteButtons[pitchClass + 1]:setTitle(
            PlayableGuitarTheory.getNoteLabel(noteIndex, self.definition.baseOctave)
        )
    end
end

function ISGuitarUI:setMode(mode)
    if mode == "chord" and not self.definition.polyphonic then
        mode = "note"
    end
    self.mode = mode
    local chordMode = mode == "chord"
    self.chordModeButton:setVisible(self.definition.polyphonic)
    self.noteModeButton:setVisible(self.definition.polyphonic)
    self.chordModeButton:setEnable(self.definition.polyphonic and not chordMode)
    self.noteModeButton:setEnable(self.definition.polyphonic and chordMode)
    self.keySelector:setVisible(self.definition.polyphonic and chordMode)
    self.octaveSelector:setVisible(not chordMode)
    for degree = 1, #self.chordButtons do
        self.chordButtons[degree]:setVisible(chordMode)
    end
    for index = 1, #self.noteButtons do
        self.noteButtons[index]:setVisible(not chordMode)
    end
    self:refreshChordButtons()
    self:refreshNoteButtons()
end

function ISGuitarUI:onButton(button)
    if button.internal == "CHORD_MODE" then
        self:setMode("chord")
        return
    end
    if button.internal == "NOTE_MODE" then
        self:setMode("note")
        return
    end
    if button.internal == "CHORD" then
        PlayableGuitar.playChord(self.player, self.keySelector:getSelectedData() or 0, button.degree)
        return
    end
    if button.internal == "NOTE" then
        local octave = self.octaveSelector:getSelectedData() or 3
        PlayableGuitar.playNote(self.player, button.pitchClass + (octave - 3) * 12)
        return
    end
    if button.internal == "CLOSE" then
        self:close()
    end
end

function ISGuitarUI:onKeyChanged(combo)
    self:refreshChordButtons()
end

function ISGuitarUI:onOctaveChanged(combo)
    self:refreshNoteButtons()
end

function ISGuitarUI:isKeyConsumed(key)
    if key == Keyboard.KEY_ESCAPE or PlayableGuitar.isOpenKey(key) then
        return true
    end
    local index = PERFORMANCE_KEYS[key]
    if self.mode == "chord" then
        return index ~= nil and index <= 6
    end
    return index ~= nil
end

function ISGuitarUI:onKeyPress(key)
    if key == Keyboard.KEY_ESCAPE or PlayableGuitar.isOpenKey(key) then
        self:close()
        return
    end

    local index = PERFORMANCE_KEYS[key]
    if index == nil then
        return
    end
    if self.mode == "chord" and index <= 6 then
        PlayableGuitar.playChord(self.player, self.keySelector:getSelectedData() or 0, index + 1)
    elseif self.mode == "note" then
        local octave = self.octaveSelector:getSelectedData() or 3
        PlayableGuitar.playNote(self.player, index + (octave - 3) * 12)
    end
end

function ISGuitarUI:update()
    local instrument, definition = PlayableGuitar.getPerformanceSource(self.player)
    if self.player:isDead() or self.player:getVehicle() or not instrument
            or definition.id ~= self.definition.id then
        self:close()
    end
end

function ISGuitarUI:prerender()
    ISPanel.prerender(self)
    self:drawTextCentre(
        getText("UI_PlayableGuitar_Title") .. " - " .. self.displayName,
        self.width / 2, 16, 1, 1, 1, 1, UIFont.Medium
    )
    if self.mode == "chord" then
        self:drawText(
            getText("UI_PlayableGuitar_ChordHelp"), 20, 94, 0.75, 0.82, 0.9, 1, UIFont.Small
        )
    else
        self:drawText(
            getText("UI_PlayableGuitar_NoteHelp"), 20, 94, 0.75, 0.82, 0.9, 1, UIFont.Small
        )
    end
    self:drawText(
        getText("UI_PlayableGuitar_KeyboardHelp", PlayableGuitar.getShortcutName()),
        20, self.height - 72,
        0.75, 0.82, 0.9, 1, UIFont.Small
    )
end

function ISGuitarUI:close()
    if PlayableGuitar.activeUI == self then
        PlayableGuitar.activeUI = nil
    end
    if self.performanceAction then
        PlayableGuitar.stopPerformanceSession(self.performanceAction)
        self.performanceAction = nil
    end
    self:setVisible(false)
    self:removeFromUIManager()
end

function ISGuitarUI.open(player, instrument, definition, square)
    if not instrument or not definition then
        instrument, definition, square = PlayableGuitar.getPerformanceSource(player)
    end
    if not instrument or not definition then return nil end
    local width = 700
    local height = 310
    local playerNum = player:getPlayerNum()
    local x = getPlayerScreenLeft(playerNum) + (getPlayerScreenWidth(playerNum) - width) / 2
    local y = getPlayerScreenTop(playerNum) + (getPlayerScreenHeight(playerNum) - height) / 2
    local ui = ISGuitarUI:new(x, y, width, height, player, instrument, definition, square)
    ui:initialise()
    ui:addToUIManager()
    ui:setVisible(true)
    ui:setAlwaysOnTop(true)
    return ui
end

function ISGuitarUI:new(x, y, width, height, player, instrument, definition, square)
    local o = ISPanel:new(x, y, width, height)
    setmetatable(o, self)
    self.__index = self
    o.player = player
    o.instrument = instrument
    o.definition = definition
    o.sourceSquare = square
    o.displayName = definition.worldObject and getText("UI_PlayableGuitar_Piano")
        or instrument:getDisplayName()
    o.backgroundColor = { r = 0.05, g = 0.035, b = 0.025, a = 0.95 }
    o.borderColor = { r = 0.75, g = 0.55, b = 0.28, a = 1 }
    o.moveWithMouse = true
    o:setWantKeyEvents(true)
    return o
end
