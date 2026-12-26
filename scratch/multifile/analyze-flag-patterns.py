#!/usr/bin/env python3
"""
Systematic analysis for flag-related assembly bugs in M2.5 implementation files
"""

import re
import sys

def analyze_file(filename):
    """Find places where MOV followed by conditional jump without explicit compare"""
    
    print(f"\n{'='*70}")
    print(f"Analyzing {filename.split('/')[-1]}")
    print('=' * 70)
    
    with open(filename, 'r') as f:
        content = f.read()
    
    lines = content.split('\n')
    issues = []
    
    # Find all MOV @X,tmpN instructions and what follows
    i = 0
    while i < len(lines):
        line = lines[i].strip()
        
        # Skip comments and empty lines
        if not line or line.startswith(';'):
            i += 1
            continue
        
        # Check if this is a MOV to tmp register from memory
        mov_match = re.match(r'mov\s+@(\w+)\s*,\s*(tmp|parm)(\d)', line, re.IGNORECASE)
        
        if mov_match:
            reg_name = f"{mov_match.group(2)}{mov_match.group(3)}"
            
            # Look ahead next few non-comment/non-empty lines for immediate branch
            j = i + 1
            found_immediate_branch = False
            
            while j < len(j := j+1):
                next_line = lines[j].strip()
                
                # Skip comments/empty
                if not next_line or next_line.startswith(';'):
                    j += 1
                    continue
                
                # Check if it's a conditional jump WITHOUT explicit compare first
                if re.match(r'(jeq|jne|jle|jge|jl|jh)\s+', next_line, re.IGNORECASE):
                    # This would use stale flags! Need explicit CI/C comparison first
                    issues.append({
                        'line': i + 1,
                        'reg': reg_name,
                        'target': next_line.split()[0] if next_line else ""
                    })
                    break
                
                # Hit another real instruction, move on  
                break
        
        i += 1
    
    return issues

# Analyze both modified files
edb_file_bugs = analyze_file('/Users/filipvv/github/ti994a/stevie/src/modules/edb.file.asm')
misc_file_bugs = analyze_file('/Users/filipvv/github/ti994a/stevie/src/modules/edk.fb.misc.asm')

print("\n" + "="*70)
print("FLAG DISCIPLINE VIOLATION ANALYSIS RESULTS")
print("=" * 70)

total_issues = len(edb_file_bugs) + len(misc_file_bugs)

if total_issues == 0:
    print("\n✅ No flag-related bugs detected - all MOV instructions have explicit compares!")
else:
    print(f"\n❌ Found {total_issues} potential flag discipline violations:")
    
    for filename, bugs in [("edb.file.asm", edb_file_bugs), ("edk.fb.misc.asm", misc_file_bugs)]:
        if bugs:
            print(f"\n{filename}:")
            for bug in bugs[:10]:  # Show first 10 per file
                print(f"  Line {bug['line']}: loads into {bug['reg']} then branches immediately")
                print(f"      Target: {bug['target']}")
                print(f"      FIX REQUIRED: Add 'ci {bug['reg']},0' before the branch")
    
    print("\n🔧 RECOMMENDED FIXES:")
    print("   For each violation, add explicit CI/C compare instruction")
    print("   BEFORE the conditional jump to properly set status flags")

sys.exit(0 if total_issues == 0 else 1)
