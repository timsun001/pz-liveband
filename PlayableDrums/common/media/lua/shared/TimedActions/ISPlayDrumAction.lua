require "TimedActions/ISBaseTimedAction"

ISPlayDrumAction = ISBaseTimedAction:derive("ISPlayDrumAction")

local PATTERNS = {
    manualVisual = {
        duration = 12,
        beats = {},
    },
    basic = {
        duration = 190,
        beats = {
            { at = 0.02, sound = "kick" },
            { at = 0.02, sound = "hat" },
            { at = 0.14, sound = "hat" },
            { at = 0.26, sound = "snare" },
            { at = 0.26, sound = "hat" },
            { at = 0.38, sound = "hat" },
            { at = 0.50, sound = "kick" },
            { at = 0.50, sound = "hat" },
            { at = 0.62, sound = "hat" },
            { at = 0.74, sound = "snare" },
            { at = 0.74, sound = "hat" },
            { at = 0.86, sound = "hat" },
        },
    },
    rock = {
        duration = 260,
        beats = {
            { at = 0.02, sound = "kick" },
            { at = 0.02, sound = "hat" },
            { at = 0.10, sound = "hat" },
            { at = 0.18, sound = "snare" },
            { at = 0.18, sound = "hat" },
            { at = 0.26, sound = "kick" },
            { at = 0.26, sound = "hat" },
            { at = 0.34, sound = "hat" },
            { at = 0.42, sound = "snare" },
            { at = 0.42, sound = "hat" },
            { at = 0.50, sound = "kick" },
            { at = 0.50, sound = "hat" },
            { at = 0.58, sound = "kick" },
            { at = 0.58, sound = "hat" },
            { at = 0.66, sound = "snare" },
            { at = 0.66, sound = "hat" },
            { at = 0.74, sound = "hat" },
            { at = 0.82, sound = "kick" },
            { at = 0.82, sound = "hat" },
            { at = 0.90, sound = "snare" },
            { at = 0.90, sound = "hat" },
        },
    },
    fill = {
        duration = 115,
        beats = {
            { at = 0.04, sound = "snare" },
            { at = 0.18, sound = "snare" },
            { at = 0.32, sound = "tom" },
            { at = 0.46, sound = "tom" },
            { at = 0.60, sound = "snare" },
            { at = 0.70, sound = "tom" },
            { at = 0.80, sound = "tom" },
            { at = 0.90, sound = "kick" },
        },
    },
}

local function getHeldDrumstick(character)
    local primary = character:getPrimaryHandItem()
    if primary and primary:getFullType() == "Base.Drumstick" then
        return primary
    end

    local secondary = character:getSecondaryHandItem()
    if secondary and secondary:getFullType() == "Base.Drumstick" then
        return secondary
    end

    return nil
end

function ISPlayDrumAction:isValid()
    if not self.drum or self.drum:getObjectIndex() == -1 then
        return false
    end
    return getHeldDrumstick(self.character) ~= nil
end

function ISPlayDrumAction:waitToStart()
    self.character:faceThisObject(self.drum)
    return self.character:shouldBeTurning()
end

function ISPlayDrumAction:update()
    self.character:faceThisObject(self.drum)

    -- B42 reconstructs multiplayer timed actions on the dedicated server, so
    -- the class must live in shared Lua. Beat playback and client commands,
    -- however, are emitted only by the client that owns the action.
    if isServer() then
        return
    end

    local delta = self:getJobDelta()
    while self.nextBeat <= #self.beats and delta >= self.beats[self.nextBeat].at do
        local beat = self.beats[self.nextBeat]
        local soundKind = beat.sound
        if soundKind == "target" then
            soundKind = self.drumKind
        end
        PlayableDrums.playBeat(self.character, self.drum:getSquare(), soundKind)
        self.nextBeat = self.nextBeat + 1
    end
end

function ISPlayDrumAction:start()
    -- B42 ships a clean hammering loop without a baked-in impact sound.
    -- It gives both automatic patterns and manual hits a visible striking
    -- motion while our own beat scheduler remains authoritative for audio.
    self:setActionAnim("SmithingHammer")
    self:setOverrideHandModelsString("Drumstick", "Drumstick", true)
end

function ISPlayDrumAction:stop()
    ISBaseTimedAction.stop(self)
end

function ISPlayDrumAction:perform()
    ISBaseTimedAction.perform(self)
end

function ISPlayDrumAction:complete()
    return true
end

function ISPlayDrumAction:new(character, drum, drumKind, patternName)
    local o = ISBaseTimedAction.new(self, character)
    local pattern = PATTERNS[patternName] or PATTERNS.manualVisual

    o.drum = drum
    o.drumKind = drumKind
    o.patternName = patternName
    o.beats = pattern.beats
    o.nextBeat = 1
    o.maxTime = character:isTimedActionInstant() and 1 or pattern.duration
    o.stopOnWalk = true
    o.stopOnRun = true
    o.stopOnAim = true
    return o
end
