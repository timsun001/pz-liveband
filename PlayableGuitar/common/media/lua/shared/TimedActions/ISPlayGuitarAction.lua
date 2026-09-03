require "TimedActions/ISBaseTimedAction"
require "PlayableGuitar_Theory"
require "PlayableGuitar_Instruments"

ISPlayGuitarAction = ISBaseTimedAction:derive("ISPlayGuitarAction")

function ISPlayGuitarAction:isValid()
    local instrument, definition = PlayableGuitarInstruments.getHeld(self.character)
    if self.instrumentId == "piano" then
        instrument = PlayableGuitarInstruments.findNearbyPiano(self.character, 2)
        definition = PlayableGuitarInstruments.getById("piano")
    end
    if self.session then
        return instrument ~= nil and definition ~= nil and definition.id == self.instrumentId
    end
    local resolved = PlayableGuitarTheory.resolvePerformance(self.performance)
    return instrument ~= nil
        and PlayableGuitarInstruments.supportsPerformance(definition, resolved)
end

function ISPlayGuitarAction:update()
    if not self.session then return end
    local now = getTimestampMs()
    local playing = self.playUntil and now < self.playUntil
    local speed = playing and 1.0 or 0.0
    if speed ~= self.animationSpeed then
        self.animationSpeed = speed
        self.character:setVariable("GuitarAnimSpeed", speed)
    end
end

function ISPlayGuitarAction:start()
    local instrument, definition = PlayableGuitarInstruments.getHeld(self.character)
    if self.instrumentId == "piano" then
        definition = PlayableGuitarInstruments.getById("piano")
    end
    if self.session then
        self.animationSpeed = 0.0
        self.character:setVariable("GuitarAnimSpeed", 0.0)
    end
    self:setActionAnim(definition and definition.actionAnim or "Craft")
    if self.instrumentId == "piano" then
        return
    elseif definition.playModel then
        self:setOverrideHandModelsString(nil, definition.playModel, true)
    elseif definition.twoHanded then
        self:setOverrideHandModels(instrument, instrument, true)
    else
        self:setOverrideHandModels(instrument, nil, false)
    end
end

function ISPlayGuitarAction:stop()
    if self.session then
        self.character:clearVariable("GuitarAnimSpeed")
        if PlayableGuitar and PlayableGuitar.onPerformanceActionStopped then
            PlayableGuitar.onPerformanceActionStopped(self)
        end
    end
    ISBaseTimedAction.stop(self)
end

function ISPlayGuitarAction:perform()
    if self.session then
        self.character:clearVariable("GuitarAnimSpeed")
        if PlayableGuitar and PlayableGuitar.onPerformanceActionStopped then
            PlayableGuitar.onPerformanceActionStopped(self)
        end
    end
    ISBaseTimedAction.perform(self)
end

function ISPlayGuitarAction:complete()
    return true
end

function ISPlayGuitarAction:resumeFor(milliseconds)
    if not self.session then return end
    self.playUntil = getTimestampMs() + (milliseconds or 1000)
    self.animationSpeed = 1.0
    self.character:setVariable("GuitarAnimSpeed", 1.0)
end

function ISPlayGuitarAction:new(character, performance, instrumentId, session)
    local o = ISBaseTimedAction.new(self, character)
    o.performance = performance
    o.instrumentId = instrumentId or "acoustic_guitar"
    o.session = session == true
    o.maxTime = o.session and -1 or (character:isTimedActionInstant() and 1 or 14)
    o.stopOnWalk = true
    o.stopOnRun = true
    o.stopOnAim = true
    return o
end
