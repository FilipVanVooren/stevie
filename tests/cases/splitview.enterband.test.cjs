'use strict';
// Split-view F2 lane — ENTER band-clamp pin (WIP §16.8 clamp family;
// diagnosis REPORT §2 / spec §2.4 pin sketch, fix-splitview-f2-enterband lane).
//
// The hazard this suite pins: edk.act.newline (edk.fb.mod.asm) decided its
// scroll-vs-walk bound against the raw @fb.scrrows window instead of the
// split BAND bound (@tv.split.budlim) — it missed the stage-3c clamp pass
// its siblings carry (fb.cursor.down.asm:57-70 idiom). Measured pre-fix
// signatures (diag2 REPORT §2.1/§2.2, BOTH trees fa712972 + b2ac9102):
//   M6  ENTER with fb.row == budlim-1 escapes to fb.row == budlim; the drawn
//       block lands ON strip-B's visible screen row (posA+1);
//   SEQ C escalation: each further ENTER walks the logical cursor one row
//       deeper (13 -> 14 -> ... -> scrrows-1 measured at 3080), while
//       down-keys stick-scroll beneath (fb.cursor.down IS clamped, so an
//       escaped row >= budlim-1 takes its scroll branch forever — recovery
//       only via pane-switch or up-key);
//   SEQ B/D discriminators: the down-walk alone never escapes, and mid-band
//       ENTER is clean — the escape needs the band-bottom position.
// Post-clamp semantics pinned (mirrors fb.cursor.down at its floor): ENTER
// at the band floor takes the SCROLL branch — topline advances, fb.row pins
// at budlim-1, the bounded refresh rebuilds the band (SEQ B measures the
// walk-alone scroll behaviour as correct under split).
//
// User-producible states only (house rule): every position below is produced
// by real key chords on the standard fixture — ctrl+v (goto top), home,
// down-walks, ENTER presses. White-box peeks observe resident words, they
// never fabricate state. Mode-0 behaviour is untouched by the fix by
// construction (gate reads 0 => classic bound => identical values — the
// stage-3c guarantee shape); the net legs T3/T4 below are green pre AND post
// and anchor what "unchanged" means for the walk and mid-band ENTER paths.
//
// Frame discipline: settles stay far below the waitFor ceiling; the drawn-cell
// proof uses the family's bounded single-cell blink poll (cellBlinks, <=48
// frames, attribute alternation signature) — never a full-grid phase-diff
// scrape (fix-lane lesson: those raced the dump passes). Theme attributes are
// derived from LIVE tenant words where needed (splitview.lib), never hardcoded.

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

const ONE = Array.from({length: 30}, (_, i) => `AAA ${String(i + 1).padStart(2, '0')}`);
const TWO = Array.from({length: 30}, (_, i) => `BBB ${String(i + 1).padStart(2, '0')}`);
const LINES = 30; // fixture depth — every walk below stays inside it

async function bootFixture(files = {ONE, TWO}) {
    const flat = {};
    for (const [name, lines] of Object.entries(files)) flat[name] = lines.map(l => l.padEnd(41, '.'));
    const machine = await bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles(flat)}});
    if (files.ONE) { machine.openFile('DSK1.ONE'); machine.run(30); }
    if (files.TWO) { machine.openFile('DSK1.TWO'); machine.run(30); }
    return machine;
}

function assertNoCrash(machine, where) {
    assert.ok(!machine.text().includes('System crashed'),
              `no cpu.crash dump may appear ${where}`);
}

// Binding reality (stage-3c precedent): pane A = the CURRENT slot (last
// opened = TWO/'BBB'), pane B = the first other occupied slot (ONE/'AAA').
function contentOfSlot(slot) {
    assert.ok(slot === 0 || slot === 1, `fixture occupies slots 0..1 (got ${slot})`);
    return slot === 0 ? 'AAA' : 'BBB';
}

// Ratified layout math (must track split.calc.budget exactly; stage-3c helper).
function budgetsFor(g) {
    const pool = g.scrrowsMax + 1 - sv.SPLIT_STRIPS;
    const budA = Math.floor(pool / 2);
    return {budA, budB: pool - budA};
}

function readCursor(machine) {
    return {
        row: machine.peek16(symbolAddress('fb.row')),
        topline: machine.peek16(symbolAddress('fb.topline')),
    };
}

