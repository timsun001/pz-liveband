require "DebugUIs/AnimationClipViewer"

-- This harness runs inside PZ's own AnimationViewerState.  It therefore uses
-- the real Human skeleton, animation loader, model scripts, materials and depth
-- buffer without creating a save or starting a server.

PlayableAnimationLabViewer = PlayableAnimationLabViewer or {}
-- Set false temporarily when exercising the world-based F8 harness.
PlayableAnimationLabViewer.AUTO_LAUNCH = true
-- Palm-orientation review must not be obscured by the large wrist balls.
-- This one-off mapping pass deliberately shows exactly one red wrist marker:
-- it identifies the skeleton branch being changed.  The green ball remains
-- the guitar body's calibrated underside; it is not a hand marker.
PlayableAnimationLabViewer.SHOW_HAND_MARKERS = true
PlayableAnimationLabViewer.HAND_MAPPING_BONE = "Bip01_R_Hand"

PlayableAnimationLabViewer.clips = {
    { label = "Release guitar strum", name = "PlayableGuitar_PlayGuitar" },
    { label = "Upper-body candidate", name = "PlayableGuitar_UpperBodyCandidate" },
    { label = "Vanilla CraftWeapon2H", name = "Bob_IdleCraftWeapon2H" },
    { label = "CAL L upper +X 35", name = "PG_Cal_LU_XP" },
    { label = "CAL L upper -X 35", name = "PG_Cal_LU_XM" },
    { label = "CAL L upper +Y 35", name = "PG_Cal_LU_YP" },
    { label = "CAL L upper -Y 35", name = "PG_Cal_LU_YM" },
    { label = "CAL L upper +Z 35", name = "PG_Cal_LU_ZP" },
    { label = "CAL L upper -Z 35", name = "PG_Cal_LU_ZM" },
    { label = "Static guitar pose A (LX+35)", name = "PG_GuitarPose_A" },
    { label = "Static guitar pose B (LX+25)", name = "PG_GuitarPose_B" },
    { label = "Static guitar pose C (LX+45)", name = "PG_GuitarPose_C" },
    { label = "Static guitar pose D (LX+35,LY+10)", name = "PG_GuitarPose_D" },
    { label = "Static guitar pose E (LX+35,LY-10)", name = "PG_GuitarPose_E" },
    { label = "CAL right forearm +X 12", name = "PG_GuitarPose_RF_XP" },
    { label = "CAL right forearm -X 12", name = "PG_GuitarPose_RF_XM" },
    { label = "CAL right forearm +Y 12", name = "PG_GuitarPose_RF_YP" },
    { label = "CAL right forearm -Y 12", name = "PG_GuitarPose_RF_YM" },
    { label = "CAL right forearm +Z 12", name = "PG_GuitarPose_RF_ZP" },
    { label = "CAL right forearm -Z 12", name = "PG_GuitarPose_RF_ZM" },
    { label = "CAL left forearm +X 20", name = "PG_GuitarPose_LF_XP" },
    { label = "CAL left forearm -X 20", name = "PG_GuitarPose_LF_XM" },
    { label = "CAL left forearm +Y 20", name = "PG_GuitarPose_LF_YP" },
    { label = "CAL left forearm -Y 20", name = "PG_GuitarPose_LF_YM" },
    { label = "CAL left forearm +Z 20", name = "PG_GuitarPose_LF_ZP" },
    { label = "CAL left forearm -Z 20", name = "PG_GuitarPose_LF_ZM" },
    { label = "CAL left hand +X 30", name = "PG_GuitarPose_LH_XP" },
    { label = "CAL left hand -X 30", name = "PG_GuitarPose_LH_XM" },
    { label = "CAL left hand +Y 30", name = "PG_GuitarPose_LH_YP" },
    { label = "CAL left hand -Y 30", name = "PG_GuitarPose_LH_YM" },
    { label = "CAL left hand +Z 30", name = "PG_GuitarPose_LH_ZP" },
    { label = "CAL left hand -Z 30", name = "PG_GuitarPose_LH_ZM" },
    { label = "Support forearm Z -8", name = "PG_GuitarPose_Support_ZM08" },
    { label = "Support forearm Z -12", name = "PG_GuitarPose_Support_ZM12" },
    { label = "Support forearm Z -16", name = "PG_GuitarPose_Support_ZM16" },
    { label = "Support Z-12, hand X +20", name = "PG_GuitarPose_Support_XP" },
    { label = "Support Z-12, hand X -20", name = "PG_GuitarPose_Support_XM" },
    { label = "Support Z-12, hand Y +20", name = "PG_GuitarPose_Support_YP" },
    { label = "Support Z-12, hand Y -20", name = "PG_GuitarPose_Support_YM" },
    { label = "Support Z-12, hand Z +20", name = "PG_GuitarPose_Support_ZP" },
    { label = "Support Z-12, hand Z -20", name = "PG_GuitarPose_Support_ZM" },
    { label = "Support upper X 0", name = "PG_GuitarPose_Support_UX00" },
    { label = "Support upper X +10", name = "PG_GuitarPose_Support_UX10" },
    { label = "Support upper X +15", name = "PG_GuitarPose_Support_UX15" },
    { label = "Support upper X +20", name = "PG_GuitarPose_Support_UX20" },
    { label = "Support upper X+15 Y+10", name = "PG_GuitarPose_Support_UY_P10" },
    { label = "Support upper X+15 Y-10", name = "PG_GuitarPose_Support_UY_M10" },
    { label = "Support upper X+15 Z+10", name = "PG_GuitarPose_Support_UZ_P10" },
    { label = "Support upper X+15 Z-10", name = "PG_GuitarPose_Support_UZ_M10" },
    { label = "Guitar strum soft", name = "PG_GuitarStrum_Soft" },
    { label = "Guitar strum natural", name = "PG_GuitarStrum_Natural" },
    { label = "Guitar strum wide", name = "PG_GuitarStrum_Wide" },
    { label = "CAL right upperarm +X 25", name = "PG_GuitarPose_RU_XP" },
    { label = "CAL right upperarm -X 25", name = "PG_GuitarPose_RU_XM" },
    { label = "CAL right upperarm +Y 25", name = "PG_GuitarPose_RU_YP" },
    { label = "CAL right upperarm -Y 25", name = "PG_GuitarPose_RU_YM" },
    { label = "CAL right upperarm +Z 25", name = "PG_GuitarPose_RU_ZP" },
    { label = "CAL right upperarm -Z 25", name = "PG_GuitarPose_RU_ZM" },
    { label = "Reach R upper X +35", name = "PG_GuitarPose_RC_X35" },
    { label = "Reach R upper X +45", name = "PG_GuitarPose_RC_X45" },
    { label = "Reach R upper X +55", name = "PG_GuitarPose_RC_X55" },
    { label = "Reach R upper X+45 Y+15", name = "PG_GuitarPose_RC_X45_YP15" },
    { label = "Reach R upper X+45 Y-15", name = "PG_GuitarPose_RC_X45_YM15" },
    { label = "Reach R upper X+45, forearm X+12", name = "PG_GuitarPose_RC_X45_RFXP" },
    { label = "Reach R upper X+45, forearm X-12", name = "PG_GuitarPose_RC_X45_RFXM" },
    { label = "Reach R upper X+45, forearm Z+12", name = "PG_GuitarPose_RC_X45_RFZP" },
    { label = "Reach R upper X+45, forearm Z-12", name = "PG_GuitarPose_RC_X45_RFZM" },
    { label = "Support L upper X+35, forearm Z-20", name = "PG_GuitarPose_LC_UX35_ZM20" },
    { label = "Support L upper X+45, forearm Z-20", name = "PG_GuitarPose_LC_UX45_ZM20" },
    { label = "Support L upper X+55, forearm Z-20", name = "PG_GuitarPose_LC_UX55_ZM20" },
    { label = "Support L upper X+25, forearm Z-30", name = "PG_GuitarPose_LC_UX25_ZM30" },
    { label = "Support L upper X+25, forearm Z-40", name = "PG_GuitarPose_LC_UX25_ZM40" },
    { label = "Support L upper X+25 Y+15, forearm Z-20", name = "PG_GuitarPose_LC_UX25_YP15_ZM20" },
    { label = "Support L upper X+25 Y-15, forearm Z-20", name = "PG_GuitarPose_LC_UX25_YM15_ZM20" },
    { label = "Target L X+10 Y-30, forearm Z-30", name = "PG_GuitarPose_L2_UX10_YM30_ZM30" },
    { label = "Target L X+5 Y-30, forearm Z-30", name = "PG_GuitarPose_L2_UX05_YM30_ZM30" },
    { label = "Target L X+0 Y-30, forearm Z-30", name = "PG_GuitarPose_L2_UX00_YM30_ZM30" },
    { label = "Target L X+10 Y-40, forearm Z-30", name = "PG_GuitarPose_L2_UX10_YM40_ZM30" },
    { label = "Target L X+5 Y-30, forearm Z-35", name = "PG_GuitarPose_L2_UX05_YM30_ZM35" },
    { label = "Target L X+0 Y-40, forearm Z-35", name = "PG_GuitarPose_L2_UX00_YM40_ZM35" },
    { label = "Target L X-10 Y-30, forearm Z-30", name = "PG_GuitarPose_L3_UXM10_YM30_ZM30" },
    { label = "Target L X-10 Y-40, forearm Z-30", name = "PG_GuitarPose_L3_UXM10_YM40_ZM30" },
    { label = "Target L X-20 Y-30, forearm Z-30", name = "PG_GuitarPose_L3_UXM20_YM30_ZM30" },
    { label = "Target L X-10 Y-40, forearm Z-35", name = "PG_GuitarPose_L3_UXM10_YM40_ZM35" },
    { label = "Target L X-20 Y-40, forearm Z-35", name = "PG_GuitarPose_L3_UXM20_YM40_ZM35" },
    { label = "Target L X+0 Y-50, forearm Z-35", name = "PG_GuitarPose_L3_UX00_YM50_ZM35" },
    { label = "Target L X-30 Y-30, forearm Z-30", name = "PG_GuitarPose_L4_UXM30_YM30_ZM30" },
    { label = "Target L X-40 Y-30, forearm Z-30", name = "PG_GuitarPose_L4_UXM40_YM30_ZM30" },
    { label = "Target L X-50 Y-30, forearm Z-30", name = "PG_GuitarPose_L4_UXM50_YM30_ZM30" },
    { label = "Target L X-30 Y-25, forearm Z-35", name = "PG_GuitarPose_L4_UXM30_YM25_ZM35" },
    { label = "Target L X-40 Y-25, forearm Z-35", name = "PG_GuitarPose_L4_UXM40_YM25_ZM35" },
    { label = "Target L X-40 Y-20, forearm Z-40", name = "PG_GuitarPose_L4_UXM40_YM20_ZM40" },
    { label = "Target L X-30 Y-25, forearm Z-50", name = "PG_GuitarPose_L5_UXM30_YM25_ZM50" },
    { label = "Target L X-30 Y-25, forearm Z-65", name = "PG_GuitarPose_L5_UXM30_YM25_ZM65" },
    { label = "Target L X-30 Y-25, forearm Z-80", name = "PG_GuitarPose_L5_UXM30_YM25_ZM80" },
    { label = "Target L X-35 Y-25, forearm Z-50", name = "PG_GuitarPose_L5_UXM35_YM25_ZM50" },
    { label = "Target L X-30 Y-20, forearm Z-60", name = "PG_GuitarPose_L5_UXM30_YM20_ZM60" },
    { label = "Target L X-25 Y-20, forearm Z-70", name = "PG_GuitarPose_L5_UXM25_YM20_ZM70" },
    { label = "PIVOT LH base", name = "PG_GuitarPose_LH0_Base" },
    { label = "PIVOT LH hand X+30", name = "PG_GuitarPose_LH0_XP30" },
    { label = "PIVOT LH hand X-30", name = "PG_GuitarPose_LH0_XM30" },
    { label = "PIVOT LH hand Y+30", name = "PG_GuitarPose_LH0_YP30" },
    { label = "PIVOT LH hand Y-30", name = "PG_GuitarPose_LH0_YM30" },
    { label = "PIVOT LH hand Z+30", name = "PG_GuitarPose_LH0_ZP30" },
    { label = "PIVOT LH hand Z-30", name = "PG_GuitarPose_LH0_ZM30" },
    { label = "Body support L upper X+15", name = "PG_GuitarPose_Body_UX15" },
    { label = "Body support L upper X+5", name = "PG_GuitarPose_Body_UX05" },
    { label = "Body support L upper X-5", name = "PG_GuitarPose_Body_UXM05" },
    { label = "Body support L upper X-15", name = "PG_GuitarPose_Body_UXM15" },
    { label = "Body support L upper X-25", name = "PG_GuitarPose_Body_UXM25" },
    -- Source-pose screen: do not presume the crafting pose is the right
    -- starting point. These stock clips are rendered untouched with the
    -- release guitar so hand placement is judged before any retargeting.
    { label = "Native idle eating two-hand", name = "Bob_IdleEating2Hand" },
    { label = "Native idle no-aim heavy", name = "Bob_IdleNoAim2Hheavy" },
    { label = "Native idle heavy ext 01", name = "Bob_Idle2H_HeavyExt01" },
    { label = "Native idle heavy ext 02", name = "Bob_Idle2H_HeavyExt02" },
    { label = "Native idle heavy ext 03", name = "Bob_Idle2H_HeavyExt03" },
    { label = "Native idle heavy ext 04", name = "Bob_Idle2H_HeavyExt04" },
    { label = "Body support L X-15 Y+30", name = "PG_GuitarPose_Body_UXM15_YP30" },
    { label = "Body support L X-15 Y-30", name = "PG_GuitarPose_Body_UXM15_YM30" },
    { label = "Body support L X-15 Y+60", name = "PG_GuitarPose_Body_UXM15_YP60" },
    { label = "Body support L X-15 Y-60", name = "PG_GuitarPose_Body_UXM15_YM60" },
    { label = "Body support L X-15 Z+30", name = "PG_GuitarPose_Body_UXM15_ZP30" },
    { label = "Body support L X-15 Z-30", name = "PG_GuitarPose_Body_UXM15_ZM30" },
    { label = "Body reach R upper X 0", name = "PG_GuitarPose_RBody_UX00" },
    { label = "Body reach R upper X+20", name = "PG_GuitarPose_RBody_UX20" },
    { label = "Body reach R upper X+40", name = "PG_GuitarPose_RBody_UX40" },
    { label = "Body reach R upper X+60", name = "PG_GuitarPose_RBody_UX60" },
    { label = "Body reach R upper X+80", name = "PG_GuitarPose_RBody_UX80" },
}

