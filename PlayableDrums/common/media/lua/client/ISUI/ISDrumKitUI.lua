require "ISUI/ISPanel"
require "ISUI/ISButton"
require "ISUI/ISComboBox"

ISDrumKitUI = ISPanel:derive("ISDrumKitUI")

local MANUAL_KEYS = {
    [Keyboard.KEY_1] = "kick",
    [Keyboard.KEY_2] = "snare",
    [Keyboard.KEY_3] = "tom",
    [Keyboard.KEY_4] = "hat",
}

local function makeButton(parent, x, y, width, title, internal)
    local button = ISButton:new(x, y, width, 30, title, parent, ISDrumKitUI.onButton)
    button.internal = internal
    button:initialise()
    button:instantiate()
    parent:addChild(button)
    return button
end

function ISDrumKitUI:createChildren()
    ISPanel.createChildren(self)

    self.autoModeButton = makeButton(
        self,
        20,
        56,
        150,
        getText("UI_PlayableDrums_AutomaticMode"),
        "AUTO_MODE"
    )
    self.manualModeButton = makeButton(
        self,
        180,
        56,
        150,
        getText("UI_PlayableDrums_ManualMode"),
        "MANUAL_MODE"
    )

    self.loopSelector = ISComboBox:new(20, 108, 310, 30, self, ISDrumKitUI.onLoopChanged)
    self.loopSelector:initialise()
    self.loopSelector:instantiate()
    self.loopSelector:addOptionWithData(getText("ContextMenu_PlayableDrums_BasicBeat"), "basic")
    self.loopSelector:addOptionWithData(getText("ContextMenu_PlayableDrums_RockBeat"), "rock")
    self.loopSelector:addOptionWithData(getText("ContextMenu_PlayableDrums_Fill"), "fill")
    self:addChild(self.loopSelector)

    self.autoToggleButton = makeButton(
        self,
        340,
        108,
        160,
        getText("UI_PlayableDrums_StartLoop"),
        "AUTO_TOGGLE"
    )
    self.closeButton = makeButton(
        self,
        self.width - 120,
        self.height - 44,
        100,
        getText("UI_PlayableDrums_Close"),
        "CLOSE"
    )
    self.closeButton:enableCancelColor()

    self:setMode("auto")
end

function ISDrumKitUI:setMode(mode)
    self.mode = mode
    local automatic = mode == "auto"
    self.loopSelector:setVisible(automatic)
    self.autoToggleButton:setVisible(automatic)
    self.autoModeButton:setEnable(not automatic)
    self.manualModeButton:setEnable(automatic)
    if not automatic then
        PlayableDrums.stopAuto(self.player)
    end
end

function ISDrumKitUI:onButton(button)
    if button.internal == "AUTO_MODE" then
        self:setMode("auto")
        return
    end
    if button.internal == "MANUAL_MODE" then
        self:setMode("manual")
        return
    end
    if button.internal == "AUTO_TOGGLE" then
        if PlayableDrums.isAutoPlaying(self.player) then
            PlayableDrums.stopAuto(self.player)
        else
            PlayableDrums.startAuto(self.player, self.kit, self.loopSelector:getSelectedData())
        end
        return
    end
    if button.internal == "CLOSE" then
        self:close()
    end
end

function ISDrumKitUI:onLoopChanged(combo)
    if PlayableDrums.isAutoPlaying(self.player) then
        PlayableDrums.startAuto(self.player, self.kit, combo:getSelectedData())
    end
end

function ISDrumKitUI:isKeyConsumed(key)
    if key == Keyboard.KEY_ESCAPE or getCore():isKey("Interact", key) then
        return true
    end
    return MANUAL_KEYS[key] ~= nil
end

function ISDrumKitUI:onKeyPress(key)
    if key == Keyboard.KEY_ESCAPE or getCore():isKey("Interact", key) then
        self:close()
        return
    end
    if self.mode == "manual" then
        local drumKind = MANUAL_KEYS[key]
        if drumKind then
            PlayableDrums.playManualHit(self.player, self.kit, drumKind)
        end
    end
end

function ISDrumKitUI:update()
    if not PlayableDrums.getHeldDrumstick(self.player)
            or not PlayableDrums.isKitValid(self.player, self.kit) then
        self:close()
        return
    end

    if PlayableDrums.isAutoPlaying(self.player) then
        self.autoToggleButton:setTitle(getText("UI_PlayableDrums_StopLoop"))
    else
        self.autoToggleButton:setTitle(getText("UI_PlayableDrums_StartLoop"))
    end
end

function ISDrumKitUI:prerender()
    ISPanel.prerender(self)
    self:drawTextCentre(
        getText("UI_PlayableDrums_Title"),
        self.width / 2,
        18,
        1,
        1,
        1,
        1,
        UIFont.Medium
    )

    if self.mode == "auto" then
        self:drawText(
            getText("UI_PlayableDrums_AutomaticHelp"),
            20,
            154,
            0.75,
            0.82,
            0.9,
            1,
            UIFont.Small
        )
    else
        self:drawText(
            getText("UI_PlayableDrums_ManualHelp"),
            20,
            116,
            0.75,
            0.82,
            0.9,
            1,
            UIFont.Small
        )
        self:drawText(
            getText("UI_PlayableDrums_ManualKeys"),
            20,
            154,
            1,
            1,
            1,
            1,
            UIFont.Medium
        )
    end
end

function ISDrumKitUI:close()
    PlayableDrums.stopAuto(self.player)
    if PlayableDrums.activeUI == self then
        PlayableDrums.activeUI = nil
    end
    self:setVisible(false)
    self:removeFromUIManager()
end

function ISDrumKitUI.open(player, kit)
    local width = 520
    local height = 270
    local x = getPlayerScreenLeft(player:getPlayerNum())
        + (getPlayerScreenWidth(player:getPlayerNum()) - width) / 2
    local y = getPlayerScreenTop(player:getPlayerNum())
        + (getPlayerScreenHeight(player:getPlayerNum()) - height) / 2
    local ui = ISDrumKitUI:new(x, y, width, height, player, kit)
    ui:initialise()
    ui:addToUIManager()
    ui:setVisible(true)
    ui:setAlwaysOnTop(true)
    return ui
end

function ISDrumKitUI:new(x, y, width, height, player, kit)
    local o = ISPanel:new(x, y, width, height)
    setmetatable(o, self)
    self.__index = self
    o.player = player
    o.kit = kit
    o.backgroundColor = { r = 0.04, g = 0.05, b = 0.08, a = 0.94 }
    o.borderColor = { r = 0.55, g = 0.65, b = 0.8, a = 1 }
    o.moveWithMouse = true
    o:setWantKeyEvents(true)
    return o
end
