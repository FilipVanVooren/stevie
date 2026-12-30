'use strict';
// Read what the emulator shows: the character grid (and per-cell colours) out
// of VDP RAM.
//
// Stevie copies its frame buffer straight into the F18A name table, one byte
// per cell, so a text-mode screen dump is a plain read of `nameTable`. The
// colour bytes live in parallel at `colorTable` because Stevie turns on F18A
// position attributes (VR50 bit 2 = ecmPositionAttributes).

const MODE_NAMES = {0: 'GRAPHICS', 1: 'TEXT', 2: 'TEXT_80', 3: 'BITMAP', 4: 'MULTICOLOR'};

/** Screen geometry and table addresses, taken from the live VDP object. */
function screenInfo(vdp) {
    const mode = vdp.screenMode;                     // F18A / TMS9918A internal
    const textRows = vdp.row30Enabled ? 30 : 24;
    // PICO9918 half-height characters double the rows (60x80; the 48x80
    // mode was dropped - see docs/devs/building.md).
    const doubled = vdp.halfHeightCharactersEnabled ? 2 : 1;
    return {
        type: vdp.getType(),
        mode,
        modeName: MODE_NAMES[mode] ?? String(mode),
        nameTable: vdp.nameTable,
        colorTable: vdp.colorTable,
        unlocked: vdp.unlocked,
        positionAttributes: vdp.ecmPositionAttributes,
        cols: mode === 2 ? 80 : (mode === 1 ? 40 : 32),
        rows: (mode === 2 || mode === 1 ? textRows : 24) * doubled
    };
}

function readRam(vdp, addr, length) {
    const ram = vdp.getRAM();
    const out = new Uint8Array(length);
    for (let i = 0; i < length; i++) out[i] = ram[(addr + i) & (ram.length - 1)];
    return out;
}

/**
 * Character grid as an array of strings.
 *
 * @param {object} machine from harness/machine.cjs
 * @param {object} [options] {rows, cols, trim}
 */
function screenRows(machine, options = {}) {
    const vdp = machine.vdp();
    const info = screenInfo(vdp);
    const cols = options.cols ?? machine.cols ?? info.cols;
    // Stevie knows how many rows its screen has; the VDP's own count can be
    // lower in the tall modes, but the name table still holds them all.
    const wanted = options.rows ?? (machine.stevie ? machine.stevie.rows : info.rows);
    const capacity = vdp.getRAM().length - info.nameTable;
    const rows = Math.max(1, Math.min(wanted, Math.floor(capacity / cols)));
    const bytes = readRam(vdp, info.nameTable, cols * rows);
    const out = [];
    for (let row = 0; row < rows; row++) {
        let line = '';
        for (let col = 0; col < cols; col++) {
            const code = bytes[row * cols + col];
            // VDP codes 0-31 are the graphics set; Stevie only uses printable
            // text, so render anything else as a middot to keep diffs visible.
            line += code >= 32 && code < 127 ? String.fromCharCode(code) : (code === 0 ? ' ' : '\u00b7');
        }
        out.push(options.trim === false ? line : line.replace(/\s+$/, ''));
    }
    return out;
}

/** The whole screen as one string, rows joined by newlines. */
function screenText(machine, options) {
    return screenRows(machine, options).join('\n');
}

/** Per-cell colour bytes (F18A position attributes), row-major. */
function colorRows(machine, options = {}) {
    const vdp = machine.vdp();
    const info = screenInfo(vdp);
    const cols = options.cols ?? machine.cols ?? info.cols;
    const rows = options.rows ?? Math.min(machine.rows || info.rows, info.rows);
    const bytes = readRam(vdp, info.colorTable, cols * rows);
    const out = [];
    for (let row = 0; row < rows; row++) {
        out.push(Array.from(bytes.subarray(row * cols, row * cols + cols)));
    }
    return out;
}

/** F18A colour nibbles: high nibble = ink, low nibble = paper. */
function cellColors(machine, row, col, options) {
    const colors = colorRows(machine, options)[row];
    return {ink: colors[col] >> 4, paper: colors[col] & 0x0f};
}

/** Non-blank rows only - handy for readable failure output. */
function visibleRows(machine, options) {
    return screenRows(machine, options)
        .map((line, index) => [index, line])
        .filter(([, line]) => line.trim() !== '');
}

/**
 * The status line Stevie draws under the editor pane.
 *
 * Usually the last text row of the screen. In the tall modes js99er exposes
 * fewer text rows than Stevie uses (60x80 on an F18A), so search upwards for
 * the line that carries the key shortcuts or the L:C readout.
 */
function statusLine(machine) {
    const rows = screenRows(machine, {trim: false});
    for (let row = rows.length - 1; row >= 0; row--) {
        if (/F9-|Close menu|\d+:\d+/.test(rows[row])) return rows[row];
    }
    return rows[rows.length - 1] ?? '';
}

/**
 * Cursor position as shown in the status line ("1:12" = line 1, column 12), or
 * null while a dialog owns that line.
 */
function cursorPosition(machine) {
    const match = statusLine(machine).match(/(\d+):(\d+)/);
    return match ? {line: Number(match[1]), col: Number(match[2])} : null;
}

/** 'INS' or 'OVR' as shown in the status line, or null. */
function editorMode(machine) {
    const match = statusLine(machine).match(/\b(INS|OVR)\b/);
    return match ? match[1] : null;
}

/** Print the screen to stdout; useful while writing or debugging a case. */
function dumpScreen(machine, options) {
    const info = screenInfo(machine.vdp());
    const lines = screenRows(machine, options);
    return [`[${info.type} ${info.modeName} ${info.cols}x${info.rows} ` +
            `NT>${info.nameTable.toString(16)} CT>${info.colorTable.toString(16)}]`,
            ...lines.map((line, i) => `${String(i).padStart(2)} |${line}|`)].join('\n');
}

module.exports = {screenInfo, screenRows, screenText, colorRows, cellColors, visibleRows,
                  statusLine, cursorPosition, editorMode, dumpScreen};