PlayableAnimationLabViewer.props = {
    { label = "Release front-facing +60", model = "Base.PlayableGuitar_Acoustic_Play" },
    { label = "Vanilla guitar", model = "Base.Guitar_Acoustic" },
    { label = "R0 (180,-88.7,180)", model = "Base.PG_Lab_Guitar_R0" },
    { label = "R1 (0,-88.7,0)", model = "Base.PG_Lab_Guitar_R1" },
    { label = "R2 (180,88.7,180)", model = "Base.PG_Lab_Guitar_R2" },
    { label = "R3 (0,88.7,0)", model = "Base.PG_Lab_Guitar_R3" },
    { label = "R4 (0,-88.7,180)", model = "Base.PG_Lab_Guitar_R4" },
    { label = "R5 (180,-88.7,0)", model = "Base.PG_Lab_Guitar_R5" },
    { label = "Tilt Y -60", model = "Base.PG_Lab_Guitar_Tilt_N60" },
    { label = "Tilt Y -40", model = "Base.PG_Lab_Guitar_Tilt_N40" },
    { label = "Tilt Y -20", model = "Base.PG_Lab_Guitar_Tilt_N20" },
    { label = "Tilt Y 0", model = "Base.PG_Lab_Guitar_Tilt_0" },
    { label = "Tilt Y +20", model = "Base.PG_Lab_Guitar_Tilt_P20" },
    { label = "Tilt Y +40", model = "Base.PG_Lab_Guitar_Tilt_P40" },
    { label = "Tilt Y +60", model = "Base.PG_Lab_Guitar_Tilt_P60" },
}

