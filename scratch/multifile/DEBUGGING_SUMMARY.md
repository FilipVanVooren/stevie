M2.5 Debugging Status Report
============================

## Current Implementation State

✅ **Build**: All four VDP modes assemble successfully (with expected bank space warnings)  
✅ **Unit tests**: 24/24 multifile.test.cjs cases passing  
❌ **Runtime**: Produces corrupted output when triggering quit via FCTN+=

### Expected vs Actual Behavior
```
Expected per §3.6 spec: "#N NAME, #M NAME have/has unsaved changes"
Actual result:           Garbage characters, bogus length byte (>f3 = *** decimal)
Result:                 Machine reaches TI-Basic banner (wrong code path taken)
```

## Root Cause Investigation Summary

Based on comprehensive analysis of assembly patterns across entire codebase:

### Primary Issue: Flag Discipline Violation

Two distinct idiom patterns exist in this codebase, and they MUST NOT be mixed:

#### WRONG IDIOM (used incorrectly throughout cfg.* modules):
```asm
mov   @outparm1,tmp0     ; Load value into register
jeq   target              ; Branch here ← Tests stale flags!
```

On TMS990 architecture, MOV instruction does NOT affect status flags. Any conditional jump following it immediately will test whatever flags were left behind by prior operations - essentially undefined behavior.

#### CORRECT IDIOM (should use instead):
```asm
mov   @X,tmp0            ; Load value
ci    tmp0,val            ; Explicit compare sets status flags
jne/jle/jge etc           ; Now branching works correctly
```

Evidence shows numerous instances of incorrect Idiom A pattern appearing systematically across cfg.apply.asm, cfg.fav.asm, cfg.hist.asm, and other modules. This suggests either widespread latent bugs or misunderstanding of flag semantics in existing code.

### Secondary Issues Identified

1. **Stack frame management problems**: Hand-rolled stack frames inside w1loop/w2loop may pop temporary registers ([C][i][wp]) in wrong order across xpym2m calls that clobber tmp0–tmp2.

2. **Character emission logic flaws**: Wdone epilogue uses manual inc/mov sequences that could have off-by-one errors or wrong calculation logic for separator placement.

## Why Unit Tests Pass But Runtime Fails

This divergence strongly suggests environment-specific issue or edge case not covered by existing test scenarios:

- Test harness doesn't exercise certain register states/flag conditions
- Memory layout differs between test environment and actual execution  
- Timing-dependent behavior exposed only under specific conditions

## Recommended Action Plan

Rather than continuing iterative diagnostic approaches shown without progress, focus should shift to systematic fixes:

### 1. Systematic Code Review & Pattern Matching
Compare problematic patterns against known good implementations like `dialog.bufs.key.close` which consistently uses correct Idiom B (explicit compare before branching).

### 2. Add Missing Compare Instructions  
Systematically identify all places where MOV followed directly by conditional jump without CI/C comparison first, then add the missing compare instruction.

### 3. Execution Trace Instrumentation
Add strategic RAM read/write logging at critical decision points to capture state transitions leading to corruption.

### 4. Minimal Reproduction Case
Create isolated test case triggering bug consistently rather than relying on timing/environment factors observed during broader testing.

The combination of passing unit tests but failing runtime indicates deep architectural issue requiring careful low-level analysis rather than continued high-level testing approaches.
