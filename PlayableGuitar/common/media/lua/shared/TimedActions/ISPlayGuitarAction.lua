require "TimedActions/ISBaseTimedAction"
require "PlayableGuitar_Theory"

ISPlayGuitarAction = ISBaseTimedAction:derive("ISPlayGuitarAction")

local SUPPORTED_GUITARS = {
    ["Base.GuitarAcoustic"] = true,
    ["Base.GuitarElectric"] = true,
    ["Base.GuitarElectricBass"] = true,
}

local function getHeldGuitar(character)
    local primary = character:getPrimaryHandItem()
    if primary and SUPPORTED_GUITARS[primary:getFullType()] then
        return primary
    end
    local secondary = character:getSecondaryHandItem()
    if secondary and SUPPORTED_GUITARS[secondary:getFullType()] then
        return secondary
    end
    return nil
end

function ISPlayGuitarAction:isValid()
    return getHeldGuitar(self.character) ~= nil
        and PlayableGuitarTheory.resolvePerformance(self.performance) ~= nil
end

function ISPlayGuitarAction:update()
end

function ISPlayGuitarAction:start()
    local guitar = getHeldGuitar(self.character)
    self:setActionAnim("Loot")
    self:setOverrideHandModels(guitar, guitar, true)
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

function ISPlayGuitarAction:new(character, performance)
    local o = ISBaseTimedAction.new(self, character)
    o.performance = performance
    o.maxTime = character:isTimedActionInstant() and 1 or 14
    o.stopOnWalk = true
    o.stopOnRun = true
    o.stopOnAim = true
    return o
end
