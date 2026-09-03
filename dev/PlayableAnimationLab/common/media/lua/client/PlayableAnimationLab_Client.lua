require "ISUI/ISInventoryPaneContextMenu"
require "TimedActions/ISAnimationLabAction"
require "ISUI/ISAnimationLabPanel"

PlayableAnimationLab = PlayableAnimationLab or {}
PlayableAnimationLab.KEY = Keyboard.KEY_F8
PlayableAnimationLab.animations = {
    { label = "Release guitar strum", action = "AnimationLabFullBody", clip = "PlayableGuitar_PlayGuitar" },
    { label = "Upper-body candidate", action = "AnimationLabUpperBody", clip = "PlayableGuitar_UpperBodyCandidate" },
    { label = "Vanilla CraftWeapon2H baseline", action = "AnimationLabVanilla", clip = "Bob_IdleCraftWeapon2H" },
}
PlayableAnimationLab.props = {
    { label = "Release front-facing +60", secondary = "PlayableGuitar_Acoustic_Play" },
    { label = "Vanilla item/object override", object = true },
    { label = "R0  (180,-88.7,180) secondary", secondary = "PG_Lab_Guitar_R0" },
    { label = "R1  (0,-88.7,0) secondary", secondary = "PG_Lab_Guitar_R1" },
    { label = "R2  (180,88.7,180) secondary", secondary = "PG_Lab_Guitar_R2" },
    { label = "R3  (0,88.7,0) secondary", secondary = "PG_Lab_Guitar_R3" },
    { label = "R4  (0,-88.7,180) secondary", secondary = "PG_Lab_Guitar_R4" },
    { label = "R5  (180,-88.7,0) secondary", secondary = "PG_Lab_Guitar_R5" },
    { label = "R0 primary-hand attachment", primary = "PG_Lab_Guitar_R0" },
}
PlayableAnimationLab.animationIndex = 1
PlayableAnimationLab.propIndex = 1
PlayableAnimationLab.speed = 1.0
PlayableAnimationLab.playing = true
PlayableAnimationLab.setupState = "waiting"

function PlayableAnimationLab:getAnimation()
    return self.animations[self.animationIndex]
end

function PlayableAnimationLab:getProp()
    return self.props[self.propIndex]
end

function PlayableAnimationLab:getTrack()
    -- B42.20 does not expose AnimationPlayer/MultiTrack methods to Lua in the
    -- in-world state. Frame-exact inspection lives in the native viewer; this
    -- panel intentionally controls only AnimNode speed and action restarts.
    return nil
end

function PlayableAnimationLab:applySpeed()
    local player = getSpecificPlayer(0)
    if player then player:setVariable("AnimationLabSpeed", self.playing and self.speed or 0.0) end
    local track = self:getTrack()
    if track then track:setSpeedDelta(self.playing and self.speed or 0.0) end
end

function PlayableAnimationLab:setTrackFraction(fraction)
    self.playing = false
    self:applySpeed()
    if fraction <= 0.0 then self:restartAction() end
end

function PlayableAnimationLab:step(direction)
    -- See getTrack(): use the native viewer for exact frame stepping.
end

function PlayableAnimationLab:setSpeed(speed)
    self.speed = math.max(0.25, math.min(2.0, speed))
    self:applySpeed()
end

function PlayableAnimationLab:restartAction()
    local player = getSpecificPlayer(0)
    if not player then return end
    if self.action and self.action.action then self.action:forceStop() end
    self.action = ISAnimationLabAction:new(player, self)
    ISTimedActionQueue.add(self.action)
    print("[PlayableAnimationLab] animation=" .. self:getAnimation().label
        .. " prop=" .. self:getProp().label)
end

function PlayableAnimationLab:nextAnimation()
    self.animationIndex = self.animationIndex % #self.animations + 1
    self:restartAction()
end

function PlayableAnimationLab:nextProp()
    self.propIndex = self.propIndex % #self.props + 1
    self:restartAction()
end

function PlayableAnimationLab:open()
    if self.panel then return end
    local player = getSpecificPlayer(0)
    if not player then return end
    self.panel = ISAnimationLabPanel:new(getCore():getScreenWidth() - 372, 40, self)
    self.panel:initialise()
    self.panel:addToUIManager()
    self.panel:setAlwaysOnTop(true)
    self:restartAction()
end

function PlayableAnimationLab:close()
    if self.action and self.action.action then self.action:forceStop() end
    self.action = nil
    if self.panel then
        self.panel:setVisible(false)
        self.panel:removeFromUIManager()
        self.panel = nil
    end
end

function PlayableAnimationLab.onKeyPressed(key)
    if key ~= PlayableAnimationLab.KEY then return end
    if PlayableAnimationLab.panel then PlayableAnimationLab:close()
    else
        local player = getSpecificPlayer(0)
        if PlayableGuitar and PlayableGuitar.activeUI then
            PlayableGuitar.toggleUI(player)
        end
        PlayableAnimationLab:open()
    end
end

function PlayableAnimationLab.onPlayerUpdate(player)
    if isClient() or not player or player:getPlayerNum() ~= 0 then return end
    if PlayableAnimationLab.setupState == "ready" then return end
    if PlayableAnimationLab.setupState == "release_queued" then
        local action = PlayableGuitar and PlayableGuitar.performanceAction
        if action and action.action then
            PlayableGuitar.playNote(player, 12)
            PlayableAnimationLab.setupState = "ready"
            print("[PlayableAnimationLab][READY] Exact release K-session path passed; no server required.")
        end
        return
    end
    player:setGodMod(true)
    player:setGhostMode(true)
    local inventory = player:getInventory()
    local guitar = inventory:getFirstTypeRecurse("Base.GuitarAcoustic")
    if not guitar then
        guitar = inventory:AddItem("Base.GuitarAcoustic")
        PlayableAnimationLab.setupState = "created"
        return
    end
    local held = player:getPrimaryHandItem() == guitar or player:getSecondaryHandItem() == guitar
    if not held and not player:hasTimedActions() then
        ISInventoryPaneContextMenu.equipWeapon(guitar, true, true, player:getPlayerNum())
        PlayableAnimationLab.setupState = "equipping"
        return
    end
    if held and not player:hasTimedActions() then
        if PlayableGuitar and PlayableGuitar.openUI and PlayableGuitar.openUI(player) then
            PlayableAnimationLab.setupState = "release_queued"
            print("[PlayableAnimationLab] Started exact release K-session smoke test.")
        else
            PlayableAnimationLab.setupState = "ready"
            PlayableAnimationLab:open()
            print("[PlayableAnimationLab][READY] Local animation lab started; no server required.")
        end
    end
end

Events.OnKeyStartPressed.Add(PlayableAnimationLab.onKeyPressed)
Events.OnPlayerUpdate.Add(PlayableAnimationLab.onPlayerUpdate)