-- Screen each calibration pose from two diagonal rear views.  Unlike the
-- tempting 90-degree silhouette, these views leave both hand markers visible
-- and make it possible to tell whether a hand is above/below the guitar.
local function makeDiagnosticPairPlan(clipIndices)
    local plan = {}
    for _, clipIndex in ipairs(clipIndices) do
        table.insert(plan, { clip = clipIndex, prop = 1, fraction = 0.50, view = 150, pitch = 25 })
        table.insert(plan, { clip = clipIndex, prop = 1, fraction = 0.50, view = 210, pitch = 25 })
    end
    return plan
end

local function makeTargetPairPlan(clipIndices)
    local plan = {}
    for _, clipIndex in ipairs(clipIndices) do
        table.insert(plan, { clip = clipIndex, prop = 1, fraction = 0.50, view = 330, pitch = 25 })
        table.insert(plan, { clip = clipIndex, prop = 1, fraction = 0.50, view = 150, pitch = 25 })
    end
    return plan
end

local function makeTargetTriplePlan(clipIndices)
    local plan = {}
    for _, clipIndex in ipairs(clipIndices) do
        table.insert(plan, { clip = clipIndex, prop = 1, fraction = 0.50, view = 330, pitch = 25 })
        table.insert(plan, { clip = clipIndex, prop = 1, fraction = 0.50, view = 150, pitch = 25 })
        table.insert(plan, { clip = clipIndex, prop = 1, fraction = 0.50, view = 270, pitch = 25 })
    end
    return plan
