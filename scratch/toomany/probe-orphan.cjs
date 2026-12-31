'use strict';
// Reproduce-first probe: produce a genuine ORPHAN slot (IN USE, no live
// buffer) through user-producible actions only, then observe the
// ghost-full refusal at the table-exhaustion door.
//
// Producer: same-slot takeover (FCTN/B -> digit at occupied slot ->
// confirm ENTER) under a FULL table, with FCTN-4 held while the incoming
// file loads. The loader's per-record keyboard check aborts the load via
// the legacy interrupt path (workmode = id.file.interrupt), which #162's
// gated rollback deliberately does NOT cover ("the FCTN-4 interrupt keeps
// today's exact behavior by scope ruling") - so the prepared slot stays
// IN USE holding its carve: the orphan.
//
// Run: node scratch/toomany/probe-orphan.cjs   (env STEVIE_TEST_MODE=3080)

const {bootStevie, topLineContent} = require('../../tests/harness/stevie.cjs');
const disk = require('../../tests/harness/disk.cjs');
const config = require('../../tests/harness/config.cjs');
const input = require('../../tests/harness/input.cjs');
const {symbolAddress} = require('../../tests/harness/symbols.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
const GAMMA = ['GAMMA LINE ONE', 'GAMMA LINE TWO'];
const EPSILON = ['EPSILON LINE ONE', 'EPSILON LINE TWO'];
/** Enough records that a held FCTN-4 lands mid-load, not after it. */
const BIGLOAD = [];
for (let i = 1; i <= 400; i++) BIGLOAD.push(`B${String(i).padStart(4, '0')} ` + 'x'.repeat(74));

function boot(files) {
    return bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles({STEVCFG: ['FILES = 3'], ...files})}});
}

const FREECNT = symbolAddress('sams.pool.free.cnt');
const LIMIT = symbolAddress('edb.table.limit');

/** White-box FCB table dump: SAMS page >1f mapped image (see slotsInUse
 *  in loadbuf.test.cjs - same raw-RAM idiom). */
function dumpTable(machine, label) {
    const ram = machine.memory().sams.ram;
    const base = 0x1f000;
    const count = (ram[base + 2] << 8) | ram[base + 3];
    const cur = (ram[base + 4] << 8) | ram[base + 5];
    console.log(`--- ${label}: count=${count} cur=${cur === 0xffff ? '>ffff' : cur} freecnt=${machine.peek16(FREECNT)}`);
    for (let i = 0; i < 4; i++) {
        const b = base + 8 + i * 256;
        const w = (o) => (ram[b + o] << 8) | ram[b + o + 1];
        const state = w(248);
        const nameLen = ram[b + 38];
        let name = '';
        for (let k = 0; k < Math.min(nameLen, 20); k++) name += String.fromCharCode(ram[b + 39 + k]);
        console.log(`  slot ${i}: state=${state === 0xffff ? 'INUSE' : state} dirty=${w(6) === 0xffff ? 1 : 0} ` +
                    `name='${name}' txstart=>${w(238).toString(16)} txlen=${w(240)} txend=>${w(242).toString(16)} ` +
                    `ixstart=>${w(244).toString(16)} ixlen=${w(246)}`);
    }
}

function submitStraight(machine, name) {
    machine.combo('ctrl+o').run(20).press('f3').run(5);
    machine.type(name).run(5);
    machine.press('enter');
    machine.run(60);
    return machine;
}

function waitLoaded(machine, name, {timeout = 8000} = {}) {
    const wanted = String(name).toUpperCase();
    for (let waited = 0; waited < timeout; waited += 10) {
        if (topLineContent(machine).toUpperCase().startsWith(wanted)) return machine;
        machine.run(10);
    }
    throw new Error(`loading ${name} timed out:\n` + machine.text().split('\n').slice(0, 8).join('\n'));
}

(async () => {
    const machine = boot({ALPHA, BETA, GAMMA, EPSILON, BIGLOAD});
    console.log('files cap:', machine.option('files'));

    // Fill to the cap with three real files.
    for (const f of ['DSK1.ALPHA', 'DSK1.BETA', 'DSK1.GAMMA']) {
        submitStraight(machine, f);
        waitLoaded(machine, f);
    }
    dumpTable(machine, 'after fill');

    // Same-slot takeover of #3 (GAMMA, slot 2) with a BIG incoming file,
    // FCTN-4 held while the load runs -> interrupted load -> orphan.
    machine.combo('ctrl+o').run(20).press('f3').run(5);
    machine.type('DSK1.BIGLOAD').run(5);
    machine.combo('fctn+b').run(60);                 // raise the picker
    console.log('picker up:', /Load into buffer/.test(machine.text()));
    machine.type('3').run(5);                        // #3 = GAMMA (occupied)
    machine.press('enter').run(30);                  // confirm raised?
    console.log('confirm up:', /Buffer in use/.test(machine.text()));
    machine.press('enter').run(10);                  // discard-and-proceed
    // Hold FCTN-4 across the load's record loop.
    const held = input.holdKey(machine, 'f4');
    machine.run(300);
    input.releaseKeys(machine, held);
    machine.run(400);                                // settle: message pane clears
    console.log('fh.workmode after interrupt:', machine.peek16(0xa45a).toString(16), '(id.file.interrupt=>ffff)');
    dumpTable(machine, 'after interrupted takeover');
    console.log('topline after interrupt:', JSON.stringify(topLineContent(machine)));
    console.log('screen has failure text:', /Failed|aborted|error/i.test(machine.text()));

    // Now hit the exhaustion door: open another file.
    submitStraight(machine, 'DSK1.EPSILON');
    machine.run(120);
    console.log('=== AFTER EPSILON OPEN ATTEMPT ===');
    console.log('prompt up:', /Load into buffer/.test(machine.text()));
    console.log('error-stay hint:', /No free buffers/.test(machine.text()));
    console.log('epsilon loaded:', topLineContent(machine).toUpperCase().includes('EPSILON'));
    dumpTable(machine, 'after epsilon attempt');
    machine.run(60);
})().catch((e) => { console.error(e); process.exit(1); });