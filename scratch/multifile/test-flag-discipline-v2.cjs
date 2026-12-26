// Check for flag-related bugs more thoroughly
const fs = require('fs');

console.log('=== Checking for flag-related bugs ===\n');

function checkForFlagBugs(filename, baseName) {
    const content = fs.readFileSync(filename, 'utf8');
    const lines = content.split('\n');
    
    console.log(`\n--- ${baseName} ---`);
    
    // Look for mov -> jeq/jne without ci/c comparison first
    let issues = [];
    
    for (let i = 0; i < Math.min(lines.length - 1, 50); i++) {
        const line = lines[i].trim();
        
        if (line.match(/^mov\s+/)) {
            // Check next few non-comment lines for conditional jumps
            let foundJumpAfter = false;
            for (let j = i + 1; j < Math.min(i + 5, lines.length); j++) {
                const nextLine = lines[j].trim();
                
                // Skip comments and empty lines
                if (!nextLine || nextLine.startsWith(';')) continue;
                
                if (nextLine.startsWith('jeq') || nextLine.startsWith('jne')) {
                    foundJumpAfter = true;
                    
                    // Was there an explicit compare?
                    let hasExplicitCompare = false;
                    for (let k = i + 1; k < j; k++) {
                        const between = lines[k].trim();
                        if (between.match(/^\s*(ci|c)\s+tmp\d/)) {
                            hasExplicitCompare = true;
                            break;
                        }
                    }
                    
                    if (!hasExplicitCompare) {
                        issues.push({
                            lineNum: i + 1,
                            warning: `"${line}" followed by "${nextLine}" without explicit CI/C compare`,
                            suggestion: `Add "ci ${getRegisterFromMove(line)},0" before the jump`
                        });
                    }
                }
                break;
            }
        }
    }
    
    return issues;
}

function getRegisterFromMove(line) {
    const match = line.match(/mov\s+(.+?),(\w+)/);
    if (match) return match[2];
    return null;
}

const edbIssues = checkForFlagBugs('/Users/filipvv/github/ti994a/stevie/src/modules/edb.file.asm', 'edb.file.asm');
const miscIssues = checkForFlagBugs('/Users/filipvv/github/ti994a/stevie/src/modules/edk.fb.misc.asm', 'edk.fb.misc.asm');

if (edbIssues.length > 0 || miscIssues.length > 0) {
    console.log('\n=== Potential flag discipline issues found ===');
    
    [...edbIssues, ...miscIssues].forEach(issue => {
        console.log(`${issue.lineNum}: ${issue.warning}`);
        console.log(`   Suggestion: ${issue.suggestion}\n`);
    });
} else {
    console.log('\nNo obvious flag-related bugs detected.');
}

process.exit(0);
