'use strict';
// Keyboard driver for the harness.
//
// Keys are pressed by setting cells in the emulated keyboard matrix and holding
// them for a number of emulated frames, which is how a real console (and hence
// Spectra2's KSCAN loop) sees them. Nothing here waits on wall-clock time.

/**
 * How long a key stays down and how long it stays up, in emulated frames. Stevie
 * scans the keyboard once per frame through Spectra2's kernel thread and blocks
 * the hook until the next frame, so a press has to span several frames of each;
 * the margins keep that working on the heavier 48 and 60 row modes too.
 */
const DEFAULTS = {hold: 6, gap: 10};

/** Named keys, expressed as TIKey constants resolved from js99er. */
const KEY_NAMES = {
    enter: ['Enter'],
    space: ['Space'],
    esc: ['Fctn', 'Digit9'],           // fctn 9
    del: ['Fctn', 'Digit1'],           // fctn 1
    ins: ['Fctn', 'Digit2'],           // fctn 2
    backspace: ['Fctn', 'KeyS'],       // fctn S
    left: ['Fctn', 'KeyS'],            // fctn S = cursor left
    right: ['Fctn', 'KeyD'],           // fctn D = cursor right
    down: ['Fctn', 'KeyX'],            // fctn X = cursor down
    up: ['Fctn', 'KeyE'],              // fctn E = cursor up
    home: ['Fctn', 'KeyH'],            // fctn H = start of line
    end: ['Fctn', 'KeyL'],             // fctn L = end of line
    pword: ['Fctn', 'KeyJ'],           // fctn J = previous word
    nword: ['Fctn', 'KeyK'],           // fctn K = next word
    top: ['Ctrl', 'KeyV'],             // ctrl V = buffer top
    bot: ['Ctrl', 'KeyB'],             // ctrl B = buffer end
    quit: ['Fctn', 'Equal'],           // fctn = (FCTN F1 on a PC keyboard)
    clear: ['Fctn', 'Digit5'],         // fctn 5 = CLEAR
    // TI function keys are fctn + digit; F10 is fctn + '='.
    f1: ['Fctn', 'Digit1'],
    f2: ['Fctn', 'Digit2'],
    f3: ['Fctn', 'Digit3'],
    f4: ['Fctn', 'Digit4'],
    f5: ['Fctn', 'Digit5'],
    f6: ['Fctn', 'Digit6'],
    f7: ['Fctn', 'Digit7'],
    f8: ['Fctn', 'Digit8'],
    f9: ['Fctn', 'Digit9'],            // Stevie: main menu
    f10: ['Fctn', 'Equal']             // Stevie: quit
};

function keyMatrix(machine) {
    // Keyboard.columns[col][row] is private TypeScript; at runtime it is the
    // nine arrays that KSCAN reads back through the CRU.
    return machine.keyboard().columns;
}

function setCell(machine, col, row, down) {
    keyMatrix(machine)[col][row] = down;
}

function releaseAll(machine) {
    const columns = keyMatrix(machine);
    for (let col = 0; col < 8; col++) {
        for (let row = 3; row <= 10; row++) setCell(machine, col, row, false);
    }
    machine.run(2);
}

/** Alpha lock decides letter case, exactly as on the console keyboard. */
function setAlphaLock(machine, on) {
    machine.keyboard().alphaLock = on;
    return machine;
}

function isAlphaLockOn(machine) {
    return machine.keyboard().alphaLock !== false;
}

/**
 * Hold a set of TIKeys (modifiers first), then release and idle for a while so
 * the next key press is seen as a new press rather than a repeat.
 *
 * @param {object} machine
 * @param {Array<{col:number,row:number}>} tiKeys
 * @param {object} [options] {hold, gap} frames, see DEFAULTS
 */
function pressTiKeys(machine, tiKeys, options = {}) {
    const hold = options.hold ?? DEFAULTS.hold;
    const gap = options.gap ?? DEFAULTS.gap;
    for (const key of tiKeys) setCell(machine, key.col, key.row, true);
    machine.run(hold);
    for (const key of tiKeys) setCell(machine, key.col, key.row, false);
    machine.run(gap);
    return machine;
}

