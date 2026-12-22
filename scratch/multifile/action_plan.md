# M2.5 Assembly Fixes - Action Plan

## Current Issue Summary

Despite automated analysis finding no obvious flag-related bugs, runtime behavior shows corruption when triggering quit via FCTN+=. The core issue appears to be either:

1. **Subtle flag handling violations** that simple pattern matching misses
2. **Stack frame management problems** across copy operations clobbering temporary registers  
3. **Off-by-one errors** in character emission or length calculations

## Immediate Actions Required 🔧

Based on constraints section emphasizing proper idiom usage, I need to systematically review both files for cases where MOV is followed by conditional jumps without explicit compare instructions first.

### Step 1: Examine edk.fb.misc.asm Gate Logic (lines 36-72)

Current pattern at lines 36-41:
```asm
mov   @cmdb.dialog,tmp0
li    tmp1,id.dialog.unsaved
c       tmp1,tmp0              ; This IS correct - explicit compare before branch ✓
jne   edk.act.quit.scan
```

This section uses Idiom B correctly. However, line 49 shows:
```asm
edk.act.quit.scan:
        bl    @edb.file.dirty.list
        mov   @outparm1,tmp0
        ci    tmp0,0             ; Explicit compare before branch ✓
        jeq   edk.act.quit.clean
```

Also correct. So `edk.fb.misc.asm` appears properly structured.

### Step 2: Examine edb.file.asm Walker Implementation

Need to check key sections where MOV instructions load values then immediately branch.

Let me create a targeted fix approach focusing on the most suspect areas identified earlier.

