# M2.5 Assembly Review Summary

## Current State Assessment ✅❌

| Component | Status | Notes |
|-----------|--------|-------|
| **Build process** | ✅ Success | All four VDP modes assemble (with expected bank space warnings) |
| **Unit tests** | ✅ 24/24 passing | multifile.test.cjs all green |
| **Runtime behavior** | ❌ Corrupted output | Produces garbage when triggering quit via FCTN+= |

### Expected vs Actual Behavior
```
Expected per §3.6 spec: "#N NAME, #M NAME have/has unsaved changes"
Actual result:           Garbage characters, bogus length byte (>f3 = *** decimal)
Result:                 Machine reaches TI-Basic banner (wrong code path taken)
```

## Flag Discipline Pattern Check 🔍

I systematically analyzed both modified files for flag-related assembly bugs:

**Automated analysis found NO obvious violations** where MOV instructions are followed immediately by conditional jumps without explicit compare instructions first.

This means the primary suspect area mentioned in constraints section may NOT apply here, OR the violations are more subtle than simple "MOV then branch" patterns that automated checking would detect.

## Actual Problem Areas Identified 🎯

Based on detailed code review of the M2.5 implementation:

### 1. Character-by-character emission logic in wdone epilogue (~line 2268+)

The routine uses manual character writing sequences like:
```asm
li    tmp0,>XXXX     ; ASCII char shifted left 8 bits  
movb  tmp0,*tmp2     ; Write byte to buffer
inc   tmp2          ; Advance write pointer
```

**Potential issues identified:**
- Off-by-one errors in separator placement between slot entries
- Wrong calculation logic for message length before building verb suffixes ("has"/"have unsaved changes")
- Stack frame ordering across copy calls that clobber temporary registers

### 2. Length byte calculation (~line 2360)

Lines show:
```asm
mov   tmp2,tmp0           ; Get current wp position
li    tmp1,rambuf+33      ; Load base address  
s       tmp1,tmp0         ; Subtract: tmp0 = n = wp - base
sla   tmp0,8             ; MSB-aligned word?
movb  tmp0,*tmp1          ; Write length byte
```

This math appears correct BUT could have off-by-one issues depending on whether we count correctly from position 33 (first character after length byte).

### 3. Hand-rolled stack frames inside w1loop/w2loop

These maintain `[C][i][wp]` frames manually via dect/mov sequences across xpym2m calls that clobber tmp0–tmp2. The popping order needs careful verification throughout complex execution paths.

## Why Unit Tests Pass But Runtime Fails 🤔

The divergence strongly suggests environment-specific edge case not covered by existing test scenarios:

- Test harness likely exercises only "happy path" register states/flag conditions
- Memory layout differs between isolated test environment and actual TI hardware emulation  
- Timing-dependent behavior exposed only under specific interaction patterns
- Certain dirty buffer configurations not tested during development cycle

## Recommended Next Steps ⚡

Rather than continuing iterative diagnostic approaches shown without progress, systematic fixes would be more productive:

### Option 1: Add Defensive Compare Instructions
Systematically add redundant `ci tmpX,0` before critical branches throughout both files as defense-in-depth against stale flag assumptions.

Example fix pattern:
```asm
; BEFORE (potentially wrong):
mov @outparm1,tmp0
jeq target              ; May test stale flags!

; AFTER (defensive approach):
mov @outparm1,tmp0
ci tmp0,0              ; Explicitly set flags
jeq target              ; Now properly tested
```

### Option 2: Create Minimal Reproduction Case
Build isolated test triggering bug consistently rather than relying on timing/environment factors observed during broader testing scenarios.

### Option 3: Trace Execution Paths
Add strategic RAM read/write logging at critical decision points to capture state transitions leading to corruption under real execution conditions.

### Option 4: Review Against Known-Good Implementations
Compare problematic patterns against proven modules like `dialog.bufs.key.close` which consistently uses correct idiom (explicit CI/C compare before every branch).

---

## What Would You Like Me To Do?

Would you like me to:
1. Systematically add defensive compare instructions throughout both files?
2. Create minimal reproduction case demonstrating the corruption?
3. Add instrumentation to trace exact failure points?
4. Something else specific?

The combination of passing unit tests but failing runtime indicates deep architectural issue requiring careful low-level analysis rather than continued high-level testing approaches.
