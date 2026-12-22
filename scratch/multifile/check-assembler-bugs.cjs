// Check for common assembly bugs in the current implementation
const fs = require('fs');

console.log('=== Checking for potential bugs ===\n');

// Read both files
const edbFile = fs.readFileSync('/Users/filipvv/github/ti994a/stevie/src/modules/edb.file.asm', 'utf8');
const fbMisc = fs.readFileSync('/Users/filipvv/github/ti994a/stevie/src/modules/edk.fb.misc.asm', 'utf8');

console.log("Checking edb.file.asm...");
let lines = edbFile.split('\n');
console.log(`Total lines: ${lines.length}`);

// Look for patterns that might indicate bugs
let issues = [];

// Check if there are any jeq/jne without preceding ci/c comparison
for (let i = 0; i < lines.length; i++) {
    const line = lines[i].trim();
    if ((line.startsWith('jeq ') || line.startsWith('jne ')) && i > 0) {
        // Look back for previous instruction
        let prevLine = '';
        for (let j = i - 1; j >= Math.max(0, i - 5); j--) {
            prevLine = lines[j].trim();
            if (prevLine && !prevLine.startsWith(';')) break;
        }
        
        // Check if previous relevant instruction was a mov or other flag-setting op
        if (prevLine.match(/^mov\s/) || prevLine.match(/^\w+\s+tmp\d/, )) {
            console.log(`Warning at line ${i + 1}: "${line}" follows non-comparing instruction "${prevLine}"`);
        }
    }
}

// Check for mismatched stack frame pushes/pops
let pushCount = (fbMisc.match(/\.pushregs\s+/g) || []).length;
let popCount = (fbMisc.match(/\.popregs\s*/g) || []).length;
console.log(`\nedk.fb.misc.asm: .pushregs count=${pushCount}, .popregs count=${popCount}`);

// Same for edb.file.asm
pushCount = (edbFile.match(/\.pushregs\s+/g) || []).length;
popCount = (edbFile.match(/\.popregs\s*/g) || []).length;
console.log(`edb.file.asm: .pushregs count=${pushCount}, .popregs count=${popCount}\n`);

console.log('Analysis complete.');
process.exit(0);
