'use strict';
// Stevie-specific startup on top of the generic machine.
//
// The console boots into its cartridge menu, so reaching the editor takes three
// steps: dismiss the title screen, pick the Stevie entry, then wait for the
// editor to draw itself. Everything else in a test starts from there.

const {createMachine} = require('./machine.cjs');
const {modeInfo} = require('./config.cjs');

/** Text Stevie shows when the VDP check in main.asm fails, then halts. */
const NO_VDP = /CANNOT RUN/;
/** Bottom help line, present in every VDP mode. */
const READY = /F9-Menu/;
/**
 * Frames to let the editor settle after its first sign of life. The panes are
 * drawn by a task (`task.vdp.panes`) and the top line lands a frame before the
 * status line, so reading the screen the instant it says "[New file]" sees a
 * half-drawn UI.
 */
const SETTLE = 8;

/**
 * A few CPU addresses Stevie keeps state in, for white-box assertions.
 * Source: docs/devs/memory-map.md and spectra2's memsetup.equ (ws1 => >8300,
 * and per registers.equ the flags live in R2 of that workspace).
 */
const LAYOUT = {
    configWord: 0x8304        // Spectra2 CONFIG flags, bit 1 = F18A present
};

/**
 * The options the settings file (DSK1.STEVCFG) controls.
 *
 * Addresses are the labels of src/modules/equ.asm; cases/settings.test.cjs
 * compares them with the assembler's listing (harness/symbols.cjs) so a moved
 * struct fails a test instead of silently asserting on the wrong memory.
 *
 * A flag is "on" when it is not zero: Stevie stores >ffff but fb.calc.scrrows
 * normalises the ruler flag to >0001 with ABS, so tests must not compare with
 * >ffff. Numbers are as Stevie keeps them (fonts count from one, the line
 * termination word holds mode in the MSB and the ASCII code in the LSB). Text
 * options are TI strings: a length byte followed by the characters.
 */
const OPTIONS = {
    autoinsert:  {symbol: 'edb.autoinsert',   address: 0xa50c, kind: 'flag'},
    lineLength:  {symbol: 'tv.show.linelen',  address: 0xa23e, kind: 'flag'},
    clock:       {symbol: 'tv.clock.state',   address: 0xa240, kind: 'flag'},
    ruler:       {symbol: 'tv.ruler.visible', address: 0xa210, kind: 'flag'},
    autoUnpack:  {symbol: 'tib.autounpk',     address: 0xa0c0, kind: 'flag'},
    locked:      {symbol: 'edb.locked',       address: 0xa5da, kind: 'flag'},
    font:        {symbol: 'tv.fontidx',       address: 0xa048, kind: 'number'},
    colorScheme: {symbol: 'tv.colorscheme',   address: 0xa212, kind: 'number'},
    lineTerm:    {symbol: 'tv.lineterm',      address: 0xa23c, kind: 'number'},
    device:      {symbol: 'tv.devpath',       address: 0xa294, kind: 'text'},
    clipboard:   {symbol: 'tv.clip.fname',    address: 0xf840, kind: 'text'},
    printer:     {symbol: 'tv.printer.fname', address: 0xf7f0, kind: 'text'},
    history:     {symbol: 'cfg.hist.enabled', address: 0xaa00, kind: 'flag'},
    histFile:    {symbol: 'cfg.hist.fname',   address: 0xaa04, kind: 'text'}
};

/** Where Stevie keeps the file history in RAM (see cfg.hist.struct). */
const HISTORY = {
    top: 0xaa00,
    count: 0xaa02,      // Number of entries read or recorded
    entrySize: 62,      // Length byte + up to 60 characters, padded to even
    list: 0xaa80,       // Entries, most recent first
    max: 10
};

/** The RAM history list: array of device and filename strings. */
function historyList(machine) {
    const entries = [];
    for (let i = 0; i < HISTORY.max; i++) {
        const address = HISTORY.list + i * HISTORY.entrySize;
        const length = machine.peek8(address);
        let text = '';
        for (let k = 0; k < length; k++) text += String.fromCharCode(machine.peek8(address + 1 + k));
        entries.push(text);
    }
    return entries.slice(0, machine.peek16(HISTORY.count));
}

/** Current value of a Stevie option: boolean, number or string. */
function option(machine, name) {
    const entry = OPTIONS[name];
    if (!entry) {
        throw new Error(`Unknown Stevie option ${name} (known: ${Object.keys(OPTIONS).join(', ')})`);
    }
    if (entry.kind === 'flag') return machine.peek16(entry.address) !== 0;
    if (entry.kind === 'number') return machine.peek16(entry.address);
    const length = machine.peek8(entry.address);
    let text = '';
    for (let i = 0; i < length; i++) text += String.fromCharCode(machine.peek8(entry.address + 1 + i));
    return text;
}

/**
 * Load a file through the "Open file" dialog (^O).
 *
 * F3 clears the device the dialog prefills, so the path given here is what
 * Stevie opens. "Load completed" in the top line is cleared by a one-shot task
 * after about a second - which in the tall modes can be gone before the first
 * check - so the file name that stays in the top line is the signal to wait
 * for. Loading locks the buffer afterwards (pre-existing behaviour); a case
 * that types on must unlock first (^U).
 */
