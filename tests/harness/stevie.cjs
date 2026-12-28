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
    lineNum:     {symbol: 'tv.linenum.visible', address: 0xa2e4, kind: 'flag'},
    autoUnpack:  {symbol: 'tib.autounpk',     address: 0xa0c0, kind: 'flag'},
    autoLock:    {symbol: 'edb.autolock',     address: 0xa5dc, kind: 'flag'},
    font:        {symbol: 'tv.fontidx',       address: 0xa048, kind: 'number'},
    colorScheme: {symbol: 'tv.colorscheme',   address: 0xa212, kind: 'number'},
    files:       {symbol: 'edb.table.limit',  address: 0xa6e4, kind: 'number'},
    lineTerm:    {symbol: 'tv.lineterm',      address: 0xa23c, kind: 'number'},
    device:      {symbol: 'tv.devpath',       address: 0xa294, kind: 'text'},
    clipboard:   {symbol: 'tv.clip.fname',    address: 0xf840, kind: 'text'},
    printer:     {symbol: 'tv.printer.fname', address: 0xf7f0, kind: 'text'},
    history:     {symbol: 'cfg.hist.enabled', address: 0xaa00, kind: 'flag'},
    histFile:    {symbol: 'cfg.hist.fname',   address: 0xaa04, kind: 'text'},
    favorites:   {symbol: 'cfg.fav.fname',    address: 0xfa02, kind: 'text'},
    resume:      {symbol: 'cfg.hist.resume',  address: 0xada0, kind: 'flag'},
    preview:     {symbol: 'pv.on',            address: 0xff22, kind: 'flag'}
};

/**
 * Editor and file-handle state a file-I/O case reads back.
 *
 * Like OPTIONS these are the labels of src/modules/equ.asm; cases/fileio.test.cjs
 * compares them with the assembler's listing so a moved struct fails a test
 * instead of silently reading the wrong memory.
 */
