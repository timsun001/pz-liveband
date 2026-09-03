require "ISUI/ISPanel"
require "ISUI/ISButton"
require "RadioCom/ISUIRadio/ISSliderPanel"

ISAnimationLabPanel = ISPanel:derive("ISAnimationLabPanel")

local function button(parent, x, y, width, title, command)
    local control = ISButton:new(x, y, width, 28, title, parent, ISAnimationLabPanel.onButton)
    control.command = command
    control:initialise()
    control:instantiate()
    parent:addChild(control)
    return control
end

function ISAnimationLabPanel:createChildren()
    ISPanel.createChildren(self)
    self.playButton = button(self, 12, 72, 94, "Play", "PLAY")
    button(self, 112, 72, 94, "Restart", "RESET")
    button(self, 246, 72, 94, "Close lab", "CLOSE")
    button(self, 12, 112, 160, "Next animation", "ANIMATION")
    button(self, 180, 112, 160, "Next guitar rotation", "PROP")
    button(self, 12, 148, 94, "Speed -", "SLOWER")
    button(self, 112, 148, 94, "Speed +", "FASTER")
end

function ISAnimationLabPanel:onButton(control)
    local command = control.command
    if command == "PLAY" then
        self.lab.playing = not self.lab.playing
        self.lab:applySpeed()
    elseif command == "RESET" then
        self.lab:restartAction()
    elseif command == "ANIMATION" then
        self.lab:nextAnimation()
    elseif command == "PROP" then
        self.lab:nextProp()
    elseif command == "SLOWER" then
        self.lab:setSpeed(self.lab.speed - 0.25)
    elseif command == "FASTER" then
        self.lab:setSpeed(self.lab.speed + 0.25)
    elseif command == "CLOSE" then
        self.lab:close()
    end
end

function ISAnimationLabPanel:update()
    ISPanel.update(self)
    self.playButton:setTitle(self.lab.playing and "Pause" or "Play")
end

function ISAnimationLabPanel:prerender()
    ISPanel.prerender(self)
    local animation = self.lab:getAnimation()
    local prop = self.lab:getProp()
    self:drawText("PZ Animation Lab (F8)", 12, 10, 1, 0.82, 0.28, 1, UIFont.Medium)
    self:drawText("Animation: " .. animation.label .. "  |  clip: " .. animation.clip,
        12, 36, 0.9, 0.9, 0.9, 1, UIFont.Small)
    self:drawText(string.format("Guitar: %s  |  speed %.2fx  |  %s",
        prop.label, self.lab.speed, self.lab.playing and "playing" or "paused"),
        12, 52, 0.75, 0.82, 0.9, 1, UIFont.Small)
end

function ISAnimationLabPanel:new(x, y, lab)
    local o = ISPanel:new(x, y, 352, 190)
    setmetatable(o, self)
    self.__index = self
    o.lab = lab
    o.backgroundColor = { r = 0.035, g = 0.035, b = 0.04, a = 0.94 }
    o.borderColor = { r = 0.95, g = 0.55, b = 0.15, a = 1 }
    o.moveWithMouse = true
    return o
end
