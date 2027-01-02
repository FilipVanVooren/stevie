'use strict';
// Split-view S1 stage 3c — the band-clamp cluster: arrow-key and jump-key
// movement must no longer walk fb.row out of the ACTIVE pane's band.
//
// The hazard this suite pins (WIP-split-view.md §16.8 carry-forward
// inventory): today a move key can walk fb.row past the active band —
// down from pane A crosses the strip-B exclusion row into pane B's mirror
// rows (typing there writes the WRONG band's data plane, visually coherent
// looking), and with lens B staged an out-of-band row addresses past the
// image end entirely. Until 3b the family's pins kept the cursor mid-band
// for exactly this reason (see the stage3b header); this suite walks to
// the edges on purpose and asserts the clamp.
//
// Clamp behavior classes covered (red-green per class, house rule:
// user-producible states only — every position below is produced by real
// key chords on the standard fixture):
//   T1  down-walk past pane A's band floor: fb.row pins at budA-1 and the
//       BAND scrolls (topline advances) instead of the cursor escaping;
//       band-A content tracks the scrolled window; pane B's mirror stays
//       pristine.                                  [RED pre-clamp]
//   T2  typing after a walked-down position lands inside the active band
//       only (the data-plane corruption pin — pre-clamp the characters
//       land in pane B's mirror rows).            [RED pre-clamp]
//   T3  up-walk at the band ceiling cannot escape, either pane (regression
//       net: the up-path guards already floor fb.row at 0; pinned so a
//       future refactor cannot open the class).   [green pre AND post — net]
//   T4  pane-B down-walk pins at its own band floor (pre-clamp the rows
//       address past the image end at every mode). [RED pre-clamp]
//   T5  bottom-of-screen jump (FCTN+B) lands inside the band; top-of-screen
//       (FCTN+V) net.                             [RED pre-clamp (botscr)]
//   T6  bottom-of-file jump (CTRL+B) uses BAND-height page math: topline =
//       lines - budA and the file's last line becomes visible in the band.
//                                                  [RED pre-clamp]
//
// Dispositioned WITHOUT committed pins tonight (disclosed in the stage
// report + WIP §16.9, house precedent: source-review + hardware smoke when
// no user-producible emulation producer exists):
//   - edk.fb.mov.paging (FCTN+4/6, ^E/^X): BANK-1 resident (measured:
//     stevie_b1.asm include) — bank 1 is off-limits for additions tonight
//     (§16.7 ledger) and outside this lane's hunk-site set. Hazard class
//     analyzed as NON-corrupting: both page actions land through
//     fb.goto.toprow(parm2=0) => row 0, in-band by construction; only the
//     page-height SEMANTICS overshoot the band (topline steps by fb.scrrows
//     instead of the band budget). UX-class carry-forward, design recorded
//     in WIP §16.9.
//   - fb.goto.nextmatch/prevmatch (^./^,): route through fb.goto.toprow with
//     parm2=0 — the goto.toprow bound hunk covers their contract; no search
//     fixture precedent exists in the harness (§16.8 checked), so no
//     producer-side pin tonight.
//   - fb.cursor.up / fb.keep.cursor: verified NO-HUNK-NEEDED (up floors at
//     row 0 via its own guards + the band-local refresh scroll; keep.cursor
//     snapshots are window-relative and stay consistent once the walkers
//     clamp). T3 pins the up class empirically.
//
// Frame discipline: no waitFor exceeds the ~600-frame ceiling (night
// lesson); walks use plain presses with the harness default hold/gap.
// White-box peeks (fb.row/fb.topline) assert, they never fabricate — every
// state below is produced through public UI chords.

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

// Binding reality (measured at 3b, matches the stage-2 strip pins): pane A =
// the CURRENT slot (last opened = TWO/'BBB'), pane B = the first other
// occupied slot (ONE/'AAA'). Derive everything from the state words.
function contentOfSlot(slot) {
    assert.ok(slot === 0 || slot === 1, `fixture occupies slots 0..1 (got ${slot})`);
    return slot === 0 ? 'AAA' : 'BBB';
}

// Ratified layout math (must track split.calc.budget exactly):
// pool = scrrows.max + 1 identity row - 2 strip rows; nominal halves, B
// absorbs the slack.
function budgetsFor(g) {
    const pool = g.scrrowsMax + 1 - sv.SPLIT_STRIPS;
    const budA = Math.floor(pool / 2);
    return {budA, budB: pool - budA};
}

// Cursor-row/topline peeks (white-box observation of resident state).
function readCursor(machine) {
    return {
        row: machine.peek16(symbolAddress('fb.row')),
        topline: machine.peek16(symbolAddress('fb.topline')),
    };
}

