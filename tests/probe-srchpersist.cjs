'use strict';
// White-box probe for the search-persist investigation (fix-srch-persist).
// Not part of the suite: prints raw state around a buffer round-trip so the
// clobber window can be pinned before writing assertions.

const {bootStevie} = require('./harness/stevie.cjs');
const disk = require('./harness/disk.cjs');
const config = require('./harness/config.cjs');
const {symbolAddress} = require('./harness/symbols.cjs');

const mode = process.argv[2] || config.DEFAULT_MODE;

function addr(name) {
    const a = symbolAddress(name);
    if (a === null) throw new Error(`${name} not in build/list`);
    return a;
}

async function run() {
    const machine = bootStevie({mode, disk: 'TIFDC',
        disks: {DSK1: disk.diskFiles({ALPHA: ['ALPHA CAT one', 'SECOND CAT two'],
                                      BETA: ['BETA DOG dog', 'ANOTHER DOG line'],
                                      GAMMA: ['GAMMA pig', 'another pig line']})}});

    const SRCH = {
        matches: addr('edb.srch.matches'),
        curmatch: addr('edb.srch.curmatch'),
        offset: addr('edb.srch.offset'),
        rowptr: addr('edb.srch.row.ptr'),
        colptr: addr('edb.srch.col.ptr')
    };
    const rtop = addr('edb.srch.idx.rtop');
    const ctop = addr('edb.srch.idx.ctop');
    console.log(`addresses: matches=>${SRCH.matches.toString(16)} curmatch=>${SRCH.curmatch.toString(16)} ` +
                `offset=>${SRCH.offset.toString(16)} rowptr=>${SRCH.rowptr.toString(16)} ` +
                `colptr=>${SRCH.colptr.toString(16)} rtop=>${rtop.toString(16)} ctop=>${ctop.toString(16)}`);

    function dump(tag) {
        const m = machine.peek16(SRCH.matches);
        const cm = machine.peek16(SRCH.curmatch);
        const rows = [];
        const cols = [];
        for (let i = 0; i < Math.min(m, 8); i++) {
            rows.push(machine.peek16(rtop + 2 * i));
            cols.push(machine.peek8(ctop + i) !== undefined ? machine.peek8(ctop + i) : -1);
        }
        console.log(`${tag}: matches=${m} curmatch=${cm} offset=${machine.peek16(SRCH.offset)} ` +
                    `rowptr=${machine.peek16(SRCH.rowptr)} colptr=${machine.peek16(SRCH.colptr)}`);
        console.log(`   rows=[${rows.join(',')}] cols=[${cols.join(',')}] slotNum=${machine.peek16(addr('edb.slot.num'))}`);
        console.log(`   screen top3: ${JSON.stringify(machine.text().split('\n').slice(0, 3))}`);
    }

    machine.openFile('DSK1.ALPHA');   // #1
    machine.openFile('DSK1.BETA');    // #2 (active)
    machine.combo('ctrl+1').run(30);  // back to ALPHA (#1)
    dump('after jump to ALPHA');

    machine.combo('ctrl+f').run(30);
    machine.waitForText(/Enter search string/, {timeout: 200});
    machine.type('CAT').press('enter').run(90);
    machine.run(30);
    dump('after search CAT');

    machine.combo('ctrl+.').run(40);  // advance to match #2 before leaving
    dump('at match 2 pre-switch');

    machine.combo('ctrl+2').run(40);  // to BETA (#2)
    dump('on BETA');
    machine.type('EDITED IN B').run(20);   // edit buffer B while away
    machine.combo('ctrl+1').run(40);  // back to ALPHA (#1)
    dump('back on ALPHA (after edit-in-B)');

    machine.combo('ctrl+.').run(40);  // next match
    dump('after ^. (post edit-in-B)');

    machine.combo('ctrl+,').run(40);  // previous match
    dump('after ^,');

    // ---- variant: free-slot chord (carve path) between search and return ----
    machine.combo('ctrl+3').run(60);  // carve a New file in slot #3
    dump('on carved slot #3');
    machine.combo('ctrl+1').run(40);  // back to ALPHA (#1)
    dump('back on ALPHA after carve');
    machine.combo('ctrl+.').run(40);
    dump('after ^. post-carve');

    // ---- variant: open a THIRD file from DSK after the search ----
    machine.openFile('DSK1.GAMMA');
    dump('after openFile GAMMA (load path)');
    machine.combo('ctrl+1').run(40);  // back to ALPHA
    dump('back on ALPHA after GAMMA open');
    machine.combo('ctrl+.').run(40);
    dump('after ^. again');

    process.exit(0);
}
run().catch((e) => { console.error(e); process.exit(1); });