function bandRows(machine, st) {
    const rows = sv.rows(machine);
    return {
        all: rows,
        stripA: rows[0],
        bandA: rows.slice(1, st.posA + 1),
        stripB: rows[st.posA + 1],
        bandB: rows.slice(st.posA + 2, geom.botrow),
    };
}

// Position the cursor on the LAST IN-BAND ROW (fb.row == budlim-1, topline 0)
// through public UI chords only: ctrl+v (buffer top) + home (column normalise)
// then exactly budlim-1 down presses. Returns the precondition snapshot.
async function walkToBandFloor(machine, budlim) {
    machine.press('top').run(20);
    machine.press('home').run(10);
    for (let i = 0; i < budlim - 1; i++) machine.press('down').run(6);
    machine.run(20);
    return readCursor(machine);
}

test('T1 ENTER at the band floor scrolls the band instead of escaping (F2 main pin)', async () => {
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 1, 'engaged');
    assert.equal(st.active, 0, 'binding reality: focus-owner pane A at engage');
    const {budA} = budgetsFor(geom);
    // Derivation guard: the live band bound must match the ratified budget
    // math — the pin positions against st.budlim but asserts the geometry too.
    assert.equal(st.budlim, budA,
        `live tv.split.budlim (>${st.budlim.toString(16)}) must equal the ratified pane-A budget ${budA}`);

    const pre = await walkToBandFloor(machine, st.budlim);
    assert.equal(pre.row, st.budlim - 1,
        `precondition: the down-walk must settle on the last in-band row (${st.budlim - 1}), got ${pre.row}`);
    assert.equal(pre.topline, 0, 'precondition: the walk alone must not scroll yet');

    machine.press('enter').run(40);
    const cur = readCursor(machine);
    assert.ok(cur.row < st.budlim,
        `fb.row must stay INSIDE the band after ENTER at the floor (< budlim=${st.budlim}); ` +
        `measured ${cur.row} — the pre-fix decision bound was fb.scrrows-1, so the row ESCAPED to ${cur.row}`);
    assert.equal(cur.row, st.budlim - 1,
        'the clamped ENTER at the floor takes the scroll branch: the row pins, the band moves');
    assert.ok(cur.topline > pre.topline,
        `ENTER at the band floor must SCROLL the band (topline ${pre.topline} -> ${cur.topline})`);

    // User-visible consequence: the drawn cursor block must blink at an
    // IN-BAND cell (screen rows 1..posA are pane A's band; posA+1 is strip B
    // — the pre-fix M6 signature drew the block exactly there). Derived from
    // the resident words via the family lib, never hardcoded.
    const stPost = sv.readSplitState(machine);
    const addr = sv.resolveFix();
    const exp = sv.expectedDrawnCell(machine, stPost, addr);
    assert.ok(exp.row >= 1 && exp.row <= stPost.posA && exp.col >= 0 && exp.col < 80,
        `the expected drawn cell must sit inside pane A's band (row ${exp.row} vs band 1..${stPost.posA}, col ${exp.col})`);
    const blink = sv.cellBlinks(machine, exp.row, exp.col);
    assert.ok(blink.values.length >= 2,
        `the drawn cursor block must blink at the in-band cell (${exp.row},${exp.col}) after the clamped ENTER — ` +
        `the cell held only ${blink.values.join('/')} over ${blink.frames} polled frames`);

    // Sticky-scroll signature gone: further down keys keep the row pinned at
    // the floor while the band keeps scrolling (the EOF guard may stop the
    // scroll early on shallow bands — 6080 fits fewer than 3, see stage3c
    // expectedWalk — so the assertion is monotone advance, not +3 exactly).
    const tlAfterEnter = cur.topline;
    for (let i = 0; i < 3; i++) machine.press('down').run(6);
    machine.run(20);
    const walked = readCursor(machine);
    assert.equal(walked.row, st.budlim - 1,
        `post-walk: the row must stay pinned at the band floor after ENTER + 3 downs, got ${walked.row} ` +
        `(pre-fix the escaped row stuck out-of-band while topline ran underneath)`);
    assert.ok(walked.topline > tlAfterEnter,
        `post-walk: the band must keep scrolling under the pinned row (topline ${tlAfterEnter} -> ${walked.topline})`);

    // Content truth: band A tracks the scrolled window; pane B untouched;
    // strips intact (stage-3c T1 assertion class).
    const b = bandRows(machine, stPost);
    const aContent = contentOfSlot(stPost.aSlot);
    const firstLine = String(walked.topline + 1).padStart(2, '0');
    assert.ok(b.bandA[0].includes(`${aContent} ${firstLine}`),
        `band A's top row must show editor line ${walked.topline + 1} (${aContent} ${firstLine}), got ${JSON.stringify(b.bandA[0].slice(0, 12))}`);
    assert.ok(b.bandB.some(r => r.includes(contentOfSlot(stPost.bSlot))),
        `pane B band must still show its own buffer: ${JSON.stringify(b.bandB.map(r => r.slice(0, 10)))}`);
    assert.ok(b.stripA.startsWith(`#${stPost.aSlot + 1}`) && b.stripB.startsWith(`#${stPost.bSlot + 1}`),
        'both strips intact through the ENTER-at-floor sequence');
    assertNoCrash(machine, 'after ENTER at the band floor');
});

