'use strict';
// Capture js99er's own Log output.
//
// The emulator logs a lot (VDP mode switches, SAMS register writes, GPU start).
// Tests stay quiet by default but keep the last messages, because "Text 80 mode
// selected" or "F18A GPU triggered" is usually the clue that explains a failure.
// Set STEVIE_TEST_VERBOSE=1 to stream them while a test runs.

const path = require('node:path');

const VERBOSE = process.env.STEVIE_TEST_VERBOSE === '1';
const RING_SIZE = 200;

/**
 * Replace Log.print with a ring buffer (and optionally stdout). Must run after
 * ts-node is registered, i.e. after loadEmulator(), and before the console is
 * assembled so that nothing is missed.
 */
function installLogCapture(js99er) {
    const {Log} = require(path.join(js99er, 'src/app/classes/log.ts'));
    const log = Log.getLog();
    const entries = [];

    // Keep the emulator talking (so tests can query the log) but silent: print
    // goes to the ring buffer instead of the console unless verbosity is on.
    log.minLevel = VERBOSE ? 0 : 1; // DEBUG when verbose, INFO otherwise
    log.print = (message) => {
        entries.push(message);
        if (entries.length > RING_SIZE) entries.shift();
        if (VERBOSE) process.stderr.write(`  [js99er] ${message}\n`);
    };

    return {
        emulatorLog: () => entries.slice(),
        /** Last log message matching `needle`, or null. */
        emulatorLogMatch: (needle) => {
            const test = needle instanceof RegExp;
            for (let i = entries.length - 1; i >= 0; i--) {
                if (test ? needle.test(entries[i]) : entries[i].includes(needle)) return entries[i];
            }
            return null;
        }
    };
}

module.exports = {installLogCapture, VERBOSE};
