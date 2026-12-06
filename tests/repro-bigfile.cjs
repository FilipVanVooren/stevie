'use strict';
// Scratch reproduction: load and save a big DIS/VAR 80 file.
const {bootStevie} = require('./harness/stevie.cjs');
const disk = require('./harness/disk.cjs');

const mode = process.env.STEVIE_TEST_MODE || '3080';
const lines = parseInt(process.env.LINES || '3300', 10);
const width = parseInt(process.env.WIDTH || '40', 10);
const diskKind = process.env.DISK || 'TIFDC';
const target = process.env.TARGET || 'DSK2.SAVED';

const FH = {pabstat: 0xa438, ioresult: 0xa43a, records: 0xa43c, reclen: 0xa43e,
            kilobytes: 0xa440, workmode: 0xa45a};
const EDB = {lines: 0xa504, nextfree: 0xa508};

function makeLines(n) {
    const out = [];
    for (let i = 1; i <= n; i++) {
        out.push((`LINE ${String(i).padStart(5, '0')} ` + 'X'.repeat(width)).slice(0, width));
    }
    return out;
}

function dump(m, label) {
    console.log(`${label}: pabstat=${m.peek16(FH.pabstat).toString(16)} ` +
                `ioresult=${m.peek16(FH.ioresult).toString(16)} ` +
                `records=${m.peek16(FH.records)} lines=${m.peek16(EDB.lines)} ` +
                `nextfree=${m.peek16(EDB.nextfree).toString(16)}`);
}

const topline = (m) => m.screen()[0].replace(/\s+$/, '');
const errors = (m) => m.text().split('\n').filter((l) => /I\/O|FAIL|ERROR|ABORT/i.test(l));

/** Run frames until done, reporting the first frame where a DSR error shows up. */
function runUntil(machine, done, {timeout = 40000, label = ''} = {}) {
    let reported = false;
    for (let i = 0; i < timeout; i++) {
        if (done(machine)) return true;
        if ((machine.peek16(FH.ioresult) & 0x2000) !== 0 && !reported) {
            reported = true;
            console.log(`${label}: DSR error at record=${machine.peek16(FH.records)} ` +
                        `pabstat=${machine.peek16(FH.pabstat).toString(16)} after ${i} frames`);
        }
        machine.run(1);
    }
    return false;
}

const source = makeLines(lines);
const machine = bootStevie({mode, disk: diskKind,
                            disks: {DSK1: disk.diskFiles({BIGFILE: source}),
                                    DSK2: disk.emptyDiskImage()}});

console.log('booted; loading', lines, 'lines from', diskKind);
machine.combo('ctrl+o').run(20).press('f3').run(5);
machine.type('DSK1.BIGFILE').run(5);
machine.press('enter');
runUntil(machine, (m) => /LOAD COMPLETED|I\/O ERROR|FAILED/i.test(topline(m)), {label: 'load'});
dump(machine, 'after load');
console.log('top line:', JSON.stringify(topline(machine)));
console.log('errors after load:', errors(machine));

const before = machine.frames;
machine.combo('ctrl+s').run(30);
machine.press('f3').run(5);
machine.type(target).run(5);
machine.press('enter');
runUntil(machine, (m) => /SAVE COMPLETED|I\/O ERROR|FAILED/i.test(topline(m)), {label: 'save'});
console.log('save took', machine.frames - before, 'frames');
dump(machine, 'after save');
console.log('top line:', JSON.stringify(topline(machine)));
console.log('errors after save:', errors(machine));

disk.flushWrites(machine);
machine.run(60);
const drive = target.split('.')[0];
const name = target.split('.')[1];
const back = disk.records(machine, name, {drive});
console.log('saved records:', back && back.length, '(expected', lines, ')');
if (back) {
    let firstDiff = -1;
    for (let i = 0; i < Math.max(back.length, source.length); i++) {
        if ((back[i] || '').trimEnd() !== (source[i] || '').trimEnd()) { firstDiff = i; break; }
    }
    console.log('first difference at line', firstDiff,
                firstDiff >= 0 ? JSON.stringify([source[firstDiff], back[firstDiff]]) : '');
}
