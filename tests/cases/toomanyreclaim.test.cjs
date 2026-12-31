'use strict';
// Orphan-slot reclaim at the table-exhaustion door (owner item 3).
//
// Contract under test:
//   - An ORPHAN is an FCB slot marked IN USE whose buffer failed to
//     materialize: it holds its SAMS carve hostage for the rest of the
//     session. The historical contradiction it produced: "Too many
//     files." (today: the full-table loadbuf routing) shown WHILE real
//     buffers look empty. Producer used here - purely user-producible,
//     no memory pokes: same-slot takeover (FCTN/B -> digit at an
//     occupied slot -> confirm ENTER) under a FULL table, with FCTN-4
//     held while the incoming file loads. The loader's per-record
//     keyboard check aborts via the legacy interrupt path (workmode =
//     id.file.interrupt), which #162's gated rollback deliberately does
//     NOT cover ("the FCTN-4 interrupt keeps today's exact behavior by
//     scope ruling") - the prepared slot stays IN USE holding its carve
//     with its identity cleared ('' / displayed '[New file]'): the
//     Phase-0 §3.6 orphan shape.
//   - THE DOOR (_edb.file.prepare.newslot -> _edb.file.reclaim, bank 8):
//     when edb.table.alloc reports the table full, the scan walks the
//     slots below the cap and releases GHOSTS through edb.file.close
//     (#162's rollback machinery), then retries the allocation ONCE.
//     Ghost signature (ALL must hold; anything ambiguous is left
//     untouched - a wrong free of a live slot is data loss):
//       state == >ffff       in use;
//       slot != 0            the boot/Q4 seed slot owns the pool's seed
//                            runs and the Q4 reuse path keys on it;
//       inline name empty    the codebase's own "unsaved New file" test
//                            (every successfully opened buffer carries
//                            its staged real name in the snapshot);
//       snapshot clean       edb.dirty == 0 - separates a failed-load
//                            ghost from a buffer carrying unsaved edits;
//       runs recorded        txstart/ixstart != 0 - a never-carved image
//                            is ambiguous (close would free garbage
//                            extents), so it is never released.
//   - HONEST MESSAGES PRESERVED: with zero ghosts found - or the only
//     candidate turning ambiguous (see the typed-phantom case) - the
//     fail.noslot routing behaves EXACTLY as before the reclaim existed
//     (pinned here and by the loadbuf/multifile anchors). Same-slot
//     takeover semantics (#153) are untouched: that path never reaches
//     edb.table.alloc.
//
// Red-green lineage: RED captured on the pre-reclaim tree with
// scratch/toomany/probe-orphan.cjs (same fixture + key sequence): the
// orphan persisted (slot IN USE, name '', carve held) and the next open
// was refused into the "Load into buffer" prompt despite fewer real
// files than the cap. GREEN: the door reclaims the ghost and the open
// completes. The committed tests assert the green contract; the red
// shape is pinned structurally by the ghost-presence preconditions
// (they fail loudly if the producer stops producing).
//
// Observables: the white-box FCB table on SAMS page >1f (the raw-RAM
// idiom shared with loadbuf.test.cjs / multifile.test.cjs - READS only;
// every state below is produced through keystrokes and the disk
// fixture), the resident freecnt mirror, the top status line, and the
// message pane.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie, topLineContent} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const input = require('../harness/input.cjs');
const {symbolAddress} = require('../harness/symbols.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];
const GAMMA = ['GAMMA LINE ONE', 'GAMMA LINE TWO'];
const DELTA = ['DELTA LINE ONE', 'DELTA LINE TWO'];
const EPSILON = ['EPSILON LINE ONE', 'EPSILON LINE TWO'];
/** Big enough that a held FCTN-4 lands mid-load, not after it
 *  (samsgc geometry: ~1200 lines cost ~3000 frames; 400 leave ample
 *  room for the hold window). */
const BIGLOAD = [];
for (let i = 1; i <= 400; i++) BIGLOAD.push(`B${String(i).padStart(4, '0')} ` + 'x'.repeat(74));

/** Boot with DSK1 carrying a STEVCFG cap plus the given files. The
 *  FILES setting is user configuration (the settings file), not a poke. */
function boot(files, capLines) {
    return bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles({STEVCFG: capLines, ...files})}});
}

const FREECNT_ADDR = symbolAddress('sams.pool.free.cnt');
assert.ok(FREECNT_ADDR !== null, 'sams.pool.free.cnt must be in build/list');
const freecnt = (machine) => machine.peek16(FREECNT_ADDR);

