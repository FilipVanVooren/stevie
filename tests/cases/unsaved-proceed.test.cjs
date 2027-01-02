'use strict';
//============================================================================
// unsaved-proceed.test.cjs — COMMIT-GRADE RED PIN (DRAFT staged in
// delegations/f6-regression/; copied to tests/cases/ at P2 grant window and
// committed LOCAL strictly BEFORE the fix commit — pins-first discipline,
// orchestrator seq-49 ruling 3).
//
// PURPOSE: deterministic seconds-class standalone regression pin for the
// F6/SPACE proceed-with-interrupted-action path (multifile.test.cjs:1417
// family), sized cheap enough to be habitual gate membership for any lane
// touching banks/stubs/registry/keymaps (the #192 coverage-admission lesson:
// an in-suite deterministic pin went unrun through adjudication — see
// delegations/f6-regression/ROOT-CAUSE-REPORT.md §10.6).
//
// VACUITY ARGUMENT (recorded per ruling): assertions mirror EXACTLY the
// surface of :1417 that has demonstrably gone red (×5 sentinel-tree
// observations, mode-independent) — screenLacks('Unsaved changes') +
// screenLacks('MARKER-A') after proceed. A precondition leg forces the
// dialog UP before proceeding, so a silently-dead raise chain fails loudly
// instead of passing empty assertions; a crash-banner scan leg pins the
// silent-failure discriminator (this defect class is banner-less by design —
// ROOT-CAUSE-REPORT §4). Nothing here can pass without the interrupted
// action observably running.
//
// RED DEMONSTRATION PROTOCOL (pre-fix): run against the reconciled dev-tip
// composite (e2f4ad60 artifact lineage; no rebuild needed); record image md5
// + ≥2 consecutive FAIL runs with residue signature; post-fix GREEN flips on
// rebuilt composites (md5-paired provenance cited in both commit messages).
//
// Idioms: house boot/TIFDC fixture + public-UI-only flows + settle envelopes
// copied verbatim from the :1417 timing family (esc 150 / 'f' 200 / 'n' 250 /
// key 250). White-box reads: NONE beyond screen text (pure black-box pin —
// deliberately immune to symbol-table drift).
//============================================================================

const test = require('node:test');
const assert = require('node:assert/strict');

const {bootStevie} = require('../harness/stevie.cjs');
const disk = require('../harness/disk.cjs');
const config = require('../harness/config.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;

/** Boot with DSK1 holding the given files (multifile.test.cjs idiom). */
function boot(files) {
    return bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles(files)}});
}

const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];

/** Drive a dirty buffer to the Unsaved-changes dialog via real UI chords
 *  (raiseUnsaved idiom, multifile.test.cjs composer-section helper). */
function raiseUnsaved(machine) {
    machine.press('esc').run(150);     // F9: main menu from editor focus
    machine.type('f').run(200);        // uc.f: File menu (plain char!)
    machine.type('n').run(250);        // uc.n: new-file -> dirty gate
}

const noBanner = (machine, tag) =>
    assert.ok(!/\*\*WP|CRASH|System Error/i.test(machine.text()),
              `${tag}: this defect class is banner-SILENT by mechanism; a banner means a different fault`);

test('proceed precondition: the dirty gate raises the Unsaved-changes dialog', () => {
    const machine = boot({ALPHA});
    machine.openFile('DSK1.ALPHA');
    machine.alphaLock(true).type('MARKER-A').run(30);
    raiseUnsaved(machine);
    assert.match(machine.text(), /Unsaved changes/,
        'precondition vacuity guard: dialog must be UP before any proceed assertion counts');
    noBanner(machine, 'precondition');
});

test('F6 on the unsaved-changes dialog proceeds with the interrupted new-file action', () => {
    const machine = boot({ALPHA});
    machine.openFile('DSK1.ALPHA');
    machine.alphaLock(true).type('MARKER-A').run(30);
    raiseUnsaved(machine);
    assert.match(machine.text(), /Unsaved changes/);

    machine.press('f6').run(250);                       // proceed (keymap: data.keymap.actions.asm:705-706)
    assert.ok(!/Unsaved changes/.test(machine.text()),
        'dialog must close once the interrupted action runs');
    assert.ok(!/MARKER-A/.test(machine.text()),
        'the new-file action must have replaced the dirty buffer view');
    noBanner(machine, 'F6-proceed');
});

test('SPACE on the unsaved-changes dialog shows the identical proceed binding', () => {
    const machine = boot({ALPHA});
    machine.openFile('DSK1.ALPHA');
    machine.alphaLock(true).type('MARKER-A').run(30);
    raiseUnsaved(machine);
    assert.match(machine.text(), /Unsaved changes/);

    machine.press('space').run(250);                    // same handler (data.keymap.actions.asm:708-709)
    assert.ok(!/Unsaved changes/.test(machine.text()), 'SPACE proceeds identically to F6');
    assert.ok(!/MARKER-A/.test(machine.text()), 'SPACE-run new-file replaces the view');
    noBanner(machine, 'SPACE-proceed');
});

test('F9/back out of the dialog leaves the edit intact (control leg, guards the fixture)', () => {
    const machine = boot({ALPHA});
    machine.openFile('DSK1.ALPHA');
    machine.alphaLock(true).type('MARKER-A').run(30);
    raiseUnsaved(machine);
    machine.press('esc').run(150);                      // back out
    assert.ok(!/Unsaved changes/.test(machine.text()), 'dialog dismissed');
    assert.match(machine.text(), /MARKER-A/, 'nothing discarded on back-out');
    noBanner(machine, 'F9-control');
});
