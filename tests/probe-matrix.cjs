'use strict';
// Matrix probe: load/save round-trip per disk controller and size.
const {bootStevie} = require('./harness/stevie.cjs');
const disk = require('./harness/disk.cjs');

const mode = process.env.STEVIE_TEST_MODE || '3080';
const kinds = (process.env.DISKS || 'TIFDC,MYARC,GENERIC').split(',');
const sizes = (process.env.SIZES || '10,3300').split(',').map(Number);

const FH = {pabstat: 0xa438, ioresult: 0xa43a, records: 0xa43c};
const EDB = {lines: 0xa504};

const makeLines = (n) => Array.from({length: n},
    (_, i) => `LINE ${String(i + 1).padStart(5, '0')} ${'X'.repeat(20)}`);
const topline = (m) => m.screen()[0].replace(/\s+$/, '');

function runUntil(machine, done, timeout = 40000) {
    for (let i = 0; i < timeout; i++) {
        if (done(machine)) return true;
        machine.run(1);
    }
    return false;
}

for (const kind of kinds) {
    for (const size of sizes) {
        const source = makeLines(size);
        let m;
        try {
            m = bootStevie({mode, disk: kind,
                            disks: {DSK1: disk.diskFiles({BIGFILE: source}),
                                    DSK2: disk.emptyDiskImage()}});
        } catch (e) {
            console.log(`${kind} ${size}: BOOT FAILED ${String(e.message).split('\n')[0]}`);
            continue;
        }
        m.combo('ctrl+o').run(20).press('f3').run(5);
        m.type('DSK1.BIGFILE').run(5).press('enter');
        const loaded = runUntil(m, (x) => /LOAD COMPLETED|I\/O ERROR|FAILED|MEMORY|FULL/i.test(topline(x)));
        const afterLoad = {top: topline(m), lines: m.peek16(EDB.lines),
                           err: m.text().split('\n').filter((l) => /I\/O|FAIL|FULL/i.test(l))};
        console.log(`${kind} ${size}: load ok=${loaded} lines=${afterLoad.lines} ` +
                    `top="${afterLoad.top.slice(-40)}" errors=${JSON.stringify(afterLoad.err)}`);

        m.combo('ctrl+s').run(30).press('f3').run(5);
        m.type('DSK2.SAVED').run(5).press('enter');
        const saved = runUntil(m, (x) => /SAVE COMPLETED|I\/O ERROR|FAILED/i.test(topline(x)));
        console.log(`${kind} ${size}: save ok=${saved} top="${topline(m).slice(-40)}" ` +
                    `errors=${JSON.stringify(m.text().split('\n').filter((l) => /I\/O|FAIL/i.test(l)))}`);
        disk.flushWrites(m);
        m.run(30);
        const back = disk.records(m, 'SAVED', {drive: 'DSK2'});
        let diff = -1;
        if (back) {
            for (let i = 0; i < Math.max(back.length, source.length); i++) {
                if ((back[i] || '').trimEnd() !== (source[i] || '').trimEnd()) { diff = i; break; }
            }
        }
        console.log(`${kind} ${size}: saved=${back ? back.length : null} firstDiff=${diff}`);
    }
}
