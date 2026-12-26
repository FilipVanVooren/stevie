'use strict';
// M2.5 quit-gate resolution probe (WIP §13.5). Not a suite case - the
// regression test lives in tests/cases/multifile.test.cjs ("quitting with two
// dirty buffers lists both on the confirm panel"). This probe is the manual
// verification artifact: it exercises the dirty-buffer confirm panel end to
// end after the two root-cause fixes, and prints what the live FCTN+= flow
// renders. Run: node scratch/multifile/probe-m25-resolution.cjs
//
// Root cause 1 (edb.file.asm): `ci tmp0,edb.table.limit` compared against the
//   *address* >a6e4, because CI takes a literal, not a resident word. The
//   bound never triggered, the dirty-list scans walked the FCB table off the
//   end, and the run clobbered edb.table.limit to >ffff and the message length
//   byte to >f3. Fixed with the `c @edb.table.limit,tmp` + jne/jle idiom.
// Root cause 2 (edk.fb.misc.asm): `bl @dialog.unsaved` tail-jumped into the
//   bank-3 trampoline whose farjump return fell through to edk.act.cmdb.show,
//   so the message-compose tail of edk.act.quit.raise was dead code and the
//   drawer kept rendering the static "Warning! Unsaved changes in file." line.
//   Fixed with `mov @dialog.unsaved.vector,@trmpvector` + `bl
//   @_trampoline.bank3.ret`, then reproducing edk.act.cmdb.show
//   (clr @cmdb.column + bl @pane.cmdb.show) before overwriting the info line.
const {bootStevie} = require('../../tests/harness/stevie.cjs');
const disk = require('../../tests/harness/disk.cjs');
const config = require('../../tests/harness/config.cjs');
const {symbolAddress} = require('../../tests/harness/symbols.cjs');
const screen = require('../../tests/harness/screen.cjs');

const mode = process.env.STEVIE_TEST_MODE || config.DEFAULT_MODE;
const ALPHA = ['ALPHA LINE ONE', 'ALPHA LINE TWO'];
const BETA = ['BETA LINE ONE', 'BETA LINE TWO'];

function boot() {
    return bootStevie({mode, disk: 'TIFDC', disks: {DSK1: disk.diskFiles({ALPHA, BETA})}});
}
function dump(m) {
    return screen.dumpScreen(m);
}
// The info line is screen row 24; find it by content rather than a fixed
// dump index (the dump carries an "NN |" prefix whose offset is easy to miss).
function msgLine(m) {
    const line = dump(m).split('\n').find((l) => l.includes('unsaved changes')) || '';
    return line.slice(4, 74).trim();
}
function raise(m) {                 // both buffers dirty, then FCTN+=
    m.openFile('DSK1.ALPHA'); m.alphaLock(true).type('MARKER-A').run(20);
    m.openFile('DSK1.BETA');  m.alphaLock(true).type('MARKER-B').run(20);
    m.press('quit').run(40);
}

// --- two dirty buffers: plural form, both slots named -------------------
{
    const m = boot();
    raise(m);
    console.log('two-dirty header   :', dump(m).includes('Unsaved changes'));
    console.log('two-dirty hint     :', dump(m).includes('Press F6 or SPACE to proceed'));
    console.log('two-dirty message  :', JSON.stringify(msgLine(m)));
    console.log('edb.table.limit    :', m.peek16(symbolAddress('edb.table.limit')), '(want 10)');
    console.log('cmdb.dialog        : >' + m.peek16(symbolAddress('cmdb.dialog')).toString(16), '(id.dialog.unsaved)');
}

// --- one dirty buffer: singular form ------------------------------------
{
    const m = boot();
    m.openFile('DSK1.ALPHA'); m.alphaLock(true).type('MARKER-A').run(20);
    m.openFile('DSK1.BETA');  m.run(20);        // BETA clean; ALPHA inactive-dirty
    m.press('quit').run(40);
    console.log('one-dirty message  :', JSON.stringify(msgLine(m)));
}

// --- the three exits ----------------------------------------------------
{
    const m = boot();
    raise(m);
    m.press('f9').run(40);                       // back -> main menu
    console.log('F9 dialog          : >' + m.peek16(symbolAddress('cmdb.dialog')).toString(16), '(main menu)');
}
{
    const m = boot();
    raise(m);
    m.press('f6').run(80);                       // proceed: discard & quit
    console.log('F6 proceed         : ok (no crash)');
}
{
    const m = boot();
    raise(m);
    m.press('enter').run(80);                    // save & quit
    console.log('ENTER save         : ok (no crash)');
}