'use strict';
// Live probe: decode the dialog title-bar attribute split (>17/>71 question)
// and the Info/Error pane header attributes against tv.cmdb.color/hcolor.
const path = require('path');
const {bootStevie} = require(path.resolve(__dirname, '../../tests/harness/stevie.cjs'));
const disk = require(path.resolve(__dirname, '../../tests/harness/disk.cjs'));
const config = require(path.resolve(__dirname, '../../tests/harness/config.cjs'));
const {symbolAddress} = require(path.resolve(__dirname, '../../tests/harness/symbols.cjs'));
const {screenInfo, colorRows, screenRows} = require(path.resolve(__dirname, '../../tests/harness/screen.cjs'));

const mode = process.env.STEVIE_TEST_MODE || '3080';
// Palette names from data.colorscheme.asm (source is law):
const PAL = ['Transparant', 'black', 'Green', 'Light Green', 'Blue', 'Light Blue',
             'Dark Red', 'Cyan', 'Red', 'Light Red', 'Yellow', 'Light Yellow',
             'Dark Green', 'Magenta', 'Grey', 'White'];
const name = b => `${b.toString(16).toUpperCase()}:${PAL[b >> 4]}/${PAL[b & 0xf]}`;

function rawRow(machine, row) {
    const vdp = machine.vdp();
    const info = screenInfo(vdp);
    const cols = machine.cols ?? info.cols;
    const ram = vdp.getRAM();
    const out = [];
    for (let c = 0; c < cols; c++) out.push(ram[(info.nameTable + row * cols + c) & (ram.length - 1)]);
    return out;
}

function attrRuns(colors) {
    const runs = [];
    for (const b of colors) {
        if (runs.length && runs[runs.length - 1].byte === b) runs[runs.length - 1].n++;
        else runs.push({byte: b, n: 1});
    }
    return runs.map(r => `>${r.byte.toString(16)}(${name(r.byte)})x${r.n}`).join(' ');
}

function w(name2, machine) {
    const a = symbolAddress(name2);
    return a === null ? 'NULL' : `>${machine.peek16(a).toString(16)}`;
}

const machine = bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA: ['A1'], BETA: ['B1']})}});
machine.openFile('DSK1.ALPHA');
console.log(`mode=${mode} rows=${machine.stevie.rows}`);
console.log(`scheme=${w('tv.colorscheme', machine)} cmdb.color=${w('tv.cmdb.color', machine)} ` +
            `cmdb.hcolor=${w('tv.cmdb.hcolor', machine)} botcolor=${w('tv.botcolor', machine)} ` +
            `color(topline lsb)=${w('tv.color', machine)} markcolor=${w('tv.markcolor', machine)}`);

// --- File Buffers dialog title bar ---
machine.combo('ctrl+k').run(60);
const lines = machine.screen({trim: false});
let dlgRow = -1;
for (let r = 0; r < lines.length; r++) if (lines[r].includes('File Buffers')) { dlgRow = r; break; }
const cols = colorRows(machine);
console.log('\n== File Buffers dialog ==');
console.log(`dlgRow=${dlgRow} text=[${lines[dlgRow]}]`);
console.log(`title attrs: ${attrRuns(cols[dlgRow])}`);
console.log(`body  attrs: ${attrRuns(cols[dlgRow + 1])}`);
const codes = rawRow(machine, dlgRow);
console.log(`codes[0..20]: ${codes.slice(0, 21).map(c => '>' + c.toString(16)).join(',')}`);
// Where exactly does the attribute run change? First col index per distinct byte.
const firsts = {};
cols[dlgRow].forEach((b, i) => { if (!(b in firsts)) firsts[b] = i; });
console.log('first occurrence col per attr byte:', JSON.stringify(firsts));

// Back to editor, raise the info pane via save-all.
machine.press('f9').run(40);
machine.type('MARKER-A').run(20);
machine.combo('fctn+m').run(150);
const ROWS = {2480: 24, 3080: 30, 6080: 60}[mode];
const HEADER_ROW = ROWS - 4, MSG_ROW = ROWS - 3;
const lines2 = machine.screen({trim: false});
console.log('\n== Info pane after FCTN+M ==');
console.log(`hdrRow=${HEADER_ROW} text=[${lines2[HEADER_ROW]}]`);
console.log(`hdr attrs: ${attrRuns(cols[HEADER_ROW])}`);
console.log(`msg attrs: ${attrRuns(cols[MSG_ROW])}`);
console.log(`pane.type=${w('tv.pane.type', machine)}`);
const hdrCodes = rawRow(machine, HEADER_ROW);
console.log(`codes[0..20]: ${hdrCodes.slice(0, 21).map(c => '>' + c.toString(16)).join(',')}`);

// --- Error pane for comparison ---
const m2 = bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA: ['A1'], BETA: ['B1']})}});
m2.openFile('DSK1.ALPHA');
m2.combo('ctrl+d').run(30);
m2.waitForText('Delete file');
m2.press('f3').run(5);
m2.type('DSK1.ALPHA').run(10);
m2.press('enter').run(60);
const cols2 = colorRows(m2);
console.log('\n== Error pane (refused delete) ==');
console.log(`hdr attrs: ${attrRuns(cols2[HEADER_ROW])}`);
console.log(`msg attrs: ${attrRuns(cols2[MSG_ROW])}`);
process.exit(0);