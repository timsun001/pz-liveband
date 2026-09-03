-- Numerical fixture for the real player renderer.  Press F11 while the
-- guitar performance action is active.  It writes only public B42 API data to
-- console.txt; it does not inspect private fields, alter animation state, or
-- use screenshots as input.
--
-- The emitted matrices are AnimationPlayer model matrices in LWJGL's native
-- m00..m33 order.  tools/solve_pz_guitar_pose.py can compare them to its
-- offline B42 correction-chain model before any candidate clip is accepted.

PlayableAnimationLabRuntimeAudit = PlayableAnimationLabRuntimeAudit or {}

local TAG = "[PlayableAnimationLab][RUNTIME_AUDIT] "
local MATRIX_FIELDS = {
    "m00", "m01", "m02", "m03", "m10", "m11", "m12", "m13",
    "m20", "m21", "m22", "m23", "m30", "m31", "m32", "m33",
}

local function vectorText(vector)
    if not vector then return "null" end
    return string.format("%.7f,%.7f,%.7f", vector.x, vector.y, vector.z)
end

local function matrixText(matrix)
    if not matrix then return "null" end
    local values = {}
    for _, fieldName in ipairs(MATRIX_FIELDS) do
        table.insert(values, string.format("%.7f", matrix[fieldName]))
    end
    return table.concat(values, ",")
end

local function reportHandModel(model)
    if not model then
        print(TAG .. "secondaryModel=null")
        return
    end

    print(TAG .. "secondaryModel parentBone=" .. tostring(model.parentBoneName)
        .. " attachmentSelf=" .. tostring(model.attachmentNameSelf)
        .. " attachmentParent=" .. tostring(model.attachmentNameParent)
        .. " scale=" .. tostring(model.scale))

    local attachmentName = model.attachmentNameSelf or model.parentBoneName
    local attachment = attachmentName and model:getAttachmentById(attachmentName) or nil
    if attachment then
        print(TAG .. "secondaryAttachment name=" .. tostring(attachmentName)
            .. " offset=" .. vectorText(attachment:getOffset())
            .. " rotate=" .. vectorText(attachment:getRotate())
            .. " bone=" .. tostring(attachment:getBone()))
    else
        print(TAG .. "secondaryAttachment name=" .. tostring(attachmentName) .. " missing")
    end
end

function PlayableAnimationLabRuntimeAudit.capture()
    local player = getSpecificPlayer(0)
    if not player then
        print(TAG .. "status=no-player")
        return
    end

    local animationPlayer = player:getAnimationPlayer()
    if not animationPlayer then
        print(TAG .. "status=no-animation-player")
        return
    end

    print(TAG .. "begin action=" .. tostring(player:getVariableString("PerformingAction"))
        .. " state=" .. tostring(player:getAnimationStateName()))
    reportHandModel(player.secondaryHandModel)

    for _, boneName in ipairs({ "Bip01_L_Hand", "Bip01_R_Hand", "Bip01_Prop2" }) do
        local index = animationPlayer:getSkinningBoneIndex(boneName, -1)
        if index < 0 then
            print(TAG .. "bone=" .. boneName .. " status=missing")
        else
            local matrix = animationPlayer:getModelTransformAt(index)
            print(TAG .. "bone=" .. boneName .. " index=" .. tostring(index)
                .. " matrix=" .. matrixText(matrix))
        end
    end
    print(TAG .. "end")
end

local function onKeyPressed(key)
    if key == Keyboard.KEY_F11 then
        PlayableAnimationLabRuntimeAudit.capture()
    end
end

Events.OnKeyPressed.Add(onKeyPressed)
