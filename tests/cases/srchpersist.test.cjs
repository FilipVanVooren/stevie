'use strict';
// Search-result continuity across buffer switches (fix-srch-persist).
//
// Owner-reported bug: after a search, jumping to another buffer and back left
// the match COUNT visible in the first buffer but every ^,/^. chord jumped to
// the file's last line instead of the next match.
//
// Mechanism (pinned with tests/probe-srchpersist.cjs white-box peeks): the
// match index lives in shared fixed CPU RAM (edb.srch.idx.rtop >f100, .ctop
// >f500) while srch.matches/curmatch ride the 222-byte edb.struct snapshot in
// the FCB slot (edb.table.save/load). Every prepare-family event - opening a
// file from DSK or carving a free slot - ran tv.reset -> edb.find.init, which
// filled the SHARED index with >ff while the waiting buffer's count fields
// survived its slot snapshot. Coming back: count visible, index dead, and the
// nav chords read >ffff line numbers -> fb.goto.toprow clamped to EOF/the last
// line. Pure activation (chord between two open buffers) never clobbered; the
// fix stops edb.find.init from filling the index at all - every reader gates
// on srch.matches <> 0 and only inspects entries below matches, and each scan
// refills the index entry-by-entry.
//
// Staleness semantics (pinned by the last case): edits never invalidate srch
// state today - no edit path touches it - so cross-switch behaviour mirrors
// that: the index rides along as-is, and a same-line edit keeps its line
// numbers valid exactly like the single-buffer case.

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');
const {symbolAddress} = require('../harness/symbols.cjs');
const assertions = require('../harness/assert.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

/** Boot with DSK1 holding the given files. */
function boot(files) {
    return bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles(files)}});
}

// Two CAT matches in ALPHA (rows 0 and 1), distinct tokens elsewhere.
const ALPHA = ['ALPHA CAT one', 'SECOND CAT two'];
const BETA = ['BETA DOG dog', 'ANOTHER DOG line'];
const GAMMA = ['GAMMA pig', 'another pig line'];

/** Resident mirror of the active slot number (edb.slot.num, = slot index + 1). */
function slotNum(machine) {
    const address = symbolAddress('edb.slot.num');
    assert.notEqual(address, null, 'edb.slot.num is not in build/list.');
    return machine.peek16(address);
}

function addr(name) {
    const address = symbolAddress(name);
    assert.notEqual(address, null, `${name} is not in build/list.`);
    return address;
}

/** White-box search state: the count fields plus the shared match index. */
function srchState(machine) {
    const rtop = addr('edb.srch.idx.rtop');
    const ctop = addr('edb.srch.idx.ctop');
    const matches = machine.peek16(addr('edb.srch.matches'));
    const entries = [];
    for (let i = 0; i < matches; i++) {
        entries.push({row: machine.peek16(rtop + 2 * i),
                      col: machine.peek8(ctop + i)});
    }
    return {matches, curmatch: machine.peek16(addr('edb.srch.curmatch')), entries};
}

/** The "n/m" hit counter on the top status line (pane.topline search mode). */
function hitsLabel(machine) {
    const topline = machine.screen({rows: 1})[0] ?? '';
    const found = topline.match(/(\d+)\/(\d+)\s*$/);
    assert.ok(found, `the top line must show the search hit counter, got: ${topline}`);
    return {current: Number(found[1]), total: Number(found[2])};
}

/** Run Find in the active buffer for `text` (lands on the first match). */
function runFind(machine, text) {
    machine.combo('ctrl+f').run(30);
    machine.waitForText(/Enter search string/, {timeout: 200});
    machine.type(text).press('enter').run(90);
    machine.run(30);
}

test('search results survive a plain buffer round-trip', () => {
    const machine = boot({ALPHA, BETA});
    machine.openFile('DSK1.ALPHA');          // #1 (slot 0)
    machine.openFile('DSK1.BETA');           // #2 (slot 1, active)
    machine.combo('ctrl+1').run(30);         // work in ALPHA (#1)
    assert.equal(slotNum(machine), 1);

    runFind(machine, 'CAT');
    const before = srchState(machine);
    assert.equal(before.matches, 2, 'CAT must match twice in ALPHA');
    assert.deepEqual(before.entries, [{row: 0, col: 6}, {row: 1, col: 7}],
                     'the index must hold both match positions');
    assert.equal(hitsLabel(machine).total, 2);

    // Advance to match #2, then leave and come back through BETA.
    machine.combo('ctrl+.').run(40);
    assert.equal(srchState(machine).curmatch, 1, '^ advances to the second match');

    machine.combo('ctrl+2').run(40);         // to BETA (#2)
    assert.equal(slotNum(machine), 2);
    machine.combo('ctrl+1').run(40);         // back to ALPHA (#1)
    assert.equal(slotNum(machine), 1);

    // The phantom state must be gone: count AND index intact...
    const after = srchState(machine);
    assert.equal(after.matches, 2, 'the match count survives the round-trip');
    assert.deepEqual(after.entries, before.entries,
                     'the match index survives the round-trip');
    assert.equal(after.curmatch, 1, 'the match position survives the round-trip');
    assert.equal(hitsLabel(machine).total, 2, 'the hit counter still shows');

    // ...and navigation continues from where it left off: ^ wraps to match #1.
    machine.combo('ctrl+.').run(40);
    assertions.lineEquals(machine, 1, 'ALPHA CAT one');
    assert.equal(srchState(machine).curmatch, 0);
    assert.equal(hitsLabel(machine).current, 1);
});

