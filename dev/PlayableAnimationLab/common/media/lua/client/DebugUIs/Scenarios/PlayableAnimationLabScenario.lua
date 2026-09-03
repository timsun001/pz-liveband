-- Development-only, one-click single-player scene for animation iteration.
-- It is only auto-launched when DebugScenario.ForceLaunch is enabled.

debugScenarios = debugScenarios or {}

debugScenarios.PlayableAnimationLabScenario = {
    name = "Playable Instruments - Animation Lab",
    forceLaunch = true,
    world = "Muldraugh, KY",
    startLoc = { x = 10640, y = 10430, z = 0 },

    setSandbox = function()
        SandboxVars.Zombies = 6
        SandboxVars.VehicleEasyUse = true
        SandboxVars.LootItemRemovalList = ""
    end,

    onStart = function()
        UIManager.setShowLuaDebuggerOnError(false)
        local player = getPlayer()
        if not player then return end
        player:setGodMod(true)
        player:setGhostMode(true)
        for _ = 1, 8 do getCore():doZoomScroll(0, -1) end
        print("[PlayableAnimationLab][SCENARIO] Fast local animation scene loaded.")
    end,
}

-- macOS automation can move the pointer over PZ's LWJGL window but its
-- synthetic button event is intentionally ignored by the game's raw-input
-- layer.  For this dev-only scenario, advance the loading state only after the
-- player and a real world square exist: that is the same readiness point at
-- which the normal "Click to Start" prompt is shown.
local animationLabLoadingConfirmed = false
local animationLabGuideClosed = false
local function armLoadingStateContinuation()
    local stateMachine = GameWindow and GameWindow.states
    if not stateMachine then return false end

    local currentState = nil
    for index = 0, getNumClassFields(stateMachine) - 1 do
        local field = getClassField(stateMachine, index)
        if field and field:getName() == "current" then
            currentState = getClassFieldVal(stateMachine, field)
            break
        end
    end
    if not currentState or getClassSimpleName(currentState) ~= "GameLoadingState" then
        return false
    end

    for index = 0, getNumClassFields(currentState) - 1 do
        local field = getClassField(currentState, index)
        if field and field:getName() == "forceDone" then
            field:setBoolean(currentState, true)
            return true
        end
    end
    return false
end

local function confirmAnimationLabLoading()
    if not animationLabGuideClosed and SurvivalGuide and SurvivalGuide.instance
            and SurvivalGuide.instance:isVisible() then
        SurvivalGuide.instance:setVisible(false)
        animationLabGuideClosed = true
        print("[PlayableAnimationLab][SCENARIO] Closed the survival guide overlay.")
    end
    if animationLabLoadingConfirmed then return end
    if selectedDebugScenario ~= debugScenarios.PlayableAnimationLabScenario then return end
    local player = getPlayer()
    if not player or not player:getCurrentSquare() then return end
    if not GameLoadingState or not GameLoadingState.Done then return end
    GameLoadingState.Done()
    -- GameLoadingState's final gate is a private `forceDone` field set only by
    -- raw mouse/joypad input. Reflection is already available in debug mode and
    -- lets this local-only lab take the exact same Continue path as a click.
    if armLoadingStateContinuation() then
        animationLabLoadingConfirmed = true
        print("[PlayableAnimationLab][SCENARIO] Auto-confirming Click to Start.")
    end
end

Events.OnRenderTick.Add(confirmAnimationLabLoading)
