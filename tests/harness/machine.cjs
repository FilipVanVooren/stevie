'use strict';
// Boot a TI-99/4A in Node with the js99er emulator core, without a browser.
//
// Everything runs from an explicit frame loop: tests call run(n) and the CPU,
// VDP and F18A GPU advance exactly n frames. No wall-clock time is involved, so
// two runs of the same test see the same machine state.

const fs = require('node:fs');
const path = require('node:path');
const {createRequire} = require('node:module');

const {js99erHome, imagePath, modeInfo} = require('./config.cjs');
const {installDom} = require('./dom.cjs');
const {loadWasmService} = require('./wasm.cjs');

let emulator = null;

/**
 * Require the js99er TypeScript sources through ts-node (same approach as
 * js99er's own tools/*-test.cjs). Must happen after installDom(): jQuery picks
 * its export at require time.
 */
function loadEmulator(js99er) {
    if (emulator) return emulator;

    process.env.TS_NODE_TRANSPILE_ONLY = 'true';
    process.env.TS_NODE_COMPILER_OPTIONS = JSON.stringify({
        module: 'commonjs',
        moduleResolution: 'node',
        target: 'es2022',
        experimentalDecorators: true,
        emitDecoratorMetadata: false,
        useDefineForClassFields: false,
        esModuleInterop: true,
        allowJs: true
    });
    require(path.join(js99er, 'node_modules', 'ts-node', 'register', 'transpile-only'));
    // Some js99er services reach into @angular/common; keep the JIT compiler
    // loaded so partially compiled libraries can be declared (as js99er's own
    // Node test scripts do). Resolve it as js99er itself would.
    createRequire(path.join(js99er, 'index.js'))('@angular/compiler');

    const at = (rel) => require(path.join(js99er, 'src', 'app', rel));
    emulator = {
        TI994A: at('emulator/classes/ti994a.ts').TI994A,
        Settings: at('classes/settings.ts').Settings,
        Software: at('classes/software.ts').Software,
        KeyMapper: at('classes/key-mapper.ts').KeyMapper,
        TIKey: at('classes/key-mapper.ts').TIKey,
        DiskImage: at('emulator/classes/disk-image.ts').DiskImage
    };
    return emulator;
}

/**
 * Create an emulated console.
 *
 * @param {object} [options]
 * @param {string} [options.mode]     Stevie VDP mode (2480/3080/4880/6080)
 * @param {string} [options.vdp]      'F18A' | 'PICO9918' | 'TMS9918A' | 'V9938'
 * @param {string} [options.ram]      'SAMS1M' (Stevie needs SAMS) | '32K' | ...
 * @param {string} [options.disk]     'NONE' | 'GENERIC' | 'TIFDC' | 'MYARC'
 * @param {string} [options.image]    cartridge image file; defaults to the build
 *                                    output for `mode`
 * @param {boolean} [options.loadCartridge] set false for a bare console
 */