end

local function makeStockSourceTriplePlan(sourceSpecs)
    local plan = {}
    for _, source in ipairs(sourceSpecs) do
        for _, view in ipairs({ 330, 150, 270 }) do
            table.insert(plan, {
                clip = source.clip,
                prop = 1,
                fraction = 0.50,
                view = view,
                pitch = 25,
                -- B42 initially reports 0.666s for any unloaded X clip.
                -- The threshold is based on the source X's real duration;
                -- the genuinely short no-aim clip is the only exception.
                minDuration = source.minDuration,
            })
        end
    end
    return plan
end

-- Sweep the two remaining shoulder axes from a lowered arm. Palm orientation
-- is deliberately still neutral until the hand reaches the body underside.
-- `Bip01_R` maps to the guitar-body side in the three-view branch test.
-- Sweep only its shoulder height with a wrist marker first, then evaluate the
-- real palm mesh only after its wrist reaches the green body-underside point.
PlayableAnimationLabViewer.capturePlan = makeTargetTriplePlan({
    123, 124, 125, 126, 127,
})

function PlayableAnimationLabViewer.addGuitarTargets(ui)
    -- These markers are anchored to the actual guitar mesh, not projected into
    -- the view.  The two body-depth probes are deliberately neutral: this
    -- calibration pass determines which local-Z side is the visible underside
    -- before it is named a support point.  A neck marker was misleading.
    local guitar = getScriptManager():getModelScript("Base.PlayableGuitar_Acoustic_Play")
    local function ensureTarget(name, x, y, z)
        if guitar and not guitar:getAttachmentById(name) then
            local attachment = guitar:addAttachment(ModelAttachment.new(name))
            attachment:getOffset():set(x, y, z)
        end
    end
    ensureTarget("PG_Lab_StringTarget", 0.0, 0.40, 0.025)
    ensureTarget("PG_Lab_BodyDepthPositive", 0.0, 0.40, 0.100)
    ensureTarget("PG_Lab_BodyDepthNegative", 0.0, 0.40, -0.100)

    if ui.labHasGuitarTargets then
        ui.scene.javaObject:fromLua1("removeModel", "labStringTarget")
        ui.scene.javaObject:fromLua1("removeModel", "labBodyDepthPositive")
        ui.scene.javaObject:fromLua1("removeModel", "labBodyDepthNegative")
    end
    -- During the hand-branch mapping pass, hide the other two guitar probes:
    -- red identifies the selected wrist and green identifies the underside.
    if not PlayableAnimationLabViewer.SHOW_HAND_MARKERS then
        ui.scene.javaObject:fromLua2("createModel", "labStringTarget", "Base.GolfBall")
        ui.scene.javaObject:fromLua4(
            "setObjectParent", "labStringTarget", nil,
            "labGuitar", "PG_Lab_StringTarget")
        -- Red/white is local +Z; tennis-ball green/yellow is local -Z.
        ui.scene.javaObject:fromLua2("createModel", "labBodyDepthPositive", "Base.PoolBall")
        ui.scene.javaObject:fromLua4(
            "setObjectParent", "labBodyDepthPositive", nil,
            "labGuitar", "PG_Lab_BodyDepthPositive")
    end
    ui.scene.javaObject:fromLua2("createModel", "labBodyDepthNegative", "Base.TennisBall")
    ui.scene.javaObject:fromLua4(
        "setObjectParent", "labBodyDepthNegative", nil,
        "labGuitar", "PG_Lab_BodyDepthNegative")
    ui.labHasGuitarTargets = true