const SLOTNUM_ADDR = symbolAddress('edb.slot.num');
assert.ok(SLOTNUM_ADDR !== null, 'edb.slot.num must be in build/list');
const slotNum = (machine) => machine.peek16(SLOTNUM_ADDR);

/** White-box FCB slot reads (SAMS page >1f; same raw-RAM idiom as
 *  loadbuf.test.cjs slotsInUse). state/name/dirty/runs exactly as the
 *  reclaim scan sees them - the signature under test, observed. */
function slotInfo(machine, i) {
    const ram = machine.memory().sams.ram;
    const b = 0x1f000 + 8 + i * 256;
    const w = (o) => (ram[b + o] << 8) | ram[b + o + 1];
    const nameLen = ram[b + 38];                    // edb.fcb.edb + (edb.filename - edb.struct)
    let name = '';
    for (let k = 0; k < Math.min(nameLen, 20); k++) name += String.fromCharCode(ram[b + 39 + k]);
    return {state: w(248), dirty: w(6), nameLen, name, txstart: w(238), ixstart: w(244)};
}
const inUse = (machine, i) => slotInfo(machine, i).state === 0xffff;
const slotsInUse = (machine) => {
    let n = 0;
    for (let i = 0; i < 10; i++) if (inUse(machine, i)) n++;
    return n;
};
/** The ghost predicate itself, evaluated white-box (reads only): the
 *  exact signature _edb.file.reclaim applies. */
const isGhost = (machine, i) => {
    const s = slotInfo(machine, i);
    return s.state === 0xffff && i !== 0 && s.nameLen === 0 && s.dirty === 0
        && s.txstart !== 0 && s.ixstart !== 0;
};

function submitStraight(machine, name) {
    machine.combo('ctrl+o').run(20).press('f3').run(5);
    machine.type(name).run(5);
    machine.press('enter');
    machine.run(60);
    return machine;
}

function waitLoaded(machine, name, {timeout = 9000} = {}) {
    const wanted = String(name).toUpperCase();
    for (let waited = 0; waited < timeout; waited += 10) {
        if (topLineContent(machine).toUpperCase().startsWith(wanted)) return machine;
        machine.run(10);
    }
    throw new Error(`loading ${name} timed out:\n` + machine.text().split('\n').slice(0, 8).join('\n'));
}

function fillToCap(machine, files) {
    const cap = machine.option('files');
    for (const f of files) {
        submitStraight(machine, f);
        waitLoaded(machine, f);
    }
    assert.equal(slotsInUse(machine), cap, `fill: expected the cap (${cap}) of slots in use`);
    return machine;
}

/** The orphan producer: FCTN/B -> digit at the occupied target -> confirm
 *  ENTER (same-slot takeover releases the outgoing slot first), then
 *  FCTN-4 held across the incoming BIGLOAD's record loop. Returns once
 *  the interrupted load has settled. Caller asserts the ghost. */
function interruptTakeover(machine, targetDigit) {
    machine.combo('ctrl+o').run(20).press('f3').run(5);
    machine.type('DSK1.BIGLOAD').run(5);
    machine.combo('fctn+b').run(60);                 // raise the picker
    assert.ok(/Load into buffer/.test(machine.text()), 'the chord must raise the picker');
    machine.type(targetDigit).run(5);                // digit at the occupied target
    machine.press('enter').run(30);
    assert.ok(/Buffer in use/.test(machine.text()), 'an occupied target must raise the confirm');
    machine.press('enter').run(10);                  // discard-and-proceed
    const held = input.holdKey(machine, 'f4');       // FCTN-4 down across the load
    machine.run(300);
    input.releaseKeys(machine, held);
    machine.run(400);                                // settle: the abort message clears
    return machine;
}

