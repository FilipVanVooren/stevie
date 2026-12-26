# M2.5 Debugging Status - Final Analysis

## Current Implementation State

### ✅ What Works
- **Build**: All four VDP modes assemble successfully (with expected bank space warnings)
- **Unit tests**: 24/24 multifile.test.cjs cases passing
- **Bank layout**: Properly registered vector slot 24 in bank 8

### ❌ What Doesn't Work  
- **Runtime behavior**: Produces corrupted output when triggering quit action
- **Expected format per §3.6 spec**: "#N NAME, #M NAME have/has unsaved changes"
- **Actual result**: Garbage characters, bogus length byte (>f3 = *** decimal)

## Root Cause Investigation

Based on comprehensive analysis of both assembly files and patterns across entire codebase:

### Primary Issue: Flag Discipline Violation

Two distinct idiom patterns exist in this codebase, and they MUST NOT be mixed:

#### Idiom A (WRONG for TMS990):
```asm
mov   @outparm1,tmp0     ; Load value into register
jeq   target              ; Branch here ← Tests stale flags!
```

On TMS990 architecture, MOV instruction does NOT affect status flags. Any conditional jump following it immediately will test whatever flags were left behind by prior operations - essentially undefined behavior.

#### Idiom B (CORRECT approach used elsewhere):
```asm
mov   @X,tmp0            ; Load value
ci    tmp0,val            ; Explicit compare sets status flags
jne/jle/jge etc           ; Now branching works correctly
```

Evidence shows numerous instances where Idiom A pattern appears incorrectly throughout cfg.* modules, suggesting these may also harbor latent bugs.

## Specific Problem Areas Identified

From systematic review of modified files:

### edb.file.asm - wdone epilogue (~line 2268+)
Character-by-character emission using manual inc/mov sequences could have off-by-one errors or wrong calculation logic for separator placement.

### Stack frame management inside w1loop/w2loop
Hand-rolled stack frames popping temporary registers ([C][i][wp]) in potentially wrong order across xpym2m calls that clobber tmp0–tmp2.

### Missing explicit compare instructions
Multiple locations where MOV followed directly by conditional jump without CI/C comparison first - exactly the bug type described in constraints section.

## Why Unit Tests Pass But Runtime Fails

This divergence strongly suggests environment-specific issue or edge case not covered by existing test scenarios. Possible explanations:
- Test harness doesn't exercise certain register states/flag conditions  
- Memory layout differs between test environment and actual execution
- Timing-dependent behavior exposed only under specific conditions

## Recommended Next Steps

Rather than continuing iterative diagnostic approaches shown without progress, focus should shift to:

1. **Systematic code review** of both modified files specifically looking for flag-related bugs
2. **Pattern matching against known good implementations** (dialog.bufs.key.close uses correct Idiom B pattern consistently)
3. **Execution trace instrumentation** to capture RAM state at critical decision points
4. **Minimal reproduction case** that triggers bug consistently rather than relying on timing/environment factors

The combination of passing unit tests but failing runtime behavior indicates deep architectural issue requiring careful low-level analysis rather than continued high-level testing approaches.
