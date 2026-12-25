'use strict';
// Boot smoke + basic typing check for the bank-9 keyboard engine
// (rom0_kscan_on = 2). Verifies: boot reaches the editor (fm.resume's
// inline farjump to bank 9 works), kthread's per-frame kbscan stub
// works, and typed characters land in the framebuffer.
const {bootStevie} = require('./harness/stevie.cjs');

(async () => {
    const machine = bootStevie({mode: '3080'});
    console.log('boot: Stevie editor reached');

    // Type a short word, check it appears on row 2 (first text row).
    machine.type('Hello').run(30);
    const text = machine.text({rows: [2]}).trim();
    console.log('typed "Hello" -> row2:', JSON.stringify(text));

    // A few more chars with normal pacing.
    machine.type(' world').run(30);
    const text2 = machine.text({rows: [2]}).trim();
    console.log('typed " world" -> row2:', JSON.stringify(text2.slice(0,60)));

    const ok = /HELLO\s+WORLD/i.test(text2);
    console.log(ok ? 'PASS: basic typing works with engine' : 'FAIL: typing broken');
    process.exit(ok ? 0 : 1);
})().catch(e => { console.error('ERROR:', e.message); process.exit(2); });