// ---------------------------------------------------------------------------
// (1) The headline contract: ghost-full refusal turned into an honest
// completion. RED shape (pre-reclaim tree, probe-captured): the orphan
// persisted and the open died into the "Load into buffer" prompt.
// ---------------------------------------------------------------------------
test('an interrupted takeover orphan is reclaimed at the exhaustion door and the open completes', () => {
    const machine = boot({ALPHA, BETA, GAMMA, EPSILON, BIGLOAD}, ['FILES = 3']);
    assert.equal(machine.option('files'), 3, 'sanity: the FILES cap took effect');
    fillToCap(machine, ['DSK1.ALPHA', 'DSK1.BETA', 'DSK1.GAMMA']);

    // Produce the orphan through public behaviour only.
    interruptTakeover(machine, '3');
    assert.equal(slotInfo(machine, 0).name, 'DSK1.ALPHA', 'sanity: ALPHA survives the takeover');
    assert.equal(slotInfo(machine, 2).name, '',
                 'the takeover target slot must carry the cleared identity (the orphan)');
    assert.ok(isGhost(machine, 2),
              'slot 2 must match the ghost signature (in use, not slot 0, unnamed, clean, carved)');
    const ghostsBefore = [0, 1, 2].filter((i) => isGhost(machine, i));
    assert.deepEqual(ghostsBefore, [2], 'exactly one ghost exists before the attempt');
    const freecntPre = freecnt(machine);

    // Hit the door: a plain open under the (ghost-full) table.
    submitStraight(machine, 'DSK1.EPSILON');
    waitLoaded(machine, 'DSK1.EPSILON');
    machine.run(60);

    // The reclaim made room: EPSILON occupies the reclaimed slot...
    assert.ok(inUse(machine, 2), 'the reclaimed slot must serve the open');
    assert.equal(slotInfo(machine, 2).name, 'DSK1.EPSILON',
                 'the ghost slot must now carry the newly loaded file');
    assert.equal(slotNum(machine), 3, 'the loaded buffer is #3 (slot 2)');
    // ...and the ghost is gone: no phantom occupant anywhere below the cap.
    assert.equal(slotsInUse(machine), 3, 'the table stays at the cap (reclaim, not growth)');
    for (let i = 0; i < 3; i++) {
        assert.ok(!isGhost(machine, i), `slot ${i} must not remain a ghost after the reclaim`);
    }
    // Healthy neighbours untouched (identity level, the samsgc discipline).
    assert.equal(slotInfo(machine, 0).name, 'DSK1.ALPHA', 'ALPHA keeps its slot and name');
    assert.equal(slotInfo(machine, 1).name, 'DSK1.BETA', 'BETA keeps its slot and name');
    // No dead-end surface: neither the prompt nor the error-stay hint.
    assert.ok(!/Load into buffer/.test(machine.text()), 'a completed open must not leave the prompt up');
    assert.ok(!/No free buffers/.test(machine.text()), 'no error-stay hint on a completed open');
    // Pool accounting: the reclaimed carve was re-served, nothing leaked
    // further (the ghost held its carve hostage before; freecnt restores
    // to the pre-attempt value - the orphan-rollback ledger discipline).
    assert.equal(freecnt(machine), freecntPre,
                 'freecnt must restore exactly across the reclaim cycle (no leak, no double free)');
    // Editability smoke: the editor lives on after the switch-over.
    machine.type('ZZZ').run(20);
    assert.match(machine.text(), /ZZZ/, 'the reclaimed-slot buffer must be editable');
    assert.ok(!/crash/i.test(machine.text()), 'no CPU crash screen');
});

// ---------------------------------------------------------------------------
// (2) Honest messages preserved: healthy exhaustion WITHOUT orphans keeps
// today's routing byte-for-byte (the loadbuf anchor pins the deeper
// variants; this is the no-ghost control at the same door).
// ---------------------------------------------------------------------------
test('healthy exhaustion without orphans routes exactly as today (nothing reclaimed)', () => {
    const machine = boot({ALPHA, BETA, GAMMA, DELTA}, ['FILES = 3']);
    fillToCap(machine, ['DSK1.ALPHA', 'DSK1.BETA', 'DSK1.GAMMA']);
    for (let i = 0; i < 3; i++) {
        assert.ok(!isGhost(machine, i), `precondition: slot ${i} is a real file, not a ghost`);
    }
    const freecntPre = freecnt(machine);

    submitStraight(machine, 'DSK1.DELTA');
    machine.run(60);

    // Today's routing: the picker raises with the file staged...
    assert.ok(/Load into buffer/.test(machine.text()),
              `full-table open must route into the picker:\n${machine.text().split('\n').slice(0, 10).join('\n')}`);
    // ...the table allocated nothing and NOTHING was reclaimed (all named).
    assert.equal(slotsInUse(machine), 3, 'the refused open must allocate nothing');
    for (let i = 0; i < 3; i++) {
        assert.notEqual(slotInfo(machine, i).name, '', `slot ${i} keeps its real name`);
    }
    assert.equal(freecnt(machine), freecntPre, 'a ghost-free door must not touch the pool');
    // Cancel cleanly (the routing's own exit works over the new code path).
    machine.press('f9').run(30);
    assert.ok(!/Load into buffer/.test(machine.text()), 'F9 dismisses the routed prompt');
    assert.ok(!/crash/i.test(machine.text()), 'no CPU crash screen');
});