test('an edit in the other buffer during the round-trip keeps navigation', () => {
    const machine = boot({ALPHA, BETA});
    machine.openFile('DSK1.ALPHA');          // #1
    machine.openFile('DSK1.BETA');           // #2 (active)
    machine.combo('ctrl+1').run(30);

    runFind(machine, 'CAT');
    machine.combo('ctrl+.').run(40);         // stand on match #2

    machine.combo('ctrl+2').run(40);         // to BETA (#2)
    machine.type('EDITED').run(20);          // edit B while away
    machine.combo('ctrl+1').run(40);         // back to ALPHA (#1)

    assert.deepEqual(srchState(machine).entries, [{row: 0, col: 6}, {row: 1, col: 7}],
                     'the index is untouched by an edit in another buffer');
    machine.combo('ctrl+.').run(40);         // wraps to match #1
    assertions.lineEquals(machine, 1, 'ALPHA CAT one');
    assert.equal(hitsLabel(machine).current, 1);
});

test('carving a free slot between search and return keeps navigation', () => {
    const machine = boot({ALPHA, BETA});
    machine.openFile('DSK1.ALPHA');          // #1
    machine.openFile('DSK1.BETA');           // #2 (active)
    machine.combo('ctrl+1').run(30);

    runFind(machine, 'CAT');
    machine.combo('ctrl+.').run(40);         // stand on match #2

    // The original clobber path: a chord on a free slot carves it (the
    // prepare tail used to run tv.reset -> edb.find.init over the index).
    machine.combo('ctrl+3').run(60);
    assert.equal(slotNum(machine), 3, '^3 carves buffer #3');
    machine.combo('ctrl+1').run(40);         // back to ALPHA (#1)

    assert.deepEqual(srchState(machine).entries, [{row: 0, col: 6}, {row: 1, col: 7}],
                     'the carved slot must not wipe the waiting buffer\'s index');
    machine.combo('ctrl+.').run(40);         // wraps to match #1
    assertions.lineEquals(machine, 1, 'ALPHA CAT one');
    assert.equal(hitsLabel(machine).current, 1);
});

test('opening another file from DSK between search and return keeps navigation', () => {
    const machine = boot({ALPHA, BETA, GAMMA});
    machine.openFile('DSK1.ALPHA');          // #1
    machine.openFile('DSK1.BETA');           // #2 (active)
    machine.combo('ctrl+1').run(30);

    runFind(machine, 'CAT');
    machine.combo('ctrl+.').run(40);         // stand on match #2

    // The other original clobber path: the load flow shares the same
    // prepare tail as the carve above.
    machine.openFile('DSK1.GAMMA');          // #3 (active)
    assert.equal(slotNum(machine), 3);
    machine.combo('ctrl+1').run(40);         // back to ALPHA (#1)

    assert.deepEqual(srchState(machine).entries, [{row: 0, col: 6}, {row: 1, col: 7}],
                     'opening a file must not wipe the waiting buffer\'s index');
    machine.combo('ctrl+.').run(40);         // wraps to match #1
    assertions.lineEquals(machine, 1, 'ALPHA CAT one');
    assert.equal(srchState(machine).curmatch, 0);
    assert.equal(hitsLabel(machine).current, 1);
});

test('an edit in the searched buffer before leaving leaves the results usable', () => {
    const machine = boot({ALPHA, BETA});
    machine.openFile('DSK1.ALPHA');          // #1
    machine.openFile('DSK1.BETA');           // #2 (active)
    machine.combo('ctrl+1').run(30);

    runFind(machine, 'CAT');

    // Staleness semantics, consistent with the single-buffer behaviour: no
    // edit path invalidates srch state today, so the index rides the snapshot
    // as-is. A same-line edit (insert at the cursor, on match #1's line)
    // keeps every line number valid - navigation stays line-exact.
    machine.type('XYZ').run(20);
    machine.combo('ctrl+2').run(40);         // leave with a dirty row
    machine.combo('ctrl+1').run(40);         // and come back

    assert.equal(srchState(machine).matches, 2, 'the results survive the edit + round-trip');
    machine.combo('ctrl+.').run(40);         // first chord moves to match #2
    assertions.lineEquals(machine, 1, 'SECOND CAT two');
    assert.equal(hitsLabel(machine).current, 2);
});