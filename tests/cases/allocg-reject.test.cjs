'use strict';
// allocg guard-reject resume regression (fix-allocg-reject lane).
//
// sams.pool.allocg packs index runs TOP-DOWN with a guard rule: the page
// directly below the candidate block must be free (base waived). When the
// first top-down candidate fails the guard, the scan resumes one page below
// it - and until this fix the resume path LOST the requested page count N:
// the guard check overwrote tmp0 (the loop's 'c tmp1,tmp0' continuation
// reads N from there) with &bitmap[low-1], while 'clr tmp1' destroyed the
// documented recovery home. The resumed scan then compared the free-run
// count against a stale pointer (~>a6xx), never reached N, walked to the
// bitmap base and returned 0 = "no fit" - although valid placements
// remained below. Every index-run relocation whose first candidate was
// guard-rejected died with a phantom "Index full." (fh.file.read.edb
// memfull -> fm.load.cb.memfull) while the pool stayed mostly free.
//
// Geometry under test (measured live in the diagnostic lane, Phase 0):
//   BIGA 400x78 (~9pg) Q4-reuses slot #1 on the boot runs (>20 idx / >40 tx)
//   TINY 3ln          carves slot #2: text >22..>24 (trench first-fit),
//                     ix relocated near the top; closing it frees BOTH runs
//   BIGB 400x78       carves slot #3 above TINY in the trench; its ix
//                     relocation lands at [>ee,>ef] - the page >ef that
//                     arms the guard rejection below
//   TGT1 100x78       opens while TINY is still open (healthy path: its
//                     first top-down reloc candidate passes the guard)
//   TGT2 100x78       THE TRIGGER: after TINY closes, TGT2 carves text into
//                     TINY's old hole (>22..>24) and its ix carve takes the
//                     highest free page (>f2); at load time ixensure needs
//                     2 pages, extend refuses (pool edge), ixreloc asks
//                     allocg(2): the first top-down candidate is the freed
//                     TINY ix pair [>f0,>f1] whose below-page >ef is BIGB's
//                     hard-marked ix -> guard REJECTS. Pre-fix: poisoned
//                     scan -> no fit -> "Index full." with ~160 pages free.
//                     Post-fix: the scan resumes and places the block
//                     further down (toolkit prediction: [>ea,>eb], guard
//                     >e9 free) -> the load completes.
//
// Phase 1 (BIGA/TINY/BIGB/TGT1 sequential) is the CONTROL: those relocations
// pass their first candidate's guard check, exercising the accept path that
// must stay untouched. Phase 2 arms the rejection. Both phases run in ONE
// boot; the ledger cross-check (sams.pool.free.cnt == pool size - marked
// bitmap bytes) runs after every step.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const {symbolAddress} = require('../harness/symbols.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

const POOL_BASE = 0x20;
const POOL_COUNT = 211; // sams.pool.count

/** n lines of roughly width chars, tagged for identification. */
function mkLines(n, width, tag) {
    const out = [];
    for (let i = 1; i <= n; i++) {
        const head = `${tag}${String(i).padStart(4, '0')} `;
        out.push(head + 'x'.repeat(Math.max(0, width - head.length)));
    }
    return out;
}

function boot(files) {
    return bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles(files)}});
}

const freecntAddr = () => symbolAddress('sams.pool.free.cnt');
const bitmapAddr = () => symbolAddress('sams.pool.bitmap');

function freecnt(machine) {
    return machine.peek16(freecntAddr());
}

/** Marked bitmap byte count (any nonzero: hard >0100 or soft corridor >0200). */
function markedCount(machine) {
    const addr = bitmapAddr();
    let n = 0;
    for (let i = 0; i < POOL_COUNT; i++) if (machine.peek8(addr + i) !== 0) n++;
    return n;
}

/** The pool ledger invariant: free.cnt agrees with the bitmap walk exactly. */
function assertLedger(machine, what) {
    assert.equal(freecnt(machine), POOL_COUNT - markedCount(machine),
                 `${what}: free.cnt must equal pool count minus marked pages`);
}

function topContent(machine) {
    return (machine.screen()[0] ?? '').slice(3).replace(/^\s+/, '');
}

/** True while an error line is on screen. */
function errText(machine) {
    return machine.text().split('\n').filter((r) => /Index full|Too many files/i.test(r));
}

/** Load through the Open dialog, failing fast and loudly on pool errors. */
function openLoad(machine, name) {
    for (let i = 0; i < 200 && errText(machine).length; i++) machine.run(1); // clear stale messages
    const wanted = String(name).toUpperCase();
    machine.combo('ctrl+o').run(20).press('f3').run(5);
    machine.type(name).run(5);
    machine.press('enter');
    for (let round = 0; round < 5; round++) {
        const text = machine.text();
        if (/Load into buffer/.test(text) || /Buffer in use/.test(text)) {
            machine.press('enter').run(15);
            continue;
        }
        break;
    }
    for (let f = 0; f < 6000; f++) {
        const errs = errText(machine);
        if (errs.length) {
            machine.run(6);
            throw new Error(`loading ${name} failed: ${errs.join(' | ')}` +
                `(freecnt=${freecnt(machine)}, marked=${markedCount(machine)})`);
        }
        if (topContent(machine).toUpperCase().startsWith(wanted)) {
            machine.run(40);
            return machine;
        }
        machine.run(1);
    }
    throw new Error(`loading ${name} timed out; screen:\n${machine.text().split('\n').slice(0, 8).join('\n')}`);
}

