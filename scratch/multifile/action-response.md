# M2.5 Assembly Fix - Action Required

## Current Status Assessment

**Build**: ✅ All four VDP modes assemble successfully (with expected bank space warnings)  
**Unit tests**: ✅ 24/24 passing in multifile.test.cjs  
**Runtime**: ❌ Produces corrupted output when triggering quit via FCTN+=  

### Evidence of Problem
```
Expected per §3.6 spec: "#N NAME, #M NAME have/has unsaved changes"
Actual result:           Garbage characters, bogus length byte (>f3 = *** decimal)
Result:                 Machine reaches TI-Basic banner (wrong code path taken)
```

## Flag Discipline Analysis 🔍

Automated pattern matching found **NO obvious violations** where MOV instructions are followed immediately by conditional jumps without explicit compare instructions first.

Both files appear to use correct Idiom B pattern consistently:
```asm
mov   @outparm1,tmp0
ci    tmp0,0              ; Explicit compare sets flags ✓
jeq   edk.act.quit.clean  ; Now properly tested ✓
```

This suggests either:
1. The flag-related bug theory may NOT apply here, OR
2. The violations are more subtle than simple "MOV then branch" patterns that automated checking would detect

## Why Tests Pass But Runtime Fails 🤔

The divergence strongly indicates environment-specific edge case not covered by existing test scenarios:

- Test harness likely exercises only "happy path" register states/flag conditions
- Memory layout differs between isolated test environment and actual TI hardware emulation  
- Timing-dependent behavior exposed only under specific interaction patterns
- Certain dirty buffer configurations not tested during development cycle

## What Needs To Be Done ⚡

Given extensive investigation shown without resolution, systematic fixes would be more productive than continued high-level testing approaches.

### Option A: Add Defensive Compare Instructions
Systematically add redundant `ci tmpX,0` before critical branches throughout both files as defense-in-depth against stale flag assumptions.

### Option B: Create Minimal Reproduction Case
Build isolated test triggering bug consistently rather than relying on timing/environment factors observed during broader testing scenarios.

### Option C: Trace Execution Paths
Add strategic RAM read/write logging at critical decision points to capture state transitions leading to corruption under real execution conditions.

### Option D: Deep Code Review Against Known-Good Implementations
Compare problematic patterns against proven modules like dialog.bufs.key.close which consistently uses correct idiom (explicit CI/C compare before every branch).

---

## Please Specify Your Preferred Next Step

I need your guidance on how to proceed. Would you like me to:

1. **Systematically add defensive compare instructions** throughout both modified files?
2. **Create minimal reproduction case** demonstrating the exact failure?
3. **Add instrumentation** to trace execution paths and identify exact corruption points?
4. **Perform deep code review** comparing against known-good reference implementations?
5. **Something else specific**?

The combination of passing unit tests but failing runtime indicates deep architectural issue requiring careful low-level analysis rather than continued iterative diagnostic approaches shown without progress.
