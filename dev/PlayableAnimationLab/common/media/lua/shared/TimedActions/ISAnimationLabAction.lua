require "TimedActions/ISBaseTimedAction"

ISAnimationLabAction = ISBaseTimedAction:derive("ISAnimationLabAction")

function ISAnimationLabAction:isValid()
    local primary = self.character:getPrimaryHandItem()
    local secondary = self.character:getSecondaryHandItem()
    return (primary and primary:getFullType() == "Base.GuitarAcoustic")
        or (secondary and secondary:getFullType() == "Base.GuitarAcoustic")
end

function ISAnimationLabAction:update()
    self.character:setVariable("AnimationLabSpeed", self.lab.playing and self.lab.speed or 0.0)
end

function ISAnimationLabAction:start()
    self.character:setVariable("AnimationLabSpeed", self.lab.playing and self.lab.speed or 0.0)
    self:setActionAnim(self.lab:getAnimation().action)
    local prop = self.lab:getProp()
    if prop.object then
        local guitar = self.character:getPrimaryHandItem() or self.character:getSecondaryHandItem()
        self:setOverrideHandModels(guitar, guitar, true)
    else
        self:setOverrideHandModelsString(prop.primary, prop.secondary, true)
    end
end

function ISAnimationLabAction:stop()
    self.character:clearVariable("AnimationLabSpeed")
    ISBaseTimedAction.stop(self)
end

function ISAnimationLabAction:perform()
    self.character:clearVariable("AnimationLabSpeed")
    ISBaseTimedAction.perform(self)
end

function ISAnimationLabAction:new(character, lab)
    local o = ISBaseTimedAction.new(self, character)
    o.lab = lab
    o.maxTime = -1
    o.stopOnWalk = true
    o.stopOnRun = true
    o.stopOnAim = true
    return o
end
