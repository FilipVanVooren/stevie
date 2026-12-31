'use strict';
// Probe: how do boxed dialogs draw their horizontal rules/title bars?
// Boot the editor, raise a dialog (File Buffers), then dump the screen rows
// around the dialog box AND the per-cell colour bytes for those rows, so the
// mechanism (literal char codes vs attribute rendering) becomes visible.

const {bootStevie} = require('./harness/stevie.cjs');
const {colorRows, screenInfo} = require('./harness/screen.cjs');
const config = require('./harness/config.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

/** Raw name-table row as [code] array (no middot substitution). */
function rawCodes(machine) {
    const vdp = machine.vdp();
    const info = screenInfo(vdp);
    const cols = info.cols;
    const rows = Math.min(machine.stevie ? machine.stevie.rows : info.rows,
                          Math.floor((vdp.getRAM().length - info.nameTable) / cols));
    const ram = vdp.getRAM();
    const out = [];
    for (let r = 0; r < rows; r++) {
        const line = [];
        for (let c = 0; c < cols; c++) {
            line.push(ram[(info.nameTable + r * cols + c) & (ram.length - 1)]);
        }
        out.push(line);
    }
    return out;
}

(async () => {
    const machine = await bootStevie({mode, disk: 'TIFDC', disks: {DSK1: {}}});
    console.log('== booted ==');
    console.log(dump(machine, 'editor idle'));

    // Raise a dialog: ctrl+K -> File menu -> pick "File buffers"? In
    // errpane.test.cjs, combo('ctrl+d') raises Delete dialog directly and
    // combo('ctrl+k') raises the File Buffers pane/dialog. Use ctrl+k.
    machine.combo('ctrl+k').run(60);
    console.log('\n\n== dialog raised (ctrl+k) ==');
    console.log(dump(machine, 'ctrl+k dialog'));

    // Also raise a prompt-dialog with input field (save dialog?) - use the
    // delete dialog route from errpane.test.cjs which has text input.
    process.exit(0);
})().catch((e) => { console.error(e); process.exit(1); });

function dump(machine, title) {
    const info = screenInfo(machine.vdp());
    const raw = rawCodes(machine);
    const colors = colorRows(machine);
    const out = [`--- ${title} (${info.cols}x${info.rows}) ---`];
    for (let r = 0; r < raw.length; r++) {
        const codes = raw[r];
        const printable = codes.every(x => x === 0 || (x >= 32 && x < 127));
        const text = codes.map(x => (x === 0 ? ' ' : (x >= 32 && x < 127 ? String.fromCharCode(x) : '?'))).join('');
        if (!text.trim() && printable) continue;
        out.push(`${String(r).padStart(2)} |${text.replace(/\s+$/, '')}|`);
        const cc = colors[r];
        if (cc) {
            const set = {};
            for (const c of cc) { set[c] = (set[c] ?? 0) + 1; }
            const summary = Object.entries(set)
                .map(([c, n]) => `>${Number(c).toString(16).padStart(2, '0')}x${n}`)
                .join(' ');
            out.push(`   colours: ${summary}`);
        }
        if (!printable) {
            out.push(`   rawcodes: ${codes.slice(0, 80).map(x => x.toString(16).padStart(2, '0')).join(' ')}`);
        }
    }
    return out.join('\n');
}