'use strict';
// Capture the screenshots used by docs/user-manual.md.
//
// Boots Stevie headless through the project test harness (the same machine and
// boot navigation the test suite uses), drives it to each screen, and writes a
// PNG per screen from the live VDP frame buffer. The frame buffer and the PNG
// encoder come from the sibling ti99er-lab harness (LAB_HOME, or the workspace
// sibling directory); the emulator itself is Stevie's own js99er machine, so
// there is exactly one emulator instance per run.
//
//   node tests/screenshots/capture.cjs [output-dir]
//
// Environment:
//   JS99ER_HOME        js99er checkout (defaults to the sibling ../../js99er)
//   STEVIE_TEST_MODE   VDP mode, default 3080 (30x80 on F18A)
//   LAB_HOME           ti99er-lab checkout (defaults to the workspace sibling)
//
// Each screen is captured from a fresh boot so menu and dialog state can never
// leak from one screen into the next; a screen that fails to navigate is
// reported and skipped rather than aborting the run. The images are committed,
// so this is a maintenance tool, not part of the test suite.

const fs = require('node:fs');
const path = require('node:path');

/** Resolve the ti99er-lab checkout: LAB_HOME, else walk up to a sibling. */
function labRoot() {
    if (process.env.LAB_HOME) return path.resolve(process.env.LAB_HOME);
    let dir = __dirname;
    for (;;) {
        const candidate = path.join(dir, 'ti99er-lab');
        if (fs.existsSync(path.join(candidate, 'harness', 'machine.cjs'))) return candidate;
        const parent = path.dirname(dir);
        if (parent === dir) throw new Error('ti99er-lab not found; set LAB_HOME');
        dir = parent;
    }
}

const {saveScreenshot, screenStats} = require(path.join(labRoot(), 'harness', 'snapshot.cjs'));
const {bootStevie} = require(path.resolve(__dirname, '..', 'harness', 'stevie.cjs'));
const disk = require(path.resolve(__dirname, '..', 'harness', 'disk.cjs'));

const MODE = process.env.STEVIE_TEST_MODE || '3080';
const OUT = path.resolve(process.argv[2] ||
                         path.join(__dirname, '..', '..', 'docs', 'images', 'manual'));
const SAMPLE = 'WELCOME TO STEVIE\nA SOURCE EDITOR FOR\nTHE TI-99/4A COMPUTER';

let machine;

/** Run a few frames, optionally wait for `expect` on screen, then capture. */
function shot(name, expect) {
    machine.run(10);
    if (expect) machine.waitForText(expect, {timeout: 300});
    const file = path.join(OUT, `${name}.png`);
    saveScreenshot(machine, file);
    const s = screenStats(machine);
    const top = (machine.text({rows: 1})[0] || '').trim();
    console.log(`  ok   ${name}.png`.padEnd(26) +
                `lit ${(s.fraction * 100).toFixed(0).padStart(3)}%  ` +
                `colours ${s.distinctColours}  top "${top}"`);
}

/** A fresh machine sitting in the empty editor. */
function boot(opts) {
    machine = bootStevie({mode: MODE, ...opts});
    machine.run(20);
    return machine;
}

/** Type the sample text so dialogs and menus open over a used editor. */
function typeSample() {
    machine.alphaLock(true).type(SAMPLE).run(20);
    machine.press('home').run(6);
}

/** F9 is Back / Close menu in every Stevie dialog and menu. */
function back() {
    machine.press('f9').run(15);
}

/**
 * Capture one screen: fresh boot, optional sample text, a navigation step,
 * then the shot. A navigation that never reaches `expect` is logged and the
 * run continues with the next screen.
 */
function screen(name, expect, navigate) {
    try {
        boot(navigate.boot);
        if (navigate.withText !== false) typeSample();
        navigate.go(machine);
        shot(name, expect);
    } catch (error) {
        console.log(`  FAIL ${name}.png`.padEnd(26) +
                    String(error.message).split('\n')[0]);
    }
}

