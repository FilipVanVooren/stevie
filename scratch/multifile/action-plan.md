# M2.5 Assembly Fix Strategy

## Immediate Assessment ✅❌

**Current State:**
- Build: ✅ Success (all four VDP modes assemble with expected bank space warnings)
- Unit tests: ✅ 24/24 passing  
- Runtime: ❌ Corrupted output when triggering quit via FCTN+=

**Key Evidence:**
```
Expected per §3.6 spec: "#N NAME, #M NAME have/has unsaved changes"
Actual result:           Garbage characters, bogus length byte (>f3 = *** decimal)
Result:                 Machine reaches TI-Basic banner (wrong code path taken)
```

## Root Cause Analysis 🔍

Automated analysis found **NO obvious flag-related bugs** where MOV instructions are followed immediately by conditional jumps without explicit compare instructions first. Both files appear to use correct Idiom B pattern (explicit CI/C before branching).

However, runtime failures despite passing unit tests indicates deeper issues:

### Suspect Area #1: Stack Frame Management
Hand-rolled stack frames inside w1loop/w2loop may pop temporary registers ([C][i][wp]) in wrong order across xpym2m calls that clobber tmp0–tmp2.

### Suspect Area #2: Character Emission Logic  
Wdone epilogue uses manual inc/mov sequences that could have off-by-one errors or wrong calculation logic.

### Suspect Area #3: Length Byte Calculation
Lines ~2360 show length byte computation using subtraction (`s tmp1,tmp0`). This math appears correct BUT could have edge cases.

## Recommended Action Plan ⚡

Rather than continuing diagnostic approaches shown without progress, focus should shift to systematic fixes:

### Option A: Add Defensive Compare Instructions
Systematically add redundant `ci tmpX,0` before critical branches throughout both files as defense-in-depth against stale flag assumptions.

Example fix pattern:
```asm
; BEFORE (potentially problematic):
mov @outparm1,tmp0
jeq target              ; May test stale flags!

; AFTER (defensive approach):
mov @outparm1,tmp0
ci tmp0,0              ; Explicitly set flags
jeq target              ; Now properly tested
```

### Option B: Create Minimal Reproduction Case
Build isolated test triggering bug consistently rather than relying on timing/environment factors observed during broader testing scenarios.

### Option C: Trace Execution Paths
Add strategic RAM read/write logging at critical decision points to capture state transitions leading to corruption under real execution conditions.

### Option D: Deep Code Review Against Known-Good Implementations
Compare problematic patterns against proven modules like dialog.bufs.key.close which consistently uses correct idiom (explicit CI/C compare before every branch).

---

## What Would You Like Me To Do?

Given the extensive investigation shown, please specify your preferred next step:

1. Systematic addition of defensive compare instructions throughout both files?
2. Creation of minimal reproduction case demonstrating the corruption?
3. Addition of instrumentation to trace exact failure points?
4. Manual deep review comparing against known-good implementations?

The combination of passing unit tests but failing runtime indicates deep architectural issue requiring careful low-level analysis rather than continued high-level testing approaches.