function openFile(machine, name) {
    machine.combo('ctrl+o').run(20).press('f3').run(5);
    machine.type(name).run(5);
    machine.press('enter');
    const wanted = String(name).toUpperCase();
    machine.waitFor((m) => m.screen()[0].toUpperCase().startsWith(wanted),
                    {timeout: 600, message: `the top line to show ${wanted}`});
    machine.run(SETTLE * 5);
    return machine;
}

/**
 * Boot into the Stevie editor with an empty buffer.
 *
 * @param {object} [options] passed through to createMachine (mode, vdp, image…)
 * @returns {object} the machine, ready for input
 */
function bootStevie(options = {}) {
    const mode = options.mode || process.env.STEVIE_TEST_MODE || '3080';
    const machine = createMachine({...options, mode, boot: false});
    machine.loadCartridge(options.image || require('./config.cjs').imagePath(mode));

    // Power-up: the console shows its title screen and waits for a key, then
    // lists the cartridge menu. GPL only reads the keyboard once it has drawn,
    // so press repeatedly until the menu answers - like a user mashing a key.
    const timeout = options.timeout ?? 900;
    const menuShown = (m) => /FOR\s+STEVIE/i.test(m.text({rows: 12}));
    if (!pressUntil(machine, menuShown, {key: 'space', timeout})) {
        throw new Error(`The cartridge menu never offered Stevie.\n${machine.dump()}`);
    }
    const entry = stevieMenuEntry(machine);
    if (options.menuEntry) {
        if (String(options.menuEntry) !== entry) {
            throw new Error(`Stevie is menu entry ${entry}, not ${options.menuEntry}:\n${machine.dump()}`);
        }
    }
    machine.type(entry);

    // The editor turns the screen off while it initialises, then draws its UI.
    try {
        machine.waitFor((m) => isReady(m) || NO_VDP.test(m.text()), {timeout,
                                                                     message: 'the Stevie editor'});
        if (NO_VDP.test(machine.text())) {
            throw new Error(`${describeFailure(machine)}\n${machine.dump()}`);
        }
    } catch (error) {
        const why = describeFailure(machine);
        throw new Error(why ? `${error.message}\n${why}` : error.message);
    }

    machine.run(SETTLE);

    /** Open a file through the dialog, waiting for "Load completed". */
    machine.openFile = (name) => openFile(machine, name);
    machine.stevie = {
        mode,
        rows: modeInfo(mode).rows,
        cols: 80,
        menuEntry: entry,
        configWord: LAYOUT.configWord
    };
    /** Spectra2's CONFIG flags word (bit 1 = F18A/PICO9918 found). */
    machine.stevieConfig = () => machine.peek16(LAYOUT.configWord);
    /** Current value of an option from the settings file (see OPTIONS). */
    machine.option = (name) => option(machine, name);
    /** The file history Stevie keeps in RAM, most recent first. */
    machine.history = () => historyList(machine);
    return machine;
}

/**
 * Press a key every few frames until `predicate` holds. Returns false on
 * timeout; the caller decides what that means.
 */
function pressUntil(machine, predicate, {key = 'space', timeout = 900} = {}) {
    const input = require('./input.cjs');
    const cycle = input.DEFAULTS.hold + input.DEFAULTS.gap; // frames a press() burns
    for (let waited = 0; waited < timeout; waited += cycle) {
        if (predicate(machine)) return true;
        machine.press(key);
    }
    return predicate(machine);
}

/**
 * Is the editor on screen? The bottom help line is not always readable (in the
 * 48 and 60 row modes it sits below the rows the VDP exposes as text), so the
 * unnamed buffer in the top line is the primary signal.
 */
function isReady(machine) {
    if (NO_VDP.test(machine.text())) return false;
    const info = require('./screen.cjs').screenInfo(machine.vdp());
    if (info.modeName !== 'TEXT_80') return false;
    const topline = machine.screen({rows: 1})[0] ?? '';
    return /\[New file\]/.test(topline) || READY.test(machine.text());
}

/** Explain why boot stopped: wrong VDP, or whatever the screen shows instead. */
function describeFailure(machine) {
    const text = machine.text();
    if (NO_VDP.test(text)) {
        const wanted = machine.settings.getVDP();
        return `Stevie refused to run: the emulator did not present an ${wanted} VDP. ` +
               'Stevie needs an F18A or PICO9918 (see settings.vdp).';
    }
    const log = machine.emulatorLog().slice(-5);
    return log.length ? `Last emulator log: ${log.join(' | ')}` : '';
}

/** Which menu number starts Stevie? ("2 FOR STEVIE 2.2.4-30" → "2") */
function stevieMenuEntry(machine) {
    const match = machine.text({rows: 12}).match(/\b(\d)\s+FOR\s+STEVIE\b/i);
    if (!match) throw new Error(`Cannot find the Stevie entry in the cartridge menu:\n${machine.dump()}`);
    return match[1];
}

/** Type a multi-line string into the editor (ENTER between lines). */
function typeLines(machine, lines, options) {
    const text = Array.isArray(lines) ? lines.join('\n') : lines;
    machine.type(text, options);
    return machine;
}

module.exports = {bootStevie, isReady, stevieMenuEntry, typeLines, pressUntil, openFile,
                  option, historyList, LAYOUT, OPTIONS, HISTORY, READY, NO_VDP, SETTLE};