// ---------------------------------------------------------------------------
// (3) Slot-0 exclusion, strongest producible form: FILES=1 makes the boot
// seed slot the ONLY slot - it matches EVERY other signature element
// (in use, unnamed while pristine, clean, carved on the pool seed runs),
// so the != 0 exclusion is the sole thing between the scan and freeing
// the editor's own seed buffer. PIN HONESTY: a pristine slot 0 can never
// be combined with a full multi-slot table through the UI (the first
// open Q4-reuses it, giving it a name), so this degenerate-cap pin
// proves the seed protection where the scan genuinely runs against the
// seed-shaped slot; the multi-slot cases rely on the same exclusion.
// ---------------------------------------------------------------------------
test('FILES=1: the boot seed slot survives the scan untouched (degenerate cap)', () => {
    const machine = boot({ALPHA, BETA}, ['FILES = 1']);
    assert.equal(machine.option('files'), 1, 'sanity: the degenerate cap took effect');

    // First open rides the Q4 reuse (slot 0 alone + pristine): succeeds.
    submitStraight(machine, 'DSK1.ALPHA');
    waitLoaded(machine, 'DSK1.ALPHA');
    assert.ok(inUse(machine, 0), 'the boot seed slot is in use');
    assert.equal(slotInfo(machine, 0).name, 'DSK1.ALPHA', 'Q4 gave slot 0 the loaded name');

    // Second open: dedupe/Q4 cannot serve it, alloc hits the full table,
    // the door scans - and must find NOTHING (slot 0 excluded; no other
    // slot exists below the cap).
    const freecntPre = freecnt(machine);
    submitStraight(machine, 'DSK1.BETA');
    machine.run(60);
    assert.ok(/Load into buffer/.test(machine.text()),
              'the degenerate-cap refusal must route into the picker as today');
    assert.ok(inUse(machine, 0), 'slot 0 must survive the scan (never reclaim the seed)');
    assert.equal(slotInfo(machine, 0).name, 'DSK1.ALPHA', 'slot 0 keeps its buffer identity');
    assert.equal(slotsInUse(machine), 1, 'the count must stay stable');
    assert.equal(freecnt(machine), freecntPre, 'the scan must not touch the pool');
    machine.press('f9').run(30);
    assert.ok(!/crash/i.test(machine.text()), 'no CPU crash screen');
});

// ---------------------------------------------------------------------------
// (4) Ambiguity guard on a NON-ZERO slot, strongest producible form: a
// ghost the user then typed into (the phantom [New file] buffer after an
// interrupted load accepts keystrokes; the next open's save(cur)
// snapshots the dirty flag into the slot) matches every OTHER signature
// element but the clean-snapshot one - it must NOT be freed. The door
// degrades to today's honest routing instead (worst case = today, by
// design: a wrong free of unsaved work is the forbidden class).
// ---------------------------------------------------------------------------
test('a typed-into phantom turns ambiguous and is deliberately NOT reclaimed', () => {
    const machine = boot({ALPHA, BETA, GAMMA, EPSILON, BIGLOAD}, ['FILES = 3']);
    fillToCap(machine, ['DSK1.ALPHA', 'DSK1.BETA', 'DSK1.GAMMA']);

    // Produce the ghost...
    interruptTakeover(machine, '3');
    assert.ok(isGhost(machine, 2), 'the orphan must exist before typing into it');

    // ...then type into the phantom buffer it displays: the unsaved
    // edits reach the slot via the next open's save(cur) snapshot.
    machine.type('PHANTOM').run(20);
    assert.equal(machine.peek16(symbolAddress('edb.dirty')), 0xffff,
                 'sanity: the phantom buffer took the edits (resident dirty)');

    // Hit the door: the scan sees the candidate turn dirty -> ambiguous
    // -> untouched -> NO retry -> the routing stands exactly as today.
    const freecntPre = freecnt(machine);
    submitStraight(machine, 'DSK1.EPSILON');
    machine.run(60);
    assert.ok(/Load into buffer/.test(machine.text()),
              'an ambiguous candidate must degrade to today\'s honest routing');
    assert.ok(inUse(machine, 2), 'the ambiguous slot must NOT be freed');
    assert.equal(slotInfo(machine, 2).name, '', 'it keeps its (cleared) identity');
    assert.equal(slotsInUse(machine), 3, 'the table stays at the cap');
    assert.equal(freecnt(machine), freecntPre, 'the ambiguous door must not touch the pool');
    assert.ok(!topLineContent(machine).toUpperCase().includes('EPSILON'),
              'the refused open must not have loaded');
    machine.press('f9').run(30);
    assert.ok(!/Load into buffer/.test(machine.text()), 'F9 dismisses the routed prompt');
    assert.ok(!/crash/i.test(machine.text()), 'no CPU crash screen');
});