/** Close buffer #(slotNo, 1-based) through the ^K buffer dialog (clean slots).
 *  Detection rides the resident dialog-ID word (cmdb.dialog == id.dialog.bufs
 *  = 109), not screen text: under load the pane renders progressively and a
 *  text match can lag the raise by hundreds of frames (observed live). NB:
 *  id.dialog.bufs is a numeric EQU - symbolAddress() yields its VALUE-as-
 *  address (>006d), useless for peeking - hence the literal here. The chord
 *  is retried with an esc cleanup between attempts. */
const BUFS_DIALOG_ID = 109; // id.dialog.bufs (equ.asm) - the "File Buffers" list
function closeSlot(machine, slotNo) {
    const diagAddr = symbolAddress('cmdb.dialog');
    assert.ok(diagAddr !== null, 'cmdb.dialog must be in build/list');
    const up = () => machine.peek16(diagAddr) === BUFS_DIALOG_ID;
    let raised = false;
    for (let attempt = 0; attempt < 3 && !raised; attempt++) {
        machine.combo('ctrl+k').run(30);
        for (let f = 0; f < 300 && !raised; f++) {
            machine.run(1);
            raised = up();
        }
        if (!raised) machine.press('esc').run(30);
    }
    assert.ok(raised, 'the buffer dialog must raise (cmdb.dialog never reached 109, retried)');
    for (let i = 1; i < slotNo; i++) machine.press('down').run(20);
    machine.press('f6').run(120);
    machine.run(40);
    machine.press('esc').run(60);
    return machine;
}

/** White-box FCB read of one slot (table on SAMS page >1f). */
function fcb(machine, slot) {
    const ram = machine.memory().sams.ram;
    const base = 0x1f000 + 8 + slot * 256;
    const u16 = (off) => (ram[base + off] << 8) | ram[base + off + 1];
    return {state: u16(248), txstart: u16(238), txlen: u16(240), txend: u16(242),
            ixstart: u16(244), ixlen: u16(246)};
}

test('index-run relocation survives a guard-rejected first candidate (allocg reject resume)', () => {
    const BIGA = mkLines(400, 78, 'A');
    const TINY = ['T0001', 'T0002', 'T0003'];
    const BIGB = mkLines(400, 78, 'B');
    const TGT1 = mkLines(100, 78, 'T');
    const TGT2 = mkLines(100, 78, 'U');
    const machine = boot({BIGA, TINY, BIGB, TGT1, TGT2});
    assertLedger(machine, 'boot');

    // ---- Phase 1 (control): sequential opens; every relocation here passes
    // its FIRST top-down candidate's guard check - the accept path must not
    // regress. All four loads succeed.
    openLoad(machine, 'DSK1.BIGA');
    assertLedger(machine, 'after BIGA');
    openLoad(machine, 'DSK1.TINY');
    assertLedger(machine, 'after TINY');
    openLoad(machine, 'DSK1.BIGB');
    assertLedger(machine, 'after BIGB');
    openLoad(machine, 'DSK1.TGT1');
    assertLedger(machine, 'after TGT1');
    assert.equal(machine.text().includes('crash'), false, 'no CPU crash during phase 1');

    // ---- Phase 2 (trigger): close TINY (#2), freeing its mid-pool text hole
    // and its top ix pair; open TGT2, which carves into the hole and whose
    // reloc's first candidate [freed ix pair] is guard-REJECTED by BIGB's ix
    // page below. Pre-fix this raised the phantom "Index full."; post-fix the
    // resumed scan places the block lower and the load completes.
    const tiny = fcb(machine, 1);
    assert.equal(tiny.state, 0xffff, 'sanity: TINY occupies slot #2 before the close');
    closeSlot(machine, 2);
    assertLedger(machine, 'after closing TINY');
    assert.notEqual(fcb(machine, 1).state, 0xffff, 'TINY slot must be free after the close');

    openLoad(machine, 'DSK1.TGT2');
    assertLedger(machine, 'after TGT2 (the armed reloc)');

    // TGT2 lives in a fresh slot with sane runs; its index cluster sits with
    // the other top-down index runs (diagnostic-lane prediction: [>ea,>eb] -
    // revisit this bound together with the layout model if alloc policy
    // ever changes legitimately).
    const slots = [];
    for (let i = 0; i < 10; i++) {
        const f = fcb(machine, i);
        if (f.state === 0xffff) slots.push({i, ...f});
    }
    const tgt2 = slots.find((s) => s.ixlen >= 2 && s.txstart >= 0x22 && s.txstart <= 0x24);
    assert.ok(tgt2, `TGT2 must occupy a slot with a grown index run; slots: ${JSON.stringify(slots)}`);
    assert.ok(tgt2.ixstart >= 0xc0 && tgt2.ixstart <= 0xf2,
              `TGT2 ix start >${tgt2.ixstart.toString(16)} must sit inside the top-down index cluster`);
    assert.equal(errText(machine).length, 0, 'no error may survive a successful session');
    machine.press('esc').run(30);
});