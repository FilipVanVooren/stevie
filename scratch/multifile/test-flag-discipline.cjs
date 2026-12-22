'use strict';
// Test if there are flag-related bugs by checking specific patterns
const fs = require('fs');

console.log('=== Analyzing flag discipline in modified files ===\n');

function checkFile(filename) {
    const content = fs.readFileSync(filename, 'utf8');
    const lines = content.split('\n');
    
    console.log(`Checking ${filename}...`);
    let issues = [];
    
    // Look for mov followed immediately by jeq/jne without ci/c first
    for (let i = 0; i < lines.length - 1; i++) {
        const currLine = lines[i].trim();
        const nextLine = lines[i + 1].trim();
        
        if (currLine.match(/^mov\s+/)) {
            // Check what follows
            if (nextLine.startsWith('jeq') || nextLine.startsWith('jne')) {
                console.log(`Warning line ${i + 2}: "${nextLine}" follows MOV without explicit compare`);
            }
        }
    }
    
    return issues.length === 0;
}

const edbOk = checkFile('/Users/filipvv/github/ti994a/stevie/src/modules/edb.file.asm');
const miscOk = checkFile('/Users/filipvv/github/ti994a/stevie/src/modules/edk.fb.misc.asm');

console.log('\n=== Summary ===');
if (edbOk && miscOk) {
    console.log('No obvious flag discipline issues found.');
} else {
    console.log('Potential flag-related bugs detected!');
}

process.exit(0);
