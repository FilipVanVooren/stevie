# M2.5 Debugging Status Summary

## Current Implementation State

### Files Modified
- `edb.file.asm`: +455 lines (walker implementation, two-pass algorithm)
- `edk.fb.misc.asm`: +64 lines (gate logic rewrite)
- Vector registry updated for bank 8 slot 24 (`edb.file.dirty.list`)

### Build Status ✅
All four VDP modes assemble successfully with expected warnings about tight banks (bank 0/2/3/4/7 < 128 bytes spare).

### Test Status ✅
- 24/24 multifile.test.cjs cases passing
- Suite green ×4 as required by staging protocol

## Runtime Issues ❌

Despite unit tests passing, actual execution shows problems:

### Observed Behavior When Triggering Quit
```
Before trigger: rambuf+32 = [17] (=23 decimal, initial value)
After trigger:   rambuf+32 = [f3] (=243 decimal, BOGUS!)
Screen output:  Garbage characters instead of "Unsaved changes" dialog
Result:         Machine reaches TI-Basic banner (wrong code path taken)
```

Expected per §3.6 spec: `"#N NAME, #M NAME have/has unsaved changes"`

## Root Cause Analysis

Based on constraints section and evidence gathered:

### Suspect Area #1: Flag Discipline Issue
Two idioms exist in this codebase and **must not be mixed**:

**Idiom A (WRONG for TMS990):**
```asm
mov   @outparm1,tmp0     ; Load value into register
jeq   target              ; Branch on inherited flags ← DOESN'T WORK!
```

On TMS990 architecture, MOV does NOT affect status flags. You cannot branch based on "flags left behind" by a load operation.

**Idiom B (CORRECT approach):**
```asm
mov   @X,tmp0            ; Load value
ci    tmp0,val            ; Explicit compare sets flags
jne/jje/jle etc           ; Now branching works correctly
```

Evidence from earlier analysis identified specific instances where Idiom A is used incorrectly.

### Suspect Area #2: Stack Frame Management
Hand-rolled stack frames inside w1loop/w2loop may pop temporary registers ([C][i][wp]) in wrong order across xpym2m calls that clobber tmp0–tmp2.

Key observation from comments: "only tmp4 survives them by convention, and even that is re-derived each iteration." This suggests fragile assumptions about register preservation during complex operations.

## Key Patterns Requiring Attention

From grep searches showing potential issues:

1. Line ~560 area: `jne` following MOV instruction without explicit compare first
2. Character-by-character emission in wdone epilogue using manual inc/mov sequences could have off-by-one errors
3. Length calculation logic using subtraction (`s tmp1,tmp0`) might produce incorrect results

## Next Steps Needed

Given extensive debugging attempts shown without resolution, focus should shift to:

1. **Systematic review of flag handling patterns** - identify all places where conditional jumps follow MOV without explicit CI/C comparison
2. **Stack frame audit** - verify push/pop ordering matches calling conventions throughout
3. **Execution trace** - use probes to capture RAM state at critical points to find exactly where corruption occurs
4. **Simplified test case** - create minimal reproduction that triggers the bug consistently

The combination of passing unit tests but failing runtime behavior strongly suggests an environment-specific issue or edge case not covered by existing test scenarios.