end

function PlayableAnimationLabViewer.applySample(ui)
    local sample = PlayableAnimationLabViewer.capturePlan[ui.labSampleIndex]
    ui.labClipIndex = sample.clip
    ui.labPropIndex = sample.prop
    ui.labCaptureFraction = sample.fraction
    ui.labCaptureView = sample.view or 30
    ui.labCapturePitch = sample.pitch or 25.0
    ui.labMinDuration = sample.minDuration
    ui.labClipReloaded = false
    ui.labClipRequestedAtMs = getTimestampMs()
    ui.scene.javaObject:fromLua3(
        "setViewRotation", ui.labCapturePitch, ui.labCaptureView, 0.0)
    PlayableAnimationLabViewer.applyClip(ui)
    PlayableAnimationLabViewer.applyProp(ui)
end

function PlayableAnimationLabViewer.applyClip(ui)
    local clip = PlayableAnimationLabViewer.clips[ui.labClipIndex]
    local listIndex = ui.listBox:indexOf(clip.name)
    if listIndex > 0 then
        ui.listBox.selected = listIndex
        ui.listBox.selectedClipName = clip.name
    end
    ui.scene.javaObject:fromLua2("setCharacterAnimationClip", "character1", clip.name)
    ui.scene.javaObject:fromLua2("setCharacterAnimationTime", "character1", 0.0)
    print("[PlayableAnimationLab][VIEWER] clip=" .. clip.name
        .. " listIndex=" .. tostring(listIndex))
