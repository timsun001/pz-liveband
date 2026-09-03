PlayableGuitarInstruments = PlayableGuitarInstruments or {}

PlayableGuitarInstruments.Definitions = {
    {
        id = "acoustic_guitar", fullTypes = { "Base.GuitarAcoustic" },
        voice = "Guitar", polyphonic = true, baseOctave = 3, twoHanded = true,
        actionAnim = "PlayGuitar", playModel = "PlayableGuitar_Acoustic_Play",
    },
    {
        id = "electric_guitar", fullTypes = { "Base.GuitarElectric" },
        voice = "ElectricGuitar", polyphonic = true, baseOctave = 3, twoHanded = true,
        actionAnim = "PlayGuitar",
    },
    {
        id = "electric_bass", fullTypes = { "Base.GuitarElectricBass" },
        voice = "Bass", polyphonic = false, baseOctave = 2, twoHanded = true,
        actionAnim = "PlayGuitar",
    },
    {
        id = "banjo", fullTypes = { "Base.Banjo" },
        voice = "Banjo", polyphonic = true, baseOctave = 3, twoHanded = true,
        actionAnim = "PlayGuitar",
    },
    {
        id = "keytar", fullTypes = { "Base.Keytar" },
        voice = "Keytar", polyphonic = true, baseOctave = 3, twoHanded = true,
        actionAnim = "PlayGuitar",
    },
    {
        id = "violin", fullTypes = { "Base.Violin" },
        voice = "Violin", polyphonic = false, baseOctave = 3, twoHanded = false,
        actionAnim = "CraftWeapon1H",
    },
    {
        id = "flute", fullTypes = { "Base.Flute" },
        voice = "Flute", polyphonic = false, baseOctave = 4, twoHanded = false,
        actionAnim = "BlowGlass",
    },
    {
        id = "saxophone", fullTypes = { "Base.Saxophone" },
        voice = "Saxophone", polyphonic = false, baseOctave = 3, twoHanded = false,
        actionAnim = "BlowGlass",
    },
    {
        id = "trumpet", fullTypes = { "Base.Trumpet" },
        voice = "Trumpet", polyphonic = false, baseOctave = 3, twoHanded = false,
        actionAnim = "BlowGlass",
    },
    {
        id = "harmonica", fullTypes = { "Base.Harmonica" },
        voice = "Harmonica", polyphonic = false, baseOctave = 4, twoHanded = false,
        actionAnim = "BlowGlass",
    },
    {
        id = "whistle", fullTypes = { "Base.Whistle", "Base.Whistle_Bone" },
        voice = "Whistle", polyphonic = false, baseOctave = 5, twoHanded = false,
        actionAnim = "BlowGlass",
    },
    {
        id = "piano", fullTypes = {}, voice = "Piano",
        polyphonic = true, baseOctave = 3, twoHanded = false, worldObject = true,
        actionAnim = "Craft",
    },
}

local BY_ID = {}
local BY_FULL_TYPE = {}
for _, definition in ipairs(PlayableGuitarInstruments.Definitions) do
    BY_ID[definition.id] = definition
    for _, fullType in ipairs(definition.fullTypes) do
        BY_FULL_TYPE[fullType] = definition
    end
end

function PlayableGuitarInstruments.getById(instrumentId)
    return BY_ID[instrumentId]
end

function PlayableGuitarInstruments.getByFullType(fullType)
    return BY_FULL_TYPE[fullType]
end

function PlayableGuitarInstruments.getHeld(character)
    if not character then return nil, nil end
    local primary = character:getPrimaryHandItem()
    if primary then
        local definition = BY_FULL_TYPE[primary:getFullType()]
        if definition then return primary, definition end
    end
    local secondary = character:getSecondaryHandItem()
    if secondary then
        local definition = BY_FULL_TYPE[secondary:getFullType()]
        if definition then return secondary, definition end
    end
    return nil, nil
end

function PlayableGuitarInstruments.supportsPerformance(definition, resolved)
    if not definition or not resolved then return false end
    return resolved.kind == "note" or (resolved.kind == "chord" and definition.polyphonic)
end

local function isPianoObject(object)
    local properties = object and object:getProperties()
    if not properties then return false end
    local customName = properties:has("CustomName") and properties:get("CustomName") or nil
    local groupName = properties:has("GroupName") and properties:get("GroupName") or nil
    return customName == "Piano" or customName == "Grand Piano" or groupName == "Piano"
end

PlayableGuitarInstruments.isPianoObject = isPianoObject

function PlayableGuitarInstruments.findNearbyPiano(character, radius)
    local center = character and character:getCurrentSquare()
    if not center then return nil, nil end
    local searchRadius = radius or 2
    for zOffset = -1, 1 do
        for xOffset = -searchRadius, searchRadius do
            for yOffset = -searchRadius, searchRadius do
                local square = getCell():getGridSquare(
                    center:getX() + xOffset, center:getY() + yOffset, center:getZ() + zOffset
                )
                if square then
                    local objects = square:getObjects()
                    for index = 0, objects:size() - 1 do
                        local object = objects:get(index)
                        if isPianoObject(object) then return object, square end
                    end
                end
            end
        end
    end
    return nil, nil
end

return PlayableGuitarInstruments
