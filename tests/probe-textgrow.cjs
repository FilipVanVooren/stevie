// probe-textgrow.cjs - scratch: reproduce the edit-growth adjacency crash.
// Slot 0's text run is pinned at sams.tx.base (>40); later slots carve from
// the pool bottom-up (first fit): slot 1 => >21, slot 2 => >22 - adjacent.
// Growing the MIDDLE run past its page boundary bumps edb.sams.hipage into
// the neighbour's page, which is >= edb.block.end -> hipage.alloc.crash.
// WIP §32 update: text runs now carve with reserved corridor pages, so the
// neighbours are no longer packed tight and the flood stays inside the
// allocation (~150 long lines for a 3-page run). Burst count trimmed
// 14 -> 10 to keep the flood clear of the (still fatal) exhaustion wall.
const assert = require('node:assert/strict');
const {bootStevie, typeLines} = require('./harness/stevie.cjs');
const disk = require('./harness/disk.cjs');
const {symbolAddress} = require('./harness/symbols.cjs');

const mode = process.env.STEVIE_TEST_MODE || '3080';

const sym = (machine, name) => {
    const a = symbolAddress(name);
    assert.notEqual(a, null, `${name} not in build/list`);
    return a;
};

// FCB field peek straight off raw SAMS (page >1f, header 8B, 256B/slot).
function fcb(machine, slot, off) {
    const card = machine.memory().getCardById('SAMS');
    const ram = card.ram;
    const base = 8 + (slot - 1) * 256 + off; // slot.num is 1-based
    const p = 0x1f000 + base;
    return (ram[p] << 8) | ram[p + 1];
}

function longLine(tag) {
    return ('X'.repeat(76) + tag).padEnd(79, 'Y');
}