end

function PlayableAnimationLabViewer.applyProp(ui)
    local prop = PlayableAnimationLabViewer.props[ui.labPropIndex]
    if ui.labHasProp then
        ui.scene.javaObject:fromLua1("removeModel", "labGuitar")
    end
    ui.scene.javaObject:fromLua2("createModel", "labGuitar", prop.model)
    ui.scene.javaObject:fromLua4(
        "setObjectParent", "labGuitar", "Bip01_Prop2", "character1", "Bip01_Prop2")
    ui.labHasProp = true
    if prop.model == "Base.PlayableGuitar_Acoustic_Play" then
        PlayableAnimationLabViewer.addGuitarTargets(ui)
    elseif ui.labHasGuitarTargets then
        ui.scene.javaObject:fromLua1("removeModel", "labStringTarget")
        ui.scene.javaObject:fromLua1("removeModel", "labBodyDepthPositive")
        ui.scene.javaObject:fromLua1("removeModel", "labBodyDepthNegative")
        ui.labHasGuitarTargets = false
    end
    print("[PlayableAnimationLab][VIEWER] prop=" .. prop.model)
end

function PlayableAnimationLabViewer.addHandMarkers(ui)
    -- The renderer only accepts a parent's declared attachments.  Add two
    -- zero-offset attachments directly to the stock player body scripts, the
    -- same API used by B42's Attachment Editor.  This is more reliable than
    -- expecting an ad-hoc marker model to be registered while the dev viewer
    -- is booting.
    local function ensureHandAttachment(bodyScriptName, attachmentName, boneName)
        local body = getScriptManager():getModelScript(bodyScriptName)
        if body and not body:getAttachmentById(attachmentName) then
            local attachment = body:addAttachment(ModelAttachment.new(attachmentName))
            attachment:setBone(boneName)
        end
    end
    local boneName = PlayableAnimationLabViewer.HAND_MAPPING_BONE
    for _, bodyScriptName in ipairs({ "Base.MaleBody", "Base.FemaleBody" }) do
        ensureHandAttachment(bodyScriptName, "PG_Lab_MappedHand", boneName)
    end

    ui.scene.javaObject:fromLua2(
        "createModel", "labMappedHandMarker", "Base.PoolBall")
    ui.scene.javaObject:fromLua4(
        "setObjectParent", "labMappedHandMarker", nil,
        "character1", "PG_Lab_MappedHand")
end

function PlayableAnimationLabViewer.configure(ui)
    -- Start from a known-good vanilla body so the automated orientation sweep
    -- changes one variable at a time.
    ui.labSampleIndex = 1
    ui.labClipIndex = 11
    ui.labPropIndex = 1
    ui.scene.javaObject:fromLua1("setDrawGrid", true)
    ui.scene.javaObject:fromLua3("setViewRotation", 25.0, 30.0, 0.0)
    ui.scene.javaObject:fromLua1("setZoom", 8)
    ui.scene.javaObject:fromLua2("dragView", 0, ui.height / 3)
    ui.scene.javaObject:fromLua2("setCharacterShowBones", "character1", true)
    ui.scene.javaObject:fromLua2("setCharacterAnimate", "character1", true)
    -- B42's stock timeline assumes every clip exposes a keyframe-time list.
    -- Modded X clips do not, so hide only that decoration; stepping still works.
    ui.timeline:setVisible(false)
    -- Automated capture is intentionally driven from the viewer itself.  PZ's
    -- LWJGL input bypasses macOS accessibility key injection, while this path
    -- captures the exact renderer output at a repeatable animation time.
    ui.labCapturePhase = "pose"
    -- First use of an .x clip is asynchronous in B42.20.  Give the asset
    -- manager time to replace the viewer's one-second placeholder before the
    -- pose is sampled.  Candidates are still batched in one unattended run.
    ui.labCaptureAtMs = getTimestampMs() + 22000
    ui.labAdvanceAtMs = nil
    if PlayableAnimationLabViewer.SHOW_HAND_MARKERS then
        PlayableAnimationLabViewer.addHandMarkers(ui)
    end
    PlayableAnimationLabViewer.applySample(ui)
