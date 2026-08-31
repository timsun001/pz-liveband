PlayableGuitarTheory = PlayableGuitarTheory or {}

PlayableGuitarTheory.KeyNames = {
    "C", "Db", "D", "Eb", "E", "F",
    "F#", "G", "Ab", "A", "Bb", "B",
}

PlayableGuitarTheory.NoteNames = {
    "C", "C#", "D", "D#", "E", "F",
    "F#", "G", "G#", "A", "A#", "B",
}

PlayableGuitarTheory.SoundIds = {
    "C3", "Cs3", "D3", "Ds3", "E3", "F3",
    "Fs3", "G3", "Gs3", "A3", "As3", "B3",
    "C4", "Cs4", "D4", "Ds4", "E4", "F4",
    "Fs4", "G4", "Gs4", "A4", "As4", "B4",
}

PlayableGuitarTheory.FunctionNames = { "I", "ii", "iii", "IV", "V", "vi", "vii\194\176" }

local MAJOR_SCALE = { 0, 2, 4, 5, 7, 9, 11 }
local DIATONIC_ROOT_NAMES = {
    { "C", "D", "E", "F", "G", "A", "B" },
    { "Db", "Eb", "F", "Gb", "Ab", "Bb", "C" },
    { "D", "E", "F#", "G", "A", "B", "C#" },
    { "Eb", "F", "G", "Ab", "Bb", "C", "D" },
    { "E", "F#", "G#", "A", "B", "C#", "D#" },
    { "F", "G", "A", "Bb", "C", "D", "E" },
    { "F#", "G#", "A#", "B", "C#", "D#", "E#" },
    { "G", "A", "B", "C", "D", "E", "F#" },
    { "Ab", "Bb", "C", "Db", "Eb", "F", "G" },
    { "A", "B", "C#", "D", "E", "F#", "G#" },
    { "Bb", "C", "D", "Eb", "F", "G", "A" },
    { "B", "C#", "D#", "E", "F#", "G#", "A#" },
}
local CHORD_INTERVALS = {
    { 0, 4, 7 },
    { 0, 3, 7 },
    { 0, 3, 7 },
    { 0, 4, 7 },
    { 0, 4, 7 },
    { 0, 3, 7 },
    { 0, 3, 6 },
}
local CHORD_SUFFIXES = { "", "m", "m", "", "", "m", "\194\176" }

local function isIntegerInRange(value, minimum, maximum)
    return type(value) == "number" and value == math.floor(value)
        and value >= minimum and value <= maximum
end

function PlayableGuitarTheory.getNoteLabel(noteIndex, baseOctave)
    if not isIntegerInRange(noteIndex, 0, 23) then
        return nil
    end
    local pitchClass = noteIndex % 12
    local octave = (baseOctave or 3) + math.floor(noteIndex / 12)
    return PlayableGuitarTheory.NoteNames[pitchClass + 1] .. tostring(octave)
end

function PlayableGuitarTheory.getSoundName(noteIndex, voice)
    if not isIntegerInRange(noteIndex, 0, 23) then
        return nil
    end
    local prefix = voice and voice ~= "Guitar"
        and ("PlayableGuitar_" .. voice .. "_Note_") or "PlayableGuitar_Note_"
    return prefix .. PlayableGuitarTheory.SoundIds[noteIndex + 1]
end

function PlayableGuitarTheory.getChord(keyIndex, degree)
    if not isIntegerInRange(keyIndex, 0, 11) or not isIntegerInRange(degree, 1, 7) then
        return nil
    end

    local pitchClass = (keyIndex + MAJOR_SCALE[degree]) % 12
    local intervals = CHORD_INTERVALS[degree]
    local notes = {}
    for index = 1, #intervals do
        notes[index] = pitchClass + intervals[index]
    end

    return {
        keyIndex = keyIndex,
        degree = degree,
        functionalName = PlayableGuitarTheory.FunctionNames[degree],
        chordName = DIATONIC_ROOT_NAMES[keyIndex + 1][degree] .. CHORD_SUFFIXES[degree],
        notes = notes,
    }
end

function PlayableGuitarTheory.notePerformance(noteIndex)
    if not isIntegerInRange(noteIndex, 0, 23) then
        return nil
    end
    return "n:" .. tostring(noteIndex)
end

function PlayableGuitarTheory.chordPerformance(keyIndex, degree)
    if not PlayableGuitarTheory.getChord(keyIndex, degree) then
        return nil
    end
    return "c:" .. tostring(keyIndex) .. ":" .. tostring(degree)
end

function PlayableGuitarTheory.resolvePerformance(performance)
    if type(performance) ~= "string" then
        return nil
    end

    local noteText = performance:match("^n:(%d+)$")
    if noteText then
        local noteIndex = tonumber(noteText)
        if isIntegerInRange(noteIndex, 0, 23) then
            return { kind = "note", notes = { noteIndex } }
        end
        return nil
    end

    local keyText, degreeText = performance:match("^c:(%d+):(%d+)$")
    if keyText and degreeText then
        local chord = PlayableGuitarTheory.getChord(tonumber(keyText), tonumber(degreeText))
        if chord then
            chord.kind = "chord"
            return chord
        end
    end
    return nil
end

return PlayableGuitarTheory