(async () => {
    const files = {
        FIRST: Array.from({length: 10}, (_, i) => longLine('a' + i)),
        MID: ['MID ONE', 'MID TWO'],
        LAST: ['LAST ONE', 'LAST TWO'],
    };
    const machine = bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles(files)}});

    machine.openFile('DSK1.FIRST');
    const slotFirst = machine.peek16(sym(machine, 'edb.slot.num'));
    machine.openFile('DSK1.MID');
    const slotMid = machine.peek16(sym(machine, 'edb.slot.num'));
    machine.openFile('DSK1.LAST');
    const slotLast = machine.peek16(sym(machine, 'edb.slot.num'));
    console.log(`slots: FIRST=${slotFirst} MID=${slotMid} LAST=${slotLast}`);

    const txMid = fcb(machine, slotMid, 238);
    const txLast = fcb(machine, slotLast, 238);
    console.log(`MID  txstart=>${txMid.toString(16)} len=${fcb(machine, slotMid, 240)} end=>${fcb(machine, slotMid, 242).toString(16)}`);
    console.log(`LAST txstart=>${txLast.toString(16)} len=${fcb(machine, slotLast, 240)} end=>${fcb(machine, slotLast, 242).toString(16)}`);
    console.log(`adjacent above MID: ${txLast === txMid + fcb(machine, slotMid, 240)}`);

    // Back to MID (re-open activates its slot), then flood long lines:
    // every ENTER packs a row through edb.line.pack.fb -> hipage.alloc.
    machine.openFile('DSK1.MID');
    assert.equal(machine.peek16(sym(machine, 'edb.slot.num')), slotMid, 'MID must be active again');

    // Snapshot MID's live index entries (raw SAMS, ix page from FCB).
    const ixPage = fcb(machine, slotMid, 244);
    const ram0 = machine.memory().getCardById('SAMS').ram;
    const snap = {};
    for (let w = 0; w < 2048; w++) {
        const v = (ram0[ixPage * 4096 + w * 2] << 8) | ram0[ixPage * 4096 + w * 2 + 1];
        if (v) snap[w] = v;
    }
    console.log(`ix page >${ixPage.toString(16)}, ${Object.keys(snap).length} live entries`);

    const aBlockEnd = sym(machine, 'edb.block.end');
    const aHipage = sym(machine, 'edb.sams.hipage');
    let crashed = false;
    for (let burst = 0; burst < 10 && !crashed; burst++) {
        // Small bursts; stop the moment the helper fires so the FIRST
        // relocation is examined before any second overflow can run.
        const lines = Array.from({length: 12}, (_, i) => longLine(`${burst}${i}`));
        typeLines(machine, lines);
        const hipage = machine.peek16(aHipage);
        const blockEnd = machine.peek16(aBlockEnd);
        const dbg = machine.peek16(0xffce);   // DBG stage marker
        const dval = machine.peek16(sym(machine, 'parm2'));
        const dreq = machine.peek16(sym(machine, 'parm3'));
        const text = machine.text();
        crashed = /crash/i.test(text);
        const nlines = machine.peek16(sym(machine, 'edb.lines'));
        const scr = machine.text().split('\n').filter(l => l.trim()).slice(0, 2).join(' | ');
        console.log(`burst ${burst}: hip=>${hipage.toString(16)} end=>${blockEnd.toString(16)} dbg=>${dbg.toString(16)} req=>${dreq.toString(16)} val=>${dval.toString(16)} lines=${nlines} ${crashed ? 'CRASHED' : ''}`);
        console.log(`   scr: ${scr.slice(0, 150)}`);
        if (crashed) {
            // Dump the pool bitmap: which pages are marked and why.
            const bmAddr = sym(machine, 'sams.pool.bitmap');
            const base = sym(machine, 'sams.pool.base');
            const cnt = fcb(machine, 1, 0); // unused placeholder
            let row = '';
            for (let i = 0; i < 211; i++) {
                const b = machine.peek8 ? machine.peek8(bmAddr + i) : 0;
                row += b ? '#' : '.';
                if (i % 32 === 31) { console.log(`  page >${(base + i - 31).toString(16)}..>${(base + i).toString(16)}: ${row}`); row = ''; }
            }
            if (row) console.log(`  tail: ${row}`);
            console.log(text.split('\n').slice(0, 6).join('\n'));
            break;
        }
    }

    // Forensics at the freeze point.
    {
        const ram1 = machine.memory().getCardById('SAMS').ram;
        const newTx = fcb(machine, slotMid, 238);
        const delta = (newTx - fcb(machine, slotMid - 0, 238)) & 0; // unused
        const d8 = ((newTx - 0x22) << 8) & 0xffff;
        let bad = 0, firstBad = null;
        for (const [w, v] of Object.entries(snap)) {
            const cur = (ram1[ixPage * 4096 + w * 2] << 8) | ram1[ixPage * 4096 + w * 2 + 1];
            const want = (v + d8) & 0xffff;
            if (cur !== want) { bad++; if (!firstBad) firstBad = `w${w}: ${v.toString(16)} -> ${cur.toString(16)} (want ${want.toString(16)})`; }
        }
        console.log(`entry check: ${bad} mismatches of ${Object.keys(snap).length}${firstBad ? ' first=' + firstBad : ''}`);
        const rg = machine.regs();
        console.log(`CPU at freeze: pc=>${rg.pc.toString(16)} wp=>${rg.wp.toString(16)} st=>${rg.st.toString(16)}`);
        const mp = require('./harness/memory.cjs').samsMapping(machine);
        console.log(`mapping len ${mp.length}:`, mp.slice(0, 8).map(x => x.toString(16)).join(','), '...');
        const at = (a) => (mp[a >> 12] ?? -1).toString(16);
        console.log(`window: b000->>${at(0xb000)} c000->>${at(0xc000)} | shadows b0=${machine.peek16(sym(machine,'tv.sams.b000')).toString(16)} c0=${machine.peek16(sym(machine,'tv.sams.c000')).toString(16)} idxpage=${machine.peek16(sym(machine,'idx.sams.page')).toString(16)} end=${machine.peek16(aBlockEnd).toString(16)} freecnt=${machine.peek16(sym(machine,'sams.pool.free.cnt'))}`);
    }
    if (!crashed) {
        const lines = machine.peek16(sym(machine, 'edb.lines'));
        console.log(`edb.lines now ${lines} (expect ~${2 + 96})`);
        assert.ok(lines > 50, 'buffer must have grown');
        assert.doesNotMatch(machine.text(), /crash/i, 'must not crash');
    }
    console.log(crashed ? 'RESULT: CRASH REPRODUCED (pre-fix behaviour)' : 'RESULT: no crash (fixed or not triggered)');
    process.exit(0);
})().catch((e) => { console.error(e); process.exit(1); });
