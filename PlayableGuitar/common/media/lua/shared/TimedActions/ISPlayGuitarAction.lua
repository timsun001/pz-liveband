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
    local resolved = PlayableGuitarTheory.resolvePerformance(self.performance)
    return instrument ~= nil
        and PlayableGuitarInstruments.supportsPerformance(definition, resolved)
end

function ISPlayGuitarAction:update()
end

function ISPlayGuitarAction:start()
    local instrument, definition = PlayableGuitarInstruments.getHeld(self.character)
    self:setActionAnim("Loot")
    if self.instrumentId == "piano" then
        return
    elseif definition.twoHanded then
        self:setOverrideHandModels(instrument, instrument, true)
    else
        self:setOverrideHandModels(instrument, nil, false)
    end
end

function ISPlayGuitarAction:stop()
    ISBaseTimedAction.stop(self)
end

function ISPlayGuitarAction:perform()
    ISBaseTimedAction.perform(self)
end

function ISPlayGuitarAction:complete()
    return true
end

function ISPlayGuitarAction:new(character, performance, instrumentId)
    local o = ISBaseTimedAction.new(self, character)
    o.performance = performance
    o.instrumentId = instrumentId or "acoustic_guitar"
    o.maxTime = character:isTimedActionInstant() and 1 or 14
    o.stopOnWalk = true
    o.stopOnRun = true
    o.stopOnAim = true
    return o
end
