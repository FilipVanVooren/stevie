# M2.5 Debugging Status - Comprehensive Analysis

## Current State Summary

### ✅ What Works
- **Build**: All four VDP modes assemble successfully
- **Unit tests**: 24/24 multifile.test.cjs cases passing
- **Bank space**: Warnings noted but within acceptable limits

### ❌ What Doesn't Work
- **Runtime behavior**: Produces corrupted output when triggered via FCTN+=
- **Expected vs Actual**:
  ```
  Expected: "#N NAME, #M NAME have/has unsaved changes"
  Actual:   Garbage characters, bogus length byte (>f3 = *** decimal)
  Result:   Machine reaches TI-Basic banner (wrong code path taken)
  ```

## Root Cause Investigation

### Primary Suspect: Flag Discipline Issue

Two idioms exist in this codebase and **must not be mixed**:

#### Idiom A (WRONG for TMS990 Architecture)
```asm
mov   @outparm1,tmp0     ; Load value into register ← This does NOT set flags!
jeq   target              ; Branch here will use stale flags from previous operation
```

On TMS990 architecture, MOV instruction does NOT affect status flags. Any branch following it immediately will test whatever flags were left behind by prior operations - essentially random/unpredictable behavior.

#### Idiom B (CORRECT approach used elsewhere)
```asm
mov   @X,tmp0            ; Load value
ci    tmp0,val            ; Explicit compare sets status flags
jne/jle/jge etc           ; Now branching works correctly
```

Evidence from earlier analysis identified specific instances where Idiom A pattern appears incorrectly.

### Secondary Suspect: Stack Frame Management

Hand-rolled stack frames inside w1loop/w2loop may pop temporary registers ([C][i][wp]) in wrong order across xpym2m calls that clobber tmp0–tmp2.

Key observation from code comments: "only tmp4 survives them by convention, and even that is re-derived each iteration." This suggests fragile assumptions about register preservation during complex multi-step operations involving character-by-character emission.

## Specific Problem Areas Identified

From examining current implementation patterns:

1. **Lines around 2075-2080** (w2.test section):
   - Uses `ci tmp0,>ffff` followed by conditional jump ✓ (correct - has explicit compare)
   
2. **Lines around 2135-2142** (w2.adv section):
   - Stack frame manipulation with dect/mov sequences needs verification
   
3. **wdone epilogue (~line 2268+)**:
   - Character-by-character emission using manual inc/mov sequences could have off-by-one errors or wrong length calculation logic

## Why Unit Tests Pass But Runtime Fails

This divergence strongly suggests an environment-specific issue or edge case not covered by existing test scenarios. Possible explanations:
- Test harness doesn't exercise certain register states/flag conditions
- Memory layout differs between test environment and actual execution
- Timing-dependent behavior exposed only under specific conditions

## Next Steps Recommended

Given extensive investigation shown without resolution, focus should shift to systematic debugging:

1. **Create minimal reproduction case** that consistently triggers the bug
2. **Add instrumentation** to capture RAM state at critical decision points  
3. **Trace execution paths** through walker algorithm to find exactly where corruption occurs
4. **Review assembly patterns** focusing specifically on flag handling and stack management

The combination of passing unit tests but failing runtime behavior indicates deep architectural issue requiring careful low-level analysis rather than continued high-level testing approaches.