const FILE_STATE = {
    lines:     {symbol: 'edb.lines',   address: 0xa504},   // lines in the editor buffer
    pabStatus: {symbol: 'fh.pabstat',  address: 0xa438},   // status code the DSR reported (io.err.*)
    ioResult:  {symbol: 'fh.ioresult', address: 0xa43a}    // status register after the last DSR call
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
 * Frames a file operation may take.
 *
 * Stevie reads and writes one disk record per pass and redraws the progress
 * indicator on the way, so a four-figure number of lines runs well past the
 * 600-frame default of machine.waitFor (a 1200-line load takes about 3000
 * frames on an emulated console).
 */
const FILE_TIMEOUT = 8000;

/** Frames a message pane needs to finish drawing. */
const MESSAGE_SETTLE = 6;

/** The I/O failure Stevie shows for the last file operation, or null. */
function ioFailure(machine) {
    const rows = machine.screen().map((row) => row.trimEnd())
                     .filter((row) => /Failed (loading|saving|copying|printing|deleting)|I\/O error code:/i.test(row));
    return rows.length ? rows.join(' | ') : null;
}

/**
 * The top status line without its leading slot tag field.
 *
 * Since the tag moved to the column-0 field (§11.25/Q10) every line leads
 * with a fixed 3-column "#N" field - single-digit numbers are space-padded
 * ("#1 "), two-digit numbers fill the field exactly ("#10") - so a wait that
 * compares the raw line against a bare filename never matches. Dropping the
 * first three characters restores the pre-tag format for the comparison.
 */
const SLOT_TAG_WIDTH = 3;
function topLineContent(machine) {
    const row = machine.screen()[0] ?? '';
    return row.slice(SLOT_TAG_WIDTH).replace(/^\s+/, '');
}

/** The status code in the "I/O error code:" line, or null when none is shown. */
function ioErrorCode(machine) {
    const match = machine.text().match(/I\/O error code:\s*(\d+)/i);
    return match ? Number(match[1]) : null;
}

/**
 * Run frames until the message pane is empty again.
 *
 * A one-shot task clears the top line and the error pane about a second after
 * an operation ended; starting the next operation on top of a stale message
 * would read that message instead of the new result.
 */
function clearMessage(machine, {timeout = 200} = {}) {
    for (let waited = 0; waited < timeout; waited++) {
        if (!ioFailure(machine) && !/\bdone\b/i.test(machine.screen()[0])) return machine;
        machine.run(1);
    }
    return machine;
}

/**
 * Wait for a file operation to end, reporting a failure as soon as it shows.
 *
 * @param {object} machine
 * @param {(machine) => boolean} done  true once the operation completed
 * @param {object} [options] timeout and the name to put in the error message
 */
function waitFileOperation(machine, done, {timeout = FILE_TIMEOUT, label = 'file operation'} = {}) {
    machine.waitFor((m) => {
        const failure = ioFailure(m);
        if (failure) {
            // The "I/O error code:" line is drawn a frame after the headline,
            // so let the message finish before handing it to the caller.
            m.run(MESSAGE_SETTLE);
            throw new Error(`${label} failed: ${ioFailure(m)}\n${require('./screen.cjs').dumpScreen(m)}`);
        }
        return done(m);
    }, {timeout, message: `${label} to finish`});
    return machine;
}

/**
 * Load a file through the "Open file" dialog (^O).
 *
 * F3 clears the device the dialog prefills, so the path given here is what
 * Stevie opens. "Load done" in the top line is cleared by a one-shot task
 * after about a second - which in the tall modes can be gone before the first
 * check - so the file name that stays in the top line is the signal to wait
 * for. AUTOLOCK (off by default) locks the buffer afterwards when the settings
 * file asks for it - a case that boots with 'autolock = on' and wants to type
 * must unlock first (^U).
 *
 * A file that Stevie cannot read throws with the message pane in the error
 * instead of timing out on the missing file name.
 */
function openFile(machine, name, options = {}) {
    const {timeout = FILE_TIMEOUT} = options;
    clearMessage(machine);
    machine.combo('ctrl+o').run(20).press('f3').run(5);
    machine.type(name).run(5);
    machine.press('enter');
    // Stage-2b (WIP open-into-buffer): once the editor is beyond its
    // boot-pristine state, an open raises the "Load into buffer" post-pick
    // prompt; a bare ENTER answers it (auto #1), and an occupied target
    // then shows "Buffer in use" needing a second ENTER (D2 confirm).
    // Answering here keeps every existing test on its pre-feature
    // semantics (default auto-load); the prompt behaviour itself is
    // covered case-by-case in loadbuf.test.cjs.
    machine.run(30);
    for (let round = 0; round < 5; round++) {
        const text = machine.text();
        if (/Load into buffer/.test(text) || /Buffer in use/.test(text)) {
            machine.press('enter').run(15);
            continue;
        }
        break;
    }
    const wanted = String(name).toUpperCase();
    waitFileOperation(machine, (m) => topLineContent(m).toUpperCase().startsWith(wanted),
                      {timeout, label: `Loading ${name}`});
    machine.run(SETTLE * 5);
    return machine;
}

/**
 * Save the editor buffer through the "Save file" dialog (^S).
 *
 * F6 toggles the line termination character (the hint line of the dialog shows
 * the state); pass `lineTerm: true` to write records that end in CR.
 */
function saveFile(machine, name, options = {}) {
    const {timeout = FILE_TIMEOUT, lineTerm = false} = options;
    clearMessage(machine);
    machine.combo('ctrl+s').run(30);
    if (lineTerm) machine.press('f6').run(10);
    machine.press('f3').run(5);
    machine.type(name).run(5);
    machine.press('enter');
    waitFileOperation(machine, (m) => /save done/i.test(topLineContent(m)),
                      {timeout, label: `Saving ${name}`});
    machine.run(SETTLE * 5);
    return machine;
}

/**
 * Boot into the Stevie editor with an empty buffer.
 *
 * @param {object} [options] passed through to createMachine (mode, vdp, image…);
 *   `holdKey` names a key held down through the editor's initialisation
 *   ('space', 'down', …) - Stevie scans the keyboard once while it boots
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

    // Stevie's own geometry goes on the machine before the wait below: screen
    // reads fall back to the rows the VDP exposes, and in the tall modes that
    // is fewer rows than Stevie uses - the bottom help line sits below them.
    // A startup that loads a file (RESUME = ON) has no "[New file]" top line
    // to fall back on, so the help line has to be readable from the start.
    machine.stevie = {
        mode,
        rows: modeInfo(mode).rows,
        cols: 80,
        menuEntry: entry,
        configWord: LAYOUT.configWord
    };

    // A key the test holds through the editor's initialisation: it goes down
    // before Stevie's first frames run and is released once the UI is up.
    // Stevie scans the keyboard once while it boots (the RESUME option), so a
    // held key reaches it - press() would release long before that scan.
    const input = require('./input.cjs');
    const held = options.holdKey ? input.holdKey(machine, options.holdKey) : null;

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

    if (held) input.releaseKeys(machine, held);
    machine.run(SETTLE);

    /** Open a file through the dialog, waiting for "Load done". */
    machine.openFile = (name, options) => openFile(machine, name, options);
    /** Save the buffer through the dialog, waiting for "Save done". */
    machine.saveFile = (name, options) => saveFile(machine, name, options);
    /** The message pane's I/O failure text, or null when there is none. */
    machine.ioFailure = () => ioFailure(machine);
    /** The status code Stevie reports for the last failed operation. */
    machine.ioErrorCode = () => ioErrorCode(machine);
    /** Editor and file-handle state (see FILE_STATE). */
    machine.fileState = () => Object.fromEntries(
        Object.entries(FILE_STATE)
              .map(([name, entry]) => [name, machine.peek16(entry.address)]));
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
 * Is the editor on screen? The bottom help line is the signal in every mode -
 * machine.stevie carries Stevie's row count from before the first frame, so
 * screen reads reach it even in the tall modes - and the "[New file]" top line
 * is a second signal for a startup that draws no file.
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

module.exports = {bootStevie, isReady, stevieMenuEntry, typeLines, pressUntil, openFile, saveFile,
                  ioFailure, ioErrorCode, clearMessage, waitFileOperation, topLineContent, MESSAGE_SETTLE,
                  option, historyList, LAYOUT, OPTIONS, FILE_STATE, HISTORY, READY, NO_VDP, SETTLE,
                  FILE_TIMEOUT};
