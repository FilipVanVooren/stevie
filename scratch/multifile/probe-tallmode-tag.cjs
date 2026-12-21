'use strict';
// Why do the M2.1 tag tests fail in the tall modes (4880/6080) but pass in
// 2480/3080? Dump the first rows of the name table in each mode and locate
// the filename, the tag and the line-count field.
const H = '/Users/filipvv/github/ti994a/stevie/tests/harness';
const {createMachine} = require(H + '/machine.cjs');
const config = require(H + '/config.cjs');

function dump(mode) {
    const info = config.modeInfo(mode);
    const machine = createMachine({mode, boot: false});
    machine.loadCartridge(info.image);
    // run the boot frames until the editor is up
    for (let i = 0; i < 400; i++) machine.run(1);
    const rows = machine.screen();
    console.log(`== ${mode} (${info.vdp}, ${info.rows} rows): ${rows.length} rows read back`);
    for (let r = 0; r < Math.min(4, rows.length); r++) {
        console.log(`  [${r}] ${JSON.stringify((rows[r] || '').trimEnd())}`);
    }
    // search every row for the tag pattern
    for (let r = 0; r < rows.length; r++) {
        const m = /\(#\d+\)/.exec(rows[r] || '');
        if (m) { console.log(`  tag on row ${r}: ${JSON.stringify(m[0])}`); }
    }
    process.stdout.write('');
}

try {
    for (const mode of ['3080', '4880']) dump(mode);
} catch (e) { console.log('PROBE ERROR: ' + (e && e.stack || e)); }
process.exit(0);
