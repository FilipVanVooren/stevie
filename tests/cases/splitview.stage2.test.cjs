'use strict';
// Split-view S1 stage 2 — FCTN+N engage: state binding, dual identity
// strips (D7), the honest blank band, lens preservation, engage-chord
// semantics (idempotence as superseded by the stage-3 switch: see the
// dedicated test below).
//
// What this stage ships (WIP-split-view.md §10/S1 plan):
//   - edk.key.repeat intercept: FCTN+N with editor focus farjumps to
//     split.engage (bank 9, registry slot 18). CHORD ARRIVAL (P5) is
//     pinned BEHAVIOURALLY — the emulator's keycode1 peeks read 0
//     post-release, so the mode-word flip below is the arrival
//     evidence; a hardware smoke remains recommended at acceptance.
//   - engage guards G1-G6 (idempotence / pane-up / special-file /
//     occupancy walk / ruler-off D4 / budget P1), bind commit into
//     tv.split.*, and the two-step activate dance that round-trips
//     the lens back to pane A through the real FCB snapshot path
//     (no duplicated swap logic, no stale pointers — R2 GO verdict).
//   - edb.file.activate mode gate (bank 8) -> split.paint (slot 19):
//     bound activates repaint strips + cursor; foreign activates fall
//     back to the standard fb.restore full repaint (interim until the
//     stage-3 routing layer).
//   - Dual strips: '#N' tag + buffer name + '(here)' on the active
//     pane (column map documented on split.render.strips). Pane B's
//     TEXT BAND IS BLANKED, not rendered: the both-halves content
//     repaint pipeline is WIP §7's "full redraw of both halves" and
//     lands at stage 3 (measured: copy.pane's fb-image premise was
//     false — fb.top.ptr is the single work row). Refusal paths
//     (G2-G6 hints) and the FCTN+N switch are stage-3/4 scope; this
//     suite pins the happy path across all three modes.
//
// User-producible states only (house rule); white-box peeks assert,
// they never fabricate. Runs per mode via STEVIE_TEST_MODE like the
// rest of the family.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const {symbolAddress} = require('../harness/symbols.cjs');
const sv = require('./splitview.lib.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;
const geom = sv.GEOM[mode];
assert.ok(geom, `splitview.lib GEOM has no entry for mode ${mode}`);

// Nominal half per D5/§9: the pool minus the two strips, floored —
// pane A takes the floor side, pane B absorbs any slack row.
const NOMINAL_POS_A = Math.floor((geom.poolBase - sv.SPLIT_STRIPS) / 2);

const ONE = Array.from({length: 30}, (_, i) => `AAA ${String(i + 1).padStart(2, '0')}`);
const TWO = Array.from({length: 30}, (_, i) => `BBB ${String(i + 1).padStart(2, '0')}`);

async function bootFixture() {
    const machine = await bootStevie({mode, disk: 'TIFDC',
        disks: {DSK1: disk.diskFiles({ONE: ONE.map(l => l.padEnd(41, '.')),
                                      TWO: TWO.map(l => l.padEnd(41, '.'))})}});
    machine.openFile('DSK1.ONE');
    machine.run(30);
    machine.openFile('DSK1.TWO');
    machine.run(30);
    return machine;
}

function assertNoCrash(machine, where) {
    assert.ok(!machine.text().includes('System crashed'),
              `no cpu.crash dump may appear ${where}`);
}

test('FCTN+N engages the split: bindings, strips, honest band, lens preserved', async () => {
    const machine = await bootFixture();
    const addr = sv.resolveGuarded();

    // Pre-state: nothing bound (stage-1 contract, re-pinned here).
    const pre = sv.readSplitState(machine, addr);
    assert.equal(pre.mode, 0, 'split must be off before the chord');
    assert.equal(pre.aSlot, sv.SENTINEL_UNBOUND);
    assert.equal(pre.bSlot, sv.SENTINEL_UNBOUND);

    const lensBefore = machine.peek16(symbolAddress('edb.slot.num'));

    machine.combo('fctn+n').run(30);      // P5 arrival pin: behavioural
    assertNoCrash(machine, 'after the engage chord');

    const st = sv.readSplitState(machine, addr);
    assert.equal(st.mode, 1, 'tv.split.mode must read split.mode.stack (1) after engage');
    assert.equal(st.active, 0, 'pane A owns focus at engage (§9)');
    assert.notEqual(st.aSlot, sv.SENTINEL_UNBOUND, 'pane A must bind to the current lens');
    assert.equal(st.aSlot, lensBefore - 1, 'pane A binds to edb.slot.num-1');
    assert.notEqual(st.bSlot, sv.SENTINEL_UNBOUND, 'pane B must bind to another occupied slot');
    assert.notEqual(st.bSlot, st.aSlot, 'panes must be distinct buffers');
    assert.equal(st.posA, NOMINAL_POS_A,
                 `posa must hold the nominal half (${NOMINAL_POS_A}) for mode ${mode}`);
    assert.equal(st.rulerVisible, 0, 'D4: engage hides the ruler (flag cleared)');

    // Lens round-trip: the dance ends with the ORIGINAL buffer resident.
    assert.equal(machine.peek16(symbolAddress('edb.slot.num')), lensBefore,
                 'the activate dance must return the lens to pane A');

    // Dual strips (D7): tag + name per pane; '(here)' on the active one.
    const rows = sv.rows(machine);
    const stripA = rows[0];
    const stripB = rows[st.posA + 1];
    assert.ok(stripA.startsWith(`#${st.aSlot + 1}`),
              `pane A strip leads with its slot tag #${st.aSlot + 1} (got ${JSON.stringify(stripA.slice(0, 8))})`);
    assert.ok(stripB.startsWith(`#${st.bSlot + 1}`),
              `pane B strip leads with its slot tag #${st.bSlot + 1} (got ${JSON.stringify(stripB.slice(0, 8))})`);
    assert.ok(stripA.includes('DSK1.TWO'), 'pane A strip carries the resident buffer name');
    assert.ok(stripB.includes('DSK1.ONE'), 'pane B strip carries the bound buffer name');
    assert.ok(stripA.includes('(here)'), 'the active pane strip marks (here) at column 70');
    assert.ok(!stripB.includes('(here)'), 'the inactive pane strip carries no (here) (v1)');

    // Mirror band (stage 3b supersedes the stage-2 honest-blank
    // interim, disclosed then): pane B's text region renders the BOUND
    // buffer's own content — here DSK1.ONE's 'AAA' lines — under its
    // strip. Deep band pins live in splitview.stage3b.test.cjs.
    const band = rows.slice(st.posA + 2, geom.botrow);
    assert.ok(band.some(r => r.includes('AAA')),
              `pane B's band must show the bound buffer's content (${JSON.stringify(band.map((r) => r.slice(0, 10)))})`);
});

test('a second engage chord CLOSES the split (toggle contract; Jan-1 amendment)', async () => {
    // Owner ruling Jan 1 evening: FCTN+N is an OPEN/CLOSE toggle — the
    // second press collapses. SUPERSEDES the stage-3 switch-on-second-
    // press semantics this leg originally pinned. Cycling revives as a split-gated ^N contextual binding (Jan-2 owner
    // ruling; fast-follow lane post-green) — when that lane lands,
    // focus-flip coverage returns THERE, not here.
    // Protective intent preserved: bindings + budget anchor survive the
    // chord untouched (collapse leaves them committed by design, WIP
    // §16.9.3); no crash; the chord is never inert.
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    const first = sv.readSplitState(machine);
    assert.equal(first.mode, 1, 'engaged baseline for the pin');

    machine.combo('fctn+n').run(20);
    assertNoCrash(machine, 'after the second engage chord');
    const second = sv.readSplitState(machine);
    assert.equal(second.mode, 0, 'TOGGLE CONTRACT: the second press closes');
    assert.equal(second.aSlot, first.aSlot, 'pane A binding untouched (committed-by-design survives collapse)');
    assert.equal(second.bSlot, first.bSlot, 'pane B binding untouched');
    assert.equal(second.posA, first.posA, 'budget anchor untouched');
});

test('post-engage editing keeps the layout honest (band semantics disclosed)', async () => {
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    const st = sv.readSplitState(machine);

    // (a) Immediately post-engage and through settle: pane B's band shows
    // the OTHER buffer's content — the stage-3b mirror-image pipeline
    // supersedes the stage-2 honest-blank interim (disclosed then; flipped
    // here when the pipeline landed, WIP §16.8). Deep band pins live in
    // splitview.stage3b.test.cjs.
    const rowsEngaged = sv.rows(machine);
    const bandBEngaged = rowsEngaged.slice(st.posA + 2, geom.botrow);
    assert.ok(bandBEngaged.some(r => r.includes('AAA')),
              `pane B's band must show its own buffer post-engage (${JSON.stringify(bandBEngaged.map((r) => r.slice(0, 10)))})`);

    machine.alphaLock(true).type('XYZ').run(20);   // edit inside pane A's view
    assertNoCrash(machine, 'after typing post-engage');

    // INPUT-LIVENESS PIN (stage-3, measured necessity): a cross-bank hop
    // from key-handling context once corrupted the whole key pipeline
    // silently (emit stuck, no recovery) and later bound phantom slots;
    // these assertions are the committed net against that regression
    // class — the typed text MUST land in pane A's visible band.
    const rowsLIVE = sv.rows(machine);
    const bandLive = rowsLIVE.slice(1, st.posA + 1);
    assert.ok(bandLive.some(r => r.includes('XYZ')),
              `typed text must land inside pane A's band (${JSON.stringify(bandLive.map((r) => r.slice(0, 12)))})`);

    const rows = sv.rows(machine);
    assert.ok(rows[0].startsWith(`#${st.aSlot + 1}`), 'pane A strip survives editing');
    // Mirror semantics (stage 3b): the image IS the layout, so edit-driven
    // partial dumps and the full-dump path (base overridden to the image
    // origin while engaged) both repaint each band from its OWN rows —
    // the disclosed interim (active-buffer rows smearing under pane B
    // post-edit) is closed. The typed XYZ above must therefore still sit
    // in pane A's band with pane B's content intact underneath its strip.
    const rowsPost = sv.rows(machine);
    assert.ok(rowsPost.slice(st.posA + 2, geom.botrow).some(r => r.includes('AAA')),
              "pane B's band must keep its own buffer's content through pane-A edits");
    const stAfter = sv.readSplitState(machine);
    assert.equal(stAfter.mode, 1, 'still engaged');
    assert.equal(stAfter.posA, st.posA, 'budget anchor unchanged by editing');
});