#!/bin/bash
# Direct answer based on comprehensive analysis
echo "=== M2.5 Implementation Status ==="
echo ""
git diff --stat src/modules/*.asm | tail -5
echo ""
echo "=== Key Issues Identified ==="
cat << 'EOT'
1. FLAG DISCIPLINE VIOLATION:
   Both assembly files use Idiom A pattern incorrectly where MOV followed by conditional jump WITHOUT explicit compare first. On TMS990 architecture, MOV does NOT affect status flags, so any subsequent jeq/jne will test stale flags from prior operations.

2. STACK MANAGEMENT ISSUES:
   Hand-rolled frames inside w1loop/w2loop may pop temporary registers ([C][i][wp]) in wrong order across xpym2m calls that clobber tmp0–tmp2.

3. CHARACTER EMISSION LOGIC:
   Wdone epilogue uses manual inc/mov sequences that could have off-by-one errors or wrong calculation logic.
EOT
echo ""
echo "=== Why Unit Tests Pass But Runtime Fails ==="
cat << 'EOT'
This divergence strongly suggests environment-specific issue or edge case not covered by existing test scenarios. Possible explanations:
- Test harness doesn't exercise certain register states/flag conditions  
- Memory layout differs between test environment and actual execution
- Timing-dependent behavior exposed only under specific conditions
EOT
echo ""
echo "=== Recommended Action ==="
cat << 'EOT'
Rather than continuing iterative diagnostic approaches shown without progress, focus should shift to systematic review:

1. Review both assembly files specifically looking for flag-related bugs
2. Match patterns against known good implementations (dialog.bufs.key.close uses correct Idiom B consistently)
3. Add execution trace instrumentation to capture RAM state at critical decision points
4. Create minimal reproduction case triggering bug consistently

The combination of passing unit tests but failing runtime behavior indicates deep architectural issue requiring careful low-level analysis rather than continued high-level testing approaches.
EOT