test('T2 escalation guard: ENTER x5 from the band floor never exceeds budlim-1', async () => {
    // The diag2 SEQ-C compounding signature (measured row 13 -> 14 -> ... ->
    // 27 at 3080, one row per press) must be dead: every ENTER at/above the
    // floor now scrolls; the row can never climb past the band.
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 1, 'engaged');

    const pre = await walkToBandFloor(machine, st.budlim);
    assert.equal(pre.row, st.budlim - 1, 'precondition: settled on the last in-band row');

    let prevTop = pre.topline;
    for (let k = 1; k <= 5; k++) {
        machine.press('enter').run(30);
        const cur = readCursor(machine);
        assert.ok(cur.row <= st.budlim - 1,
            `ENTER #${k}: fb.row must never exceed budlim-1=${st.budlim - 1} (pre-fix escalation walked it ` +
            `one row per press toward scrrows-1), measured ${cur.row}`);
        assert.ok(cur.topline >= prevTop,
            `ENTER #${k}: topline must never regress (${prevTop} -> ${cur.topline})`);
        prevTop = cur.topline;
    }
    assert.ok(prevTop > pre.topline,
        `the repeated ENTERs must have scrolled the band at least once (topline ${pre.topline} -> ${prevTop})`);
    assertNoCrash(machine, 'after the ENTER escalation guard');
});

test('T3 discriminator: the down-walk alone never reaches the band bound (SEQ B net)', async () => {
    // Green pre AND post by design (fb.cursor.down carried the stage-3c hunk):
    // pinned here so the ENTER pin cannot be misread — the escape requires
    // the unclamped newline path, not the walk.
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 1, 'engaged');

    const N = st.budlim + 3; // past the floor: floor-pins plus scrolls
    for (let i = 0; i < N; i++) machine.press('down').run(6);
    machine.run(20);
    const cur = readCursor(machine);
    assert.ok(cur.row < st.budlim,
        `walk-alone must never reach the band bound (row ${cur.row} vs budlim ${st.budlim})`);
    assert.equal(cur.row, st.budlim - 1, 'the walk pins at the floor like stage3c T1');
    assert.ok(cur.topline > 0, 'and scrolls the band past the floor');
    assertNoCrash(machine, 'after the walk-alone discriminator');
});

test('T4 control: ENTER mid-band walks cleanly (SEQ D net)', async () => {
    // Green pre AND post by design: the defect needs the band-bottom
    // position. Mid-band ENTER is the classic row+1 walk in both worlds —
    // pinned as the isolation control the diagnosis used.
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 1, 'engaged');

    machine.press('top').run(20);
    for (let i = 0; i < 4; i++) machine.press('down').run(6);
    machine.run(15);
    let cur = readCursor(machine);
    assert.equal(cur.row, 4, 'precondition: mid-band row 4');

    machine.press('enter').run(40);
    cur = readCursor(machine);
    assert.equal(cur.row, 5,
        `mid-band ENTER must be the plain row+1 walk (got ${cur.row}) — clean in BOTH worlds`);
    assert.ok(cur.row < st.budlim, 'mid-band ENTER stays in-band trivially');
    assert.equal(sv.readSplitState(machine).mode, 1, 'still engaged after the mid-band ENTER');
    assertNoCrash(machine, 'after the mid-band ENTER control');
});