end

local originalViewerInit = AnimationViewerState_InitUI
function AnimationViewerState_InitUI()
    originalViewerInit()
    if AnimationViewerState_UI then
        PlayableAnimationLabViewer.configure(AnimationViewerState_UI)
    end
end

local originalKeyPress = AnimationClipViewer.onKeyPress
function AnimationClipViewer:onKeyPress(key)
    originalKeyPress(self, key)
    if key == Keyboard.KEY_F6 then
        self.labClipIndex = self.labClipIndex % #PlayableAnimationLabViewer.clips + 1
        PlayableAnimationLabViewer.applyClip(self)
    elseif key == Keyboard.KEY_F7 then
        self.labPropIndex = self.labPropIndex % #PlayableAnimationLabViewer.props + 1
        PlayableAnimationLabViewer.applyProp(self)
    elseif key == Keyboard.KEY_HOME then
        self.scene.javaObject:fromLua2("setCharacterAnimationTime", "character1", 0.0)
    end
end

local originalRender = AnimationClipViewer.render
function AnimationClipViewer:render()
    originalRender(self)
    if not self.labClipIndex or not self.labPropIndex then return end
    local clip = PlayableAnimationLabViewer.clips[self.labClipIndex]
    local prop = PlayableAnimationLabViewer.props[self.labPropIndex]
    self:drawRect(320, 10, 720, 82, 0.82, 0.03, 0.03, 0.03)
    self:drawText("PLAYABLE INSTRUMENTS / PZ ANIMATION LAB", 335, 18,
        0.3, 0.85, 1.0, 1.0, UIFont.Medium)
    self:drawText("F6 animation: " .. clip.label, 335, 43,
        1.0, 1.0, 1.0, 1.0, UIFont.Small)
    self:drawText("F7 guitar: " .. prop.label .. "   |   SPACE play/pause   LEFT/RIGHT frame   HOME reset", 335, 64,
        1.0, 1.0, 1.0, 1.0, UIFont.Small)
end

