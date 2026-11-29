'use strict';
// Headless DOM for the js99er emulator core.
//
// The emulator classes are written for a browser: they touch jQuery, a canvas
// 2D context, ImageData and window timers. None of that is needed to emulate a
// TI-99/4A - only to paint it - so this module supplies just enough of a DOM
// for the classes to construct, and keeps every timer under harness control so
// tests advance time by emulating frames instead of waiting on wall clock time.

const path = require('node:path');

let installed = null;

function jsdomRequire(js99er) {
    // jsdom is a dependency of this test tree, not of js99er.
    return require(path.join(__dirname, '..', 'node_modules', 'jsdom'));
}

/**
 * Virtual clock: timers are recorded, never fire on their own. Tests (or the
 * harness itself) call advance() when a delay actually matters.
 */
function createClock() {
    let now = 0;
    let seq = 1;
    const timers = new Map();

    const setTimeoutV = (fn, ms = 0, ...args) => {
        const id = seq++;
        timers.set(id, {at: now + Math.max(0, ms), fn, args});
        return id;
    };
    const setIntervalV = (fn, ms = 0, ...args) => {
        const id = seq++;
        timers.set(id, {at: now + Math.max(1, ms), fn, args, every: Math.max(1, ms)});
        return id;
    };
    const clearV = (id) => timers.delete(id);

    /** Run every timer that comes due within the next `ms` virtual milliseconds. */
    function advance(ms) {
        const limit = now + ms;
        for (let guard = 0; guard < 100000; guard++) {
            let next = null;
            for (const [id, timer] of timers) {
                if (timer.at <= limit && (next === null || timer.at < timers.get(next).at)) {
                    next = id;
                }
            }
            if (next === null) break;
            const timer = timers.get(next);
            now = timer.at;
            if (timer.every) {
                timer.at = now + timer.every;
            } else {
                timers.delete(next);
            }
            timer.fn(...timer.args);
        }
        now = limit;
    }

    return {setTimeout: setTimeoutV, setInterval: setIntervalV, clearTimeout: clearV,
            clearInterval: clearV, advance, get now() { return now; }, pending: timers};
}

/** A 2D context that swallows everything; the harness reads VDP RAM, not pixels. */
function createCanvas(contextStub) {
    const canvas = {width: 0, height: 0, style: {}, getContext: () => contextStub};
    return canvas;
}

function createContextStub() {
    const noop = () => {};
    const ctx = {
        canvas: null,
        fillStyle: '',
        strokeStyle: '',
        imageSmoothingEnabled: false,
        fillRect: noop,
        clearRect: noop,
        strokeRect: noop,
        drawImage: noop,
        putImageData: noop,
        getImageData: (x, y, w, h) => ({width: w, height: h, data: new Uint8ClampedArray(w * h * 4)}),
        createImageData: (w, h) => ({width: w, height: h, data: new Uint8ClampedArray(w * h * 4)}),
        setTransform: noop,
        save: noop,
        restore: noop
    };
    return ctx;
}

/**
 * Install the globals the emulator expects. Must run before any js99er module
 * is required, because jQuery decides what to export at require time.
 */
const GLOBALS = ['window', 'document', 'navigator', 'location', 'self', 'ImageData',
                 'AudioContext', 'OfflineAudioContext'];

function installDom(js99er) {
    if (installed) return installed;

    const savedGlobals = new Map(GLOBALS.map((name) => [name, Object.getOwnPropertyDescriptor(globalThis, name)]));

    const {JSDOM} = jsdomRequire(js99er);
    const dom = new JSDOM('<!doctype html><html><head></head><body></body></html>');
    const window = dom.window;
    const clock = createClock();

    // Timers: nothing may fire by itself.
    window.setTimeout = clock.setTimeout;
    window.setInterval = clock.setInterval;
    window.clearTimeout = clock.clearTimeout;
    window.clearInterval = clock.clearInterval;
    window.requestAnimationFrame = () => 0;
    window.cancelAnimationFrame = () => {};

    // js99er's Log class uses a bare setInterval(); keep it working but stop it
    // from holding the Node event loop open after a test finishes.
    const realSetInterval = globalThis.setInterval;
    globalThis.setInterval = (fn, ms, ...args) => {
        const timer = realSetInterval(fn, ms, ...args);
        if (timer && typeof timer.unref === 'function') timer.unref();
        return timer;
    };

    class ImageDataShim {
        constructor(data, width, height) {
            this.data = data instanceof Uint8ClampedArray ? data : new Uint8ClampedArray(data);
            this.width = width;
            this.height = height;
        }
    }

    // The F18A splash bitmap is decoration; never load or draw it headless.
    class ImageShim {
        constructor() {
            this.width = 0;
            this.height = 0;
            this.onload = null;
            this.onerror = null;
            this._src = '';
        }

        get src() {
            return this._src;
        }

        set src(value) {
            this._src = value;
        }

        addEventListener() {}

        removeEventListener() {}
    }

    // Node 21+ ships read-only globals for navigator (and friends), so plain
    // assignment is not enough.
    const define = (name, value) => {
        Object.defineProperty(globalThis, name, {value, writable: true, configurable: true});
        GLOBALS.includes(name) || GLOBALS.push(name);
    };
    define('window', window);
    define('document', window.document);
    define('navigator', window.navigator);
    define('location', window.location);
    define('self', globalThis);
    if (!globalThis.ImageData) define('ImageData', ImageDataShim);
    define('Image', ImageShim);
    // Tape probes for AudioContext with a bare identifier; absent it throws.
    if (!('AudioContext' in globalThis)) define('AudioContext', undefined);
    if (!('OfflineAudioContext' in globalThis)) define('OfflineAudioContext', undefined);

    const contextStub = createContextStub();
    const canvas = createCanvas(contextStub);

    installed = {window, document: window.document, clock, canvas, contextStub, savedGlobals, teardown};
    return installed;
}

/** Put the Node globals back the way they were (used by the harness itself). */
function teardown() {
    if (!installed) return;
    const {savedGlobals} = installed;
    try {
        installed.window.close();
    } catch {
        // already closed
    }
    for (const [name, descriptor] of savedGlobals) {
        if (descriptor) {
            Object.defineProperty(globalThis, name, descriptor);
        } else {
            delete globalThis[name];
        }
    }
    installed = null;
}

module.exports = {installDom, createCanvas, createContextStub, createClock};