/** Press a named key ('enter', 'down', 'del', ...). */
function press(machine, name, options) {
    const {TIKey} = machine;
    const names = KEY_NAMES[name];
    if (!names) {
        throw new Error(`Unknown key '${name}' (known: ${Object.keys(KEY_NAMES).join(', ')})`);
    }
    pressTiKeys(machine, names.map((n) => TIKey[n]), options);
    return machine;
}

/**
 * Hold a named key down without releasing it, and return the cells held.
 *
 * The key stays down across however many frames the caller runs - useful for
 * a key a program must see while it initialises, which a press() would miss
 * by releasing before the scan. Release with releaseKeys().
 */
function holdKey(machine, name) {
    const {TIKey} = machine;
    const names = KEY_NAMES[name];
    if (!names) {
        throw new Error(`Unknown key '${name}' (known: ${Object.keys(KEY_NAMES).join(', ')})`);
    }
    const keys = names.map((n) => TIKey[n]);
    for (const key of keys) setCell(machine, key.col, key.row, true);
    return keys;
}

/** Release the keys holdKey() returned, and let the machine settle. */
function releaseKeys(machine, keys) {
    for (const key of keys) setCell(machine, key.col, key.row, false);
    machine.run(2);
    return machine;
}

/**
 * The bare key for a name or character, without the shift a shifted character
 * would need: control chords such as ^g are Ctrl plus the unshifted key.
 */
function bareKey(machine, name) {
    const {TIKey} = machine;
    if (KEY_NAMES[name]) return KEY_NAMES[name].map((n) => TIKey[n]);
    // Direct js99er key names: 'Digit1', 'KeyG', 'Fctn', …
    const lower = name.toLowerCase();
    const direct = Object.keys(TIKey).find((key) => key.toLowerCase() === lower);
    if (direct) return [TIKey[direct]];
    if (name.length === 1) {
        const upper = name.toUpperCase();
        if (/^[A-Z]$/.test(upper)) return [TIKey['Key' + upper]];
        if (/^[0-9]$/.test(upper)) return [TIKey['Digit' + upper]];
        // Punctuation: take the unshifted key out of js99er's character table.
        const key = machine.KeyMapper.getKeyFromKey(name) || machine.KeyMapper.getKeyFromKey(upper);
        if (key && key.tiKeys) {
            const bare = key.tiKeys.filter((tiKey) => tiKey !== TIKey.Shift && tiKey !== TIKey.Fctn);
            if (bare.length) return bare;
        }
    }
    throw new Error(`Unknown key '${name}'`);
}

/** Press a control combination the way Stevie documents it, e.g. 'ctrl+g'. */
function combo(machine, chord, options) {
    const {TIKey} = machine;
    const parts = chord.toLowerCase().split('+');
    const last = parts.pop();
    const keys = [];
    for (const part of parts) {
        if (part === 'ctrl') keys.push(TIKey.Ctrl);
        else if (part === 'shift') keys.push(TIKey.Shift);
        else if (part === 'fctn') keys.push(TIKey.Fctn);
        else throw new Error(`Unknown modifier '${part}' in chord '${chord}'`);
    }
    keys.push(...bareKey(machine, last));
    // A named key such as 'down' already carries fctn; drop duplicates.
    const unique = [];
    for (const key of keys) {
        if (!unique.some((other) => other.col === key.col && other.row === key.row)) unique.push(key);
    }
    pressTiKeys(machine, unique, options);
    return machine;
}

function charToTiKeys(machine, char) {
    const {KeyMapper} = machine;
    // With alpha lock on the console has to be told to shift for lower case, so
    // letters are looked up upper case - same as js99er's own key simulator.
    const lookup = /[a-z]/.test(char) && isAlphaLockOn(machine) ? char.toUpperCase() : char;
    const key = KeyMapper.getKeyFromKey(lookup) || KeyMapper.getKeyFromKey(char);
    if (!key || !key.tiKeys || key.tiKeys.length === 0) {
        throw new Error(`No TI keyboard mapping for '${char}'`);
    }
    return key.tiKeys;
}

/** Type a string. Newlines become ENTER. */
function type(machine, text, options) {
    for (const char of String(text)) {
        if (char === '\n') press(machine, 'enter', options);
        else pressTiKeys(machine, charToTiKeys(machine, char), options);
    }
    return machine;
}

module.exports = {pressTiKeys, press, combo, bareKey, type, releaseAll, setAlphaLock,
                  isAlphaLockOn, holdKey, releaseKeys, KEY_NAMES, DEFAULTS};
