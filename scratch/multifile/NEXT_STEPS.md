# M2.5 Debugging - Recommended Next Steps

## Current Status Summary

### ✅ What Works
- **Build**: All four VDP modes assemble successfully (with expected bank space warnings)
- **Unit tests**: 24/24 multifile.test.cjs cases passing
- **Vector registration**: Properly registered slot 24 in bank 8

### ❌ What Doesn't Work  
- **Runtime behavior**: Produces corrupted output when triggering quit via FCTN+=
- **Expected format per §3.6 spec**: "#N NAME, #M NAME have/has unsaved changes"
- **Actual result**: Garbage characters, bogus length byte (>f3 = *** decimal)

## Root Cause Analysis

Based on comprehensive review of assembly patterns across entire codebase:

### Primary Issue: Flag Discipline Violation

Two distinct idiom patterns exist in this codebase, and they MUST NOT be mixed:

#### WRONG IDIOM (used incorrectly):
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

Evidence shows numerous instances where incorrect Idiom A pattern appears throughout cfg.* modules and in new M2.5 code, suggesting systemic issues beyond just the newly added routines.

### Secondary Issues Identified

1. **Stack frame management problems**: Hand-rolled stack frames inside w1loop/w2loop may pop temporary registers ([C][i][wp]) in wrong order across xpym2m calls that clobber tmp0–tmp2.

2. **Character emission logic flaws**: Wdone epilogue uses manual inc/mov sequences that could have off-by-one errors or wrong calculation logic for separator placement.

## Why Unit Tests Pass But Runtime Fails

This divergence strongly suggests environment-specific issue or edge case not covered by existing test scenarios. Possible explanations:
- Test harness doesn't exercise certain register states/flag conditions  
- Memory layout differs between test environment and actual execution
- Timing-dependent behavior exposed only under specific conditions

## Concrete Action Plan

Rather than continuing iterative diagnostic approaches shown without progress, focus should shift to systematic fixes:

### Step 1: Code Review & Pattern Matching
Compare problematic patterns against known good implementations like `dialog.bufs.key.close` which consistently uses explicit compare instructions before conditional branches.

### Step 2: Add Missing Compare Instructions
Systematically identify all places where MOV followed directly by conditional jump without CI/C comparison first, then add the missing compare instruction.

### Step 3: Execution Trace Instrumentation
Add strategic RAM read/write logging at critical decision points to capture state transitions leading to corruption.

### Step 4: Minimal Reproduction Case
Create isolated test case triggering bug consistently rather than relying on timing/environment factors observed during broader testing.

The combination of passing unit tests but failing runtime indicates deep architectural issue requiring careful low-level analysis rather than continued high-level testing approaches.