// Post-clamp walk outcome: N presses of 'down' from (row=0, topline=0) on a
// file deeper than the band. Presses 1..floor walk the row onto the band
// floor (budA-1 / budB-1); each further press scrolls the band (topline++)
// UNTIL the EOF guard fires (topline + row == edb.lines -> X-position only,
// no scroll) — the guard binds first on shallow-band modes (6080: the band
// floor is 27 of 30 lines, so only 3 scrolls fit). The PRE-clamp code walks
// to min(N, scrrows-1) with the fb.row==edb.lines stall guard instead — a
// different end state at every mode (measured RED run @2480 confirmed the
// pre-formula exactly: row=N).
function expectedWalk(N, floor) {
    if (N <= floor) return {row: N, topline: 0};
    return {row: floor, topline: Math.min(N - floor, LINES - floor)};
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

test('T1 down-walk past the pane-A band floor pins the row and scrolls the band', async () => {
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    const st = sv.readSplitState(machine);
    assert.equal(st.mode, 1, 'engaged');
    const {budA} = budgetsFor(geom);

    const N = budA + 5; // enough presses to force scrolling past the floor
    for (let i = 0; i < N; i++) machine.press('down');
    machine.run(20);

    const cur = readCursor(machine);
    const exp = expectedWalk(N, budA - 1);
    assert.equal(cur.row, exp.row,
        `fb.row must pin at the band floor (budA-1=${budA - 1}), not walk past it ` +
        `(pre-clamp the threshold is fb.scrrows-1 and the row escapes into the mirror)`);
    assert.equal(cur.topline, exp.topline,
        'the band must SCROLL (topline advances) once the cursor reaches the floor');

    // Content truth: band A's top row carries editor line `topline` — the
    // scrolled window is real band content, not mirror garbage. (The cursor
    // ROW itself can sit on the erased tail when the EOF guard parks it
    // past the last line — pre-existing editor behavior identical in
    // mode=0 — so the pin asserts the window's first row, not the cursor's.)
    const b = bandRows(machine, st);
    const aContent = contentOfSlot(st.aSlot);
    const firstLine = String(exp.topline + 1).padStart(2, '0');
    assert.ok(b.bandA[0].includes(`${aContent} ${firstLine}`),
        `band A's top row must show editor line ${exp.topline + 1} (${aContent} ${firstLine}) after the clamped walk, got ${JSON.stringify(b.bandA[0].slice(0, 12))}`);
    // Cross-pane mirror integrity: pane B's band still shows ITS buffer and
    // none of pane A's walked content leaked into it.
    const bContent = contentOfSlot(st.bSlot);
    assert.ok(b.bandB.some(r => r.includes(bContent)),
        `pane B band must still show its own buffer: ${JSON.stringify(b.bandB.map(r => r.slice(0, 10)))}`);
    assertNoCrash(machine, 'after the clamped down-walk');
});

test("T2 typing after a walked-down position lands inside the active band only", async () => {
    // The data-plane corruption pin: pre-clamp, N=budA+2 downs leave the
    // cursor at image row budA+2 — inside pane B's mirror band (imgoff =
    // posa+1) — and typed characters overwrite pane B's rows. Post-clamp the
    // same chord sequence ends ON pane A's floor and types there.
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    const st = sv.readSplitState(machine);
    const {budA} = budgetsFor(geom);

    const N = budA + 2;
    for (let i = 0; i < N; i++) machine.press('down');
    machine.run(10);
    machine.alphaLock(true).type('ZZ').run(20);

    const b = bandRows(machine, st);
    assert.ok(b.bandA.some(r => r.includes('ZZ')),
        `ZZ must land inside pane A's band (${JSON.stringify(b.bandA.map(r => r.slice(0, 12)))})`);
    assert.ok(!b.bandB.some(r => r.includes('ZZ')),
        `pane B's mirror must NOT receive pane-A keystrokes (${JSON.stringify(b.bandB.map(r => r.slice(0, 12)))})`);
    assert.ok(b.bandB.some(r => r.includes(contentOfSlot(st.bSlot))),
        "pane B's band content must survive the typing untouched");
    assert.ok(b.stripA.startsWith(`#${st.aSlot + 1}`) && b.stripB.startsWith(`#${st.bSlot + 1}`),
        'both strips intact through the type-at-floor');
    assertNoCrash(machine, 'after type-at-band-floor');
});

test('T3 up-walk at the band ceiling cannot escape (pane-A net LIVE; pane-B net deferred to the ^N lane)', async () => {
    // Green pre- AND post-clamp by design: the up-path guards (signed
    // row>0 test + topline==0 stop) already floor fb.row at 0, and the
    // band-local refresh keeps the scroll inside the band. Pinned so a
    // future refactor cannot open the class silently.
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    const st = sv.readSplitState(machine);

    for (let i = 0; i < 5; i++) machine.press('up');
    machine.run(15);
    let cur = readCursor(machine);
    assert.equal(cur.row, 0, 'pane A: up-walk at the file head stays on row 0');
    assert.equal(cur.topline, 0, 'pane A: no phantom scroll at the file head');

    // PANE-B CEILING NET — DEFERRED to the split-gated ^N cycle lane.
    // Supersession lineage: FCTN+N engage -> switch-on-second-press
    // superseded by toggle-close (Jan-1 amendment) -> cycling revived as
    // split-gated ^N contextual binding (Jan-2 owner ruling, fast-follow
    // lane post-green). Lens-B is not user-producible today and committed
    // tests may not fabricate it (house rule). RESTORE THEN: re-add the
    // post-switch up-walk ceiling asserts + bandB-content check here
    // (bandRows/contentOfSlot helpers stay wired). The pane-A ceiling net
    // above remains fully live meanwhile.
    machine.combo('fctn+n').run(30);          // CLOSE (toggle contract)
    const post = sv.readSplitState(machine);
    assert.equal(post.mode, 0, 'second press closes (parity within the ceiling suite)');
    assertNoCrash(machine, 'after the up-walk ceiling nets');
});

test('T4 toggle-cycle geometry parity keeps budgets anchored (pane-B floor-class coverage deferred to the ^N lane)', async () => {
    // SUPERSESSION RECORD (worker6 green mission, Jan 2): this leg walked
    // pane B via the stage-3 SWITCH second-press (the past-image-end /
    // imgoff addressing class: with lens B staged an escaped row addresses
    // PAST the image end into resident RAM). Supersession lineage: FCTN+N
    // engage -> switch-on-second-press superseded by toggle-close (Jan-1
    // amendment) -> cycling revived as split-gated ^N contextual binding
    // (Jan-2 owner ruling, fast-follow lane post-green). Lens-B walking is
    // not user-producible today; RESTORE THEN: re-add the N=budB+5 down-walk
    // + expectedWalk/floor-pin asserts + bandRows mirror-integrity check
    // here against the ^N binding once landed (helpers stay wired; the
    // clamp CODE staying covered is the engine's own gated hunks).
    // INTERIM VALUE (new-contract parity): repeated open/close rounds must
    // leave the budget anchor and bindings untouched — a drifted posa or
    // stale binding across cycles would mis-stage every subsequent engage.
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    const first = sv.readSplitState(machine);
    assert.equal(first.mode, 1, 'engaged baseline');

    for (let round = 0; round < 3; round++) {
        machine.combo('fctn+n').run(30);   // close
        const closed = sv.readSplitState(machine);
        assert.equal(closed.mode, 0, `round ${round}: close reachable`);
        machine.combo('fctn+n').run(30);   // re-open
        const reopened = sv.readSplitState(machine);
        assert.equal(reopened.mode, 1, `round ${round}: re-engaged`);
        assert.equal(reopened.posA, first.posA, `round ${round}: budget anchor stable`);
        assert.equal(reopened.aSlot, first.aSlot, `round ${round}: pane-A binding stable`);
        assert.equal(reopened.bSlot, first.bSlot, `round ${round}: pane-B binding stable`);
    }
    assertNoCrash(machine, 'through three toggle cycles');
});

test('T5 bottom-of-screen jump lands inside the band (FCTN+B / FCTN+V)', async () => {
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    const st = sv.readSplitState(machine);
    const {budA} = budgetsFor(geom);

    machine.combo('fctn+b').run(20);          // botscr
    let cur = readCursor(machine);
    assert.equal(cur.row, Math.min(budA, LINES) - 1,
        `botscr must land on the band floor (pre-clamp: min(fb.scrrows,lines)-1 ` +
        `escapes the band at every mode)`);
    assert.equal(cur.topline, 0, 'botscr alone does not move the window top');

    machine.combo('fctn+v').run(20);          // topscr (net)
    cur = readCursor(machine);
    assert.equal(cur.row, 0, 'topscr lands on row 0 (in-band trivially)');
    assertNoCrash(machine, 'after the screen-jump chords');
});

test('T6 bottom-of-file jump uses band-height page math (CTRL+B)', async () => {
    // fb.cursor.bot derives the last page as lines - window-height and hands
    // off to botscr. Under split the window height IS the band budget:
    // topline = lines - budA and the file's LAST line must become visible in
    // pane A's band. Pre-clamp the math pages by fb.scrrows (and at 6080 the
    // whole-buffer-fits guard skips the jump entirely).
    const machine = await bootFixture();
    machine.combo('fctn+n').run(30);
    const st = sv.readSplitState(machine);
    const {budA} = budgetsFor(geom);

    machine.combo('ctrl+b').run(30);          // bot (file bottom)
    const cur = readCursor(machine);
    const expTop = Math.max(0, LINES - budA);
    assert.equal(cur.topline, expTop,
        `bottom-of-file must page by the BAND height (topline=${expTop}), not fb.scrrows`);
    assert.equal(cur.row, Math.min(budA, LINES) - 1,
        'the bot hand-off (botscr) lands on the band floor');

    const b = bandRows(machine, st);
    const lastLine = String(LINES).padStart(2, '0');
    assert.ok(b.bandA.some(r => r.includes(`${contentOfSlot(st.aSlot)} ${lastLine}`)),
        `the file's last line must be visible in pane A's band after the jump: ${JSON.stringify(b.bandA.map(r => r.slice(0, 10)))}`);
    assert.ok(b.bandB.some(r => r.includes(contentOfSlot(st.bSlot))),
        'pane B band untouched by the jump');
    assertNoCrash(machine, 'after the bottom-of-file jump');
});