function createMachine(options = {}) {
    const js99er = options.js99er || js99erHome();
    const mode = options.mode || process.env.STEVIE_TEST_MODE || '3080';
    const info = modeInfo(mode);

    const dom = installDom(js99er);
    const wasmService = loadWasmService(js99er);
    const {TI994A, Settings, Software, KeyMapper, TIKey} = loadEmulator(js99er);

    const settings = new Settings();
    settings.setVDP(options.vdp || info.vdp);
    settings.setRAM(options.ram || 'SAMS1M');
    settings.setDisk(options.disk || 'NONE');
    settings.setSoundEnabled(options.sound === true);
    settings.setSpeechEnabled(false);
    settings.setGoogleDriveEnabled(false);
    settings.setTIPI(options.tipi || 'NONE');
    settings.setRAMDisk('NONE');
    settings.setSIDMasterEnabled(false);
    settings.setPCKeyboardEnabled(true); // keeps the keyboard off the DOM entirely

    // Disk images are optional: pass buffers keyed by drive name.
    const diskImages = [];
    for (let i = 0; i < 3; i++) {
        const image = options.disks ? options.disks[`DSK${i + 1}`] : null;
        if (image) {
            const diskImage = new (loadEmulator(js99er).DiskImage)(`DSK${i + 1}`, () => {});
            diskImage.loadBinaryImage(image instanceof Uint8Array ? image : new Uint8Array(image));
            diskImages.push(diskImage);
        } else {
            diskImages.push(undefined);
        }
    }

    // Start recording the emulator's own log before it assembles the machine,
    // so messages emitted during construction are available to tests.
    const logCapture = require('./log.cjs').installLogCapture(js99er);

    // databaseService is only used for save states; the harness never saves one.
    const console_ = new TI994A(dom.document, dom.canvas, diskImages, settings, null,
                                wasmService, () => {});
    // The constructor assembles the machine but does not reset it; RAM, SAMS
    // pages and VDP RAM only exist after the first reset.
    console_.reset(false);

    const machine = {
        js99er,
        ...logCapture,
        mode,
        rows: info.rows,
        cols: 80,
        console: console_,
        settings,
        canvas: dom.canvas,
        clock: dom.clock,
        KeyMapper,
        TIKey,
        frames: 0,

        vdp() {
            return console_.getVDP();
        },
        /**
         * The shared wasm memory the VDP renderers draw the frame into (the
         * browser putImageData's exactly this buffer at >20000). Screenshot
         * tooling reads the RGBA frame from here - see ti99er-lab snapshot.cjs.
         */
        wasmBuffer() {
            return wasmService.getMemoryBuffer();
        },
        cpu() {
            return console_.getCPU();
        },
        memory() {
            return console_.getMemory();
        },
        keyboard() {
            return console_.getKeyboard();
        },

        /** Emulate `n` frames (60 per second of TI time). */
        run(n = 1) {
            for (let i = 0; i < n; i++) {
                console_.frame(true); // skipBreakpoint: no breakpoints are set
                machine.frames++;
            }
            return machine;
        },

        /**
         * Emulate frames until `predicate(machine)` is true; returns how many
         * frames it took. Fails with the screen in the message.
         */
        waitFor(predicate, {timeout = 600, every = 1, message = 'condition'} = {}) {
            for (let waited = 0; waited < timeout; waited += every) {
                if (predicate(machine)) return waited;
                machine.run(every);
            }
            throw new Error(`Timed out after ${timeout} frames waiting for ${message}.\n` +
                            require('./screen.cjs').dumpScreen(machine));
        },

        /** Program a cartridge image and start the power-up sequence. */
        loadCartridge(file) {
            const software = new Software();
            software.rom = new Uint8Array(fs.readFileSync(file));
            console_.loadSoftware(software);
            return machine;
        },

        reset() {
            console_.reset(true);
            return machine;
        },

        pc() {
            return console_.getCPU().pc;
        },

        /**
         * CPU state. The TMS9900 keeps R0-R15 in the workspace in memory, so
         * the registers are read back through the CPU address decoder.
         */
        regs() {
            const cpu = console_.getCPU();
            const memory = console_.getMemory();
            const out = {pc: cpu.pc, wp: cpu.wp, st: cpu.st};
            for (let i = 0; i < 16; i++) {
                out['r' + i] = memory.readWord((cpu.wp + 2 * i) & 0xffff, cpu);
            }
            return out;
        },

        /** Spectra2 keeps its flags in R2 of the library workspace. */
        config() {
            return this.regs().r2;
        },

        status() {
            return console_.getStatusString(false);
        }
    };

    attachHelpers(machine);

    if (options.loadCartridge !== false) {
        machine.loadCartridge(options.image || imagePath(mode));
        if (options.boot !== false) machine.run(options.bootFrames || 1);
    }
    return machine;
}

/**
 * Put the screen, keyboard and memory helpers on the machine object so a test
 * reads as one story: m.type('abc'), m.waitForText('ABC'), m.peek16(>8304).
 */
function attachHelpers(machine) {
    const screen = require('./screen.cjs');
    const input = require('./input.cjs');
    const memory = require('./memory.cjs');

    machine.screen = (options) => screen.screenRows(machine, options);
    machine.text = (options) => screen.screenText(machine, options);
    machine.dump = (options) => screen.dumpScreen(machine, options);
    machine.colors = (row, col, options) => screen.cellColors(machine, row, col, options);
    machine.statusLine = () => screen.statusLine(machine);
    machine.cursor = () => screen.cursorPosition(machine);
    machine.editorMode = () => screen.editorMode(machine);

    machine.type = (text, options) => { input.type(machine, text, options); return machine; };
    machine.press = (name, options) => { input.press(machine, name, options); return machine; };
    machine.combo = (chord, options) => { input.combo(machine, chord, options); return machine; };
    machine.releaseKeys = () => { input.releaseAll(machine); return machine; };
    machine.alphaLock = (on) => { input.setAlphaLock(machine, on); return machine; };

    machine.peek8 = (addr) => memory.peek8(machine, addr);
    machine.peek16 = (addr) => memory.peek16(machine, addr);
    machine.poke8 = (addr, value) => { memory.poke8(machine, addr, value); return machine; };
    machine.poke16 = (addr, value) => { memory.poke16(machine, addr, value); return machine; };
    machine.peekText = (addr, length, terminator) => memory.readText(machine, addr, length, terminator);
    machine.peekVdp8 = (addr) => memory.peekVdp8(machine, addr);
    machine.samsPage = (page, offset, length) => memory.readSamsPage(machine, page, offset, length);

    /** Wait until the screen contains `needle` (string or RegExp). */
    machine.waitForText = (needle, options = {}) => {
        const test = needle instanceof RegExp
            ? (text) => needle.test(text)
            : (text) => text.includes(needle);
        return machine.waitFor(() => test(machine.text(options)),
                               {message: `text ${JSON.stringify(String(needle))}`, ...options});
    };
    return machine;
}

module.exports = {createMachine, loadEmulator, attachHelpers};