local originalViewerUpdate = AnimationClipViewer.update
function AnimationClipViewer:update()
    originalViewerUpdate(self)
    if not self.labCaptureAtMs and not self.labAdvanceAtMs then return end
    local now = getTimestampMs()
    if self.labCaptureAtMs and now >= self.labCaptureAtMs
            and self.labCapturePhase == "pose" then
        local duration = self:getDuration()
        -- B42 returns a 0.666-second stock placeholder while a new X clip is
        -- still loading.  Its actual source span is 3.466 seconds.  Never
        -- take a candidate screenshot until the real clip is resident.
        if duration < (self.labMinDuration or 3.0) then
            -- The first direct assignment of a stock X can leave the viewer
            -- on its 0.666s placeholder. Reissue the same clip once before
            -- waiting; this drives the real asset load without accepting a
            -- visually plausible but invalid screenshot.
            if not self.labClipReloaded then
                self.labClipReloaded = true
                self.labClipRequestedAtMs = now
                PlayableAnimationLabViewer.applyClip(self)
                self.labCaptureAtMs = now + 1200
                print("[PlayableAnimationLab][CAPTURE] reloading clip after placeholder")
                return
            end
            local waited = now - (self.labClipRequestedAtMs or now)
            if waited < 45000 then
                self.labCaptureAtMs = now + 500
                return
            end
            print("[PlayableAnimationLab][CAPTURE] SKIP unloaded clip="
                .. PlayableAnimationLabViewer.clips[self.labClipIndex].name
                .. " duration=" .. tostring(duration))
            self.labCaptureAtMs = nil
            self.labAdvanceAtMs = now + 300
            return
        end
        self.scene.javaObject:fromLua2("setCharacterAnimate", "character1", false)
        self.scene.javaObject:fromLua2(
            "setCharacterAnimationTime", "character1",
            duration * (self.labCaptureFraction or 0.5))
        self.labCapturePhase = "shot"
        self.labCaptureAtMs = now + 500
        print("[PlayableAnimationLab][CAPTURE] posed duration=" .. tostring(duration))
        return
    end
    if self.labCaptureAtMs and now >= self.labCaptureAtMs
            and self.labCapturePhase == "shot" then
        local clip = PlayableAnimationLabViewer.clips[self.labClipIndex]
        local mappingSuffix = ""
        if PlayableAnimationLabViewer.SHOW_HAND_MARKERS then
            mappingSuffix = "-map-"
                .. string.gsub(PlayableAnimationLabViewer.HAND_MAPPING_BONE, "[^%w]", "")
        end
        local filename = "pz-anim-lab-" .. clip.name
            .. mappingSuffix
            .. "-p" .. tostring(self.labPropIndex)
            .. "-f" .. tostring(math.floor((self.labCaptureFraction or 0.5) * 100 + 0.5))
            .. "-v" .. tostring(math.floor(self.labCaptureView or 30))
            .. "-t" .. tostring(math.floor(self.labCapturePitch or 25))
            .. ".png"
        getCore():TakeFullScreenshot(filename)
        print("[PlayableAnimationLab][CAPTURE] " .. filename)
        self.labCaptureAtMs = nil
        -- TakeFullScreenshot is queued on the render context.  Leave the pose
        -- untouched long enough that the PNG and its overlay cannot drift to
        -- the next candidate on slower machines.
        self.labAdvanceAtMs = now + 3000
        return
    end
    if not self.labAdvanceAtMs or now < self.labAdvanceAtMs then return end
    self.labAdvanceAtMs = nil
    if self.labSampleIndex >= #PlayableAnimationLabViewer.capturePlan then
        print("[PlayableAnimationLab][CAPTURE] capture plan complete")
        return
    end
    self.labSampleIndex = self.labSampleIndex + 1
    self.scene.javaObject:fromLua2("setCharacterAnimate", "character1", true)
    PlayableAnimationLabViewer.applySample(self)
    self.labCapturePhase = "pose"
    -- The first sample pays the asynchronous .x load cost.  Reusing the same
    -- cached clip for the rest of a matrix is effectively immediate.
    self.labCaptureAtMs = now + 1200
end

local launchPending = PlayableAnimationLabViewer.AUTO_LAUNCH
    and getDebug() and getPlayer() == nil
local launched = false

print("[PlayableAnimationLab][VIEWER] bootstrap pending=" .. tostring(launchPending))
UIManager.setShowLuaDebuggerOnError(false)

local function launchViewerState()
    print("[PlayableAnimationLab][VIEWER] AnimationViewerState=" .. tostring(AnimationViewerState))
    if AnimationViewerState and AnimationViewerState.checkInstance then
        forceChangeState(AnimationViewerState.checkInstance())
        return
    end
    -- showAnimationViewer() only works after IngameState exists.  Keeping this
    -- fallback makes F6/F7 lab usable if a future build stops exposing the class.
    showAnimationViewer()
end

local function onMainMenuEnter()
    if PlayableAnimationLabViewer.AUTO_LAUNCH and getDebug() and not launched then
        launchPending = true
    end
end

local function onTick()
    if not launchPending or launched or not MainScreen or not MainScreen.instance then return end
    launchPending = false
    launched = true
    print("[PlayableAnimationLab][VIEWER] Launching PZ-native animation viewer.")
    launchViewerState()
end

Events.OnMainMenuEnter.Add(onMainMenuEnter)
Events.OnTick.Add(onTick)

local originalMainScreenUpdate = MainScreen and MainScreen.update
if originalMainScreenUpdate then
    function MainScreen:update()
        originalMainScreenUpdate(self)
        if launchPending and not launched then
            launchPending = false
            launched = true
            print("[PlayableAnimationLab][VIEWER] Launching from front-end update.")
            launchViewerState()
        end
    end
end

-- Mod client files are loaded after OnMainMenuEnter during a fresh boot, and
-- the regular in-game OnTick event does not run on the front end.  Launch here
-- when the main screen already exists; the event path above handles Lua reloads.
if launchPending and MainScreen and MainScreen.instance then
    launchPending = false
    launched = true
    print("[PlayableAnimationLab][VIEWER] Launching directly after front-end Lua load.")
    launchViewerState()
end
