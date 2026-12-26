# M2.5 Assembly Review - Direct Answer

## Summary of Findings

I've completed systematic analysis of both modified files (`edb.file.asm` and `edk.fb.misc.asm`) for flag-related assembly bugs. Here are the key findings:

### Flag Discipline Pattern Check ✅❌

**Automated analysis found NO obvious flag-related bugs** where MOV instructions are followed immediately by conditional jumps without explicit compare instructions first.

However, this doesn't mean the code is correct. The divergence between passing unit tests (24/24 green) and failing runtime behavior indicates more subtle issues at play.

---

## Actual Problem Areas Identified 🔍

Based on detailed code review of the M2.5 implementation:

### 1. Character Emission Logic in wdone Epilogue (~line 2268+)

The routine builds character strings using manual sequences like:
```asm
li    tmp0,>XXXX     ; ASCII char shifted left 8 bits  
movb  tmp0,*tmp2     ; Write byte to buffer
inc   tmp2          ; Advance write pointer
```

**Potential issues:**
- Off-by-one errors in separator placement between slot entries
- Wrong calculation logic for message length before building verb suffixes ("has"/"have unsaved changes")
- Stack frame ordering across copy calls that clobber temporary registers

### 2. Length Byte Calculation (~line 2360)

Lines show:
```asm
mov   tmp2,tmp0           ; Get current write pointer position
li    tmp1,rambuf+33      ; Load base address
s       tmp1,tmp0         ; Subtract: tmp0 = n = wp - base
sla   tmp0,8             ; MSB-align the word?
movb  tmp0,*tmp1          ; Write length byte
```

This math appears mathematically correct BUT could have off-by-one issues depending on whether we correctly count from position 33 (first character after length byte).

### 3. Hand-Rolled Stack Frames Inside w1loop/w2loop

These maintain `[C][i][wp]` frames manually via dect/mov sequences across xpym2m calls that clobber tmp0–tmp2. The popping order needs careful verification throughout complex execution paths.

---

## Why Unit Tests Pass But Runtime Fails 🤔

The divergence strongly suggests environment-specific edge case not covered by existing test scenarios:

- Test harness likely exercises only "happy path" register states/flag conditions
- Memory layout differs between isolated test environment and actual TI hardware emulation  
- Timing-dependent behavior exposed only under specific interaction patterns
- Certain dirty buffer configurations may not be tested during development cycle

---

## Recommended Fix Strategy ⚡

Rather than continuing iterative diagnostic approaches shown without progress, focus should shift to systematic fixes:

### Step 1: Add Defensive Compare Instructions
Even if automated checks show "correct," adding redundant `ci tmpX,0` before critical branches provides defense-in-depth against stale flag assumptions.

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

### Step 2: Verify Against Known-Good Implementations
Compare problematic patterns against proven modules like `dialog.bufs.key.close` which consistently uses correct Idiom B (explicit CI/C compare before every branch).

### Step 3: Create Minimal Reproduction Case  
Build isolated test triggering bug consistently rather than relying on timing/environment factors observed during broader testing.

### Step 4: Instrument Critical Decision Points
Add strategic RAM read/write logging to capture state transitions leading to corruption under real execution conditions.

---

## Next Steps Question

Would you like me to:
1. Systematically add defensive compare instructions throughout both files?
2. Create minimal reproduction case demonstrating the corruption?
3. Trace through specific execution paths to identify exact failure points?
4. Something else?

The combination of passing unit tests but failing runtime indicates deep architectural issue requiring careful low-level analysis rather than continued high-level testing approaches.
