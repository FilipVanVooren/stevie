'use strict';
// Assertions that fail with the screen in the message. A failing editor test is
// unreadable without what the emulator actually showed.

const assert = require('node:assert/strict');

function describe(machine, extra) {
    const parts = [];
    if (extra) parts.push(extra);
    parts.push(machine.dump());
    const log = machine.emulatorLog ? machine.emulatorLog().slice(-3) : [];
    if (log.length) parts.push(`emulator log: ${log.join(' | ')}`);
    return parts.join('\n');
}

function textOf(machine, options) {
    // Match on the trimmed screen: trailing blanks are padding, not content.
    return machine.screen(options).join('\n');
}

/** The screen shows `needle` (string or RegExp) somewhere. */
function screenContains(machine, needle, options = {}) {
    const text = textOf(machine, options);
    const found = needle instanceof RegExp ? needle.test(text) : text.includes(needle);
    assert.ok(found,
              describe(machine, `Expected the screen to contain ${JSON.stringify(String(needle))}.`));
}

/** The screen does not show `needle`. */
function screenLacks(machine, needle, options = {}) {
    const text = textOf(machine, options);
    const found = needle instanceof RegExp ? needle.test(text) : text.includes(needle);
    assert.ok(!found,
              describe(machine, `Expected the screen not to contain ${JSON.stringify(String(needle))}.`));
}

/** A specific screen row holds exactly `expected` (ignoring trailing blanks). */
function lineEquals(machine, row, expected, options = {}) {
    const actual = machine.screen(options)[row];
    assert.equal(actual, expected, describe(machine, `Unexpected content on screen row ${row}.`));
}

/** Rows that have any content, as [row, text] pairs. */
function visibleLines(machine, options) {
    return require('./screen.cjs').visibleRows(machine, options);
}

/** The editor's line count from the right-hand side of the top line. */
function toplineLineCount(machine) {
    const topline = machine.screen({rows: 1})[0] ?? '';
    const match = topline.match(/(\d+)\s*$/);
    return match ? Number(match[1]) : null;
}

module.exports = {screenContains, screenLacks, lineEquals, visibleLines, toplineLineCount, describe};