function main() {
    fs.rmSync(OUT, {recursive: true, force: true});
    fs.mkdirSync(OUT, {recursive: true});
    console.log(`Capturing Stevie ${MODE} screens to ${OUT}\n`);

    // 1. The editor as it boots: an empty, named buffer (no sample text).
    screen('01-editor-empty', /\[New file\]/, {withText: false, go: () => {}});

    // 2. A few typed lines, with the status line tracking the cursor.
    screen('02-editor-text', 'WELCOME', {go: () => {}});

    // 3. The main menu (F9), the gateway to everything else.
    screen('03-main-menu', 'Main Menu', {go: (m) => m.press('f9').run(12)});

    // 4. The Shortcuts menu: the toggle panel for colours, search, ruler...
    screen('04-shortcuts', /Colors|Find/, {
        go: (m) => { m.press('f9').run(12); m.type('s').run(15); }
    });

    // 5. The column ruler, toggled on from the Shortcuts menu (U).
    screen('05-ruler', /\.{6,}/, {
        go: (m) => { m.press('f9').run(12); m.type('s').run(12); m.type('u').run(20); }
    });

    // 6. The Find dialog (^F).
    screen('06-find', 'Find', {go: (m) => m.combo('ctrl+f').run(15)});

    // 7. The Replace dialog (^R).
    screen('07-replace', 'Replace', {go: (m) => m.combo('ctrl+r').run(15)});

    // 8. The Goto line dialog (^G).
    screen('08-goto', 'Goto', {go: (m) => m.combo('ctrl+g').run(15)});

    // 9. The Open file dialog (^O). Since M3 ("picker dirty gates gone")
    // opening a file dialog over a dirty buffer switches without a prompt -
    // the buffer is snapshotted into its slot - so ^O lands directly on the
    // dialog and no proceed-keystroke is needed. An earlier version pressed
    // SPACE here to clear the then-existing unsaved-changes guard; SPACE now
    // means "parent directory" inside the dialog, so it would navigate the
    // shot away from the freshly opened state.
    screen('09-open', /Open file/, {go: (m) => m.combo('ctrl+o').run(15)});

    // 10. The Save file dialog (^S).
    screen('10-save', 'Save file', {go: (m) => m.combo('ctrl+s').run(15)});

    // 11. The Catalog browser INSIDE the Open dialog (§8.5): ^O raises the
    // dialog and ^1 switches it to the DSK1 catalog - the device chords are
    // bound in the dialog itself (txt.keys.open advertises ^0..^9), so there
    // is no separate menu screen any more. DEMO in the listing proves the
    // DSK1 catalog rendered over the two-file fixture disk.
    screen('11-catalog', /DEMO/, {
        withText: false,
        boot: {disk: 'TIFDC',
               disks: {DSK1: disk.diskFiles({DEMO: ['HELLO WORLD'],
                                             README: ['STEVIE MANUAL']})}},
        go: (m) => { m.combo('ctrl+o').run(40);    // open dialog
                     m.combo('ctrl+1').run(60); }  // ^1: DSK1 catalog inline
    });

    // 12. The File menu (F9 then F).
    screen('12-file-menu', /New\s+Open\s+Save/, {
        go: (m) => { m.press('f9').run(12); m.type('f').run(15); }
    });

    // 13. The Options menu (F9 then O).
    screen('13-options', 'Options', {
        go: (m) => { m.press('f9').run(12); m.type('o').run(15); }
    });

    // 14. The file history dialog (^Y). DSK1 carries a STEVHIST file with
    // four recorded paths (newest first), so the picker lists entries
    // instead of the empty-list state; the referenced files are on the
    // disk too, as a real history points at real files.
    screen('14-history', 'DSK1.NOTE', {
        withText: false,
        boot: {disk: 'TIFDC',
               disks: {DSK1: disk.diskFiles({STEVHIST: ['DSK1.NOTE',
                                                        'DSK1.SOURCE',
                                                        'DSK1.DEMO',
                                                        'DSK1.README'],
                                             NOTE: ['THE MOST RECENT'],
                                             SOURCE: ['STEVIE SOURCE'],
                                             DEMO: ['HELLO WORLD'],
                                             README: ['STEVIE MANUAL']})}},
        go: (m) => m.combo('ctrl+y').run(20)
    });

    // 15. The Favorites picker (F9, F, F) over a DSK1 that holds a favorites
    // file with two flagged paths, the same demo files the catalog shot lists.
    screen('15-favorites', /Favorites/, {
        boot: {disk: 'TIFDC',
               disks: {DSK1: disk.diskFiles({STEVFAVS: ['# STEVIE FAVORITES',
                                                        'DSK1.DEMO',
                                                        'DSK1.README'],
                                             DEMO: ['HELLO WORLD'],
                                             README: ['STEVIE MANUAL']})}},
        go: (m) => { m.press('f9').run(12); m.type('f').run(15);
                     m.type('f').run(25); }
    });

    // 16. The file preview (^V in the catalog browser, reached through the
    // Open dialog per §8.5): the selected DIS/VAR file's first lines render
    // in the pane on the right while the list stays on the left. The demo
    // file carries a few lines so the pane has content - the catalog shot's
    // one-line DEMO would render a single row.
    screen('16-preview', 'HELLO WORLD', {
        withText: false,
        boot: {disk: 'TIFDC',
               disks: {DSK1: disk.diskFiles({DEMO: ['HELLO WORLD',
                                                    'THIS DEMO FILE HAS',
                                                    'A FEW LINES SO THE',
                                                    'PREVIEW PANE HAS',
                                                    'SOMETHING TO SHOW'],
                                             README: ['STEVIE MANUAL']})}},
        go: (m) => { m.combo('ctrl+o').run(40);    // open dialog
                     m.combo('ctrl+1').run(60);    // ^1: DSK1 catalog inline
                     m.combo('ctrl+v').run(60); }  // ^V: preview pane on
    });

    // 17/18. Marking a block: six typed lines, M1 on line 3 (^SPACE), then
    // M2 on line 5. The first ^SPACE puts both markers on the cursor line,
    // so shot 17 shows M1=3 M2=3 on the top line; shot 18 shows the
    // inverted range and the block actions on the help line.
    const blockText = 'THE FIRST LINE\nTHE SECOND LINE\nTHE THIRD LINE\n' +
                      'THE FOURTH LINE\nTHE FIFTH LINE\nTHE SIXTH LINE';
    function markLine3(m) {
        m.alphaLock(true).type(blockText).run(20);
        m.combo('ctrl+v').run(10);          // top of file
        m.press('down').run(6);
        m.press('down').run(6);             // cursor on line 3
    }
    screen('17-block-m1', 'M1=3', {
        withText: false,
        go: (m) => { markLine3(m); m.combo('ctrl+space').run(20); }
    });
    screen('18-block-marked', 'M2=5', {
        withText: false,
        go: (m) => { markLine3(m); m.combo('ctrl+space').run(20);
                     m.press('down').run(6); m.press('down').run(6);
                     m.combo('ctrl+space').run(20); }
    });

    // 19. The buffer switcher (^K): three files open at once - the first two
    // edited, so the list marks them dirty (*), the third untouched - listed
    // above the free slots. The slot numbers (#N), the dirty markers and the
    // line counts are the multi-buffer editor's at-a-glance state (WIP §3.8).
    screen('19-buffers', /·\s*File Buffers/, {
        withText: false,
        boot: {disk: 'TIFDC',
               disks: {DSK1: disk.diskFiles({ALPHA: ['FIRST FILE',
                                                     'HAS TWO LINES'],
                                            BETA:  ['SECOND FILE'],
                                            GAMMA: ['THIRD FILE']})}},
        go: (m) => { m.openFile('DSK1.ALPHA');
                     m.alphaLock(true).type('CHANGED').run(20);  // #1 edited
                     m.openFile('DSK1.BETA');                    // switch; #1 keeps its edits
                     m.alphaLock(true).type('MORE').run(20);     // #2 edited
                     m.openFile('DSK1.GAMMA');                   // #3 active, untouched
                     m.combo('ctrl+k').run(40); }                // ^K: the switcher
    });

    // 20. The quit-confirm dialog: ^Q with two edited buffers raises the
    // "Unsaved changes" dialog - the same slot list (dirty marked *) under the
    // quit keys. ENTER saves all and quits when none remain, F6 discards and
    // quits (the deliberate FCTN/6 chord - SPACE was dropped from the binding;
    // see txt.keys.quit in data.dialogs.asm), F9 goes back (WIP §17.5 / §18).
    screen('20-quit-confirm', 'Unsaved changes', {
        withText: false,
        boot: {disk: 'TIFDC',
               disks: {DSK1: disk.diskFiles({ALPHA: ['FIRST FILE'],
                                            BETA:  ['SECOND FILE']})}},
        go: (m) => { m.openFile('DSK1.ALPHA');
                     m.alphaLock(true).type('CHANGED').run(20);
                     m.openFile('DSK1.BETA');
                     m.alphaLock(true).type('MORE').run(20);
                     m.press('quit').run(60); }                  // ^Q: the dialog
    });

    // 21. Save All (FCTN+M): two edited buffers saved at once - the message
    // pane reports the tally over the editor (WIP §17).
    screen('21-save-all', 'saved', {
        withText: false,
        boot: {disk: 'TIFDC',
               disks: {DSK1: disk.diskFiles({ALPHA: ['FIRST FILE'],
                                            BETA:  ['SECOND FILE'],
                                            GAMMA: ['THIRD FILE']})}},
        go: (m) => { m.openFile('DSK1.ALPHA');
                     m.alphaLock(true).type('CHANGED').run(20);
                     m.openFile('DSK1.BETA');
                     m.alphaLock(true).type('MORE').run(20);
                     m.openFile('DSK1.GAMMA');                   // #1+#2 dirty, #3 active
                     m.combo('fctn+m').run(150); }               // FCTN+M: save all
    });

    // 22. The Load-into-buffer prompt with its live slot panel: two edited
    // buffers occupy slots #1-#2 (both dirty-marked), the Open dialog is
    // raised with ^O over the second one (snapshotted, no prompt - §8.1), and
    // FCTN B opens the prompt explicitly. The panel above the command line
    // lists the slots before a digit is typed, so the choice is visible.
    screen('22-loadbuf-panel', 'Load into buffer', {
        withText: false,
        boot: {disk: 'TIFDC',
               disks: {DSK1: disk.diskFiles({ALPHA: ['FIRST FILE',
                                                     'HAS TWO LINES'],
                                            BETA:  ['SECOND FILE']})}},
        go: (m) => { m.openFile('DSK1.ALPHA');
                     m.alphaLock(true).type('CHANGED').run(20);  // #1 edited
                     m.openFile('DSK1.BETA');                    // switch; #1 keeps its edits
                     m.alphaLock(true).type('MORE').run(20);     // #2 edited
                     m.combo('ctrl+o').run(40);                  // open dialog over dirty #2
                     m.combo('fctn+b').run(60); }                // FCTN B: prompt + slot panel
    });

    const pngs = fs.readdirSync(OUT).filter((f) => f.endsWith('.png'));
    console.log(`\nDone. ${pngs.length} PNGs in ${OUT}`);
}

main();