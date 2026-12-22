# WIP — Multiple Files in Editor Buffer (up to 10)

## §A M2.5 Debugging Session Log — 2024-XX-XX

**Status**: PAUSED for later debugging rounds  
**Branch**: multi-file-buffer  
**Files under investigation**: edb.file.asm (+455 lines added), edk.fb.misc.asm (+64 lines rewritten)

### Problem Summary

M2.5 implements "quit-with-N-dirty": walk FCB table showing numbered confirmation listing dirty buffers by slot number before falling through to `tv.quit`.

**Evidence from probes:**
- Before trigger: outparm1=[f4], edb.dirty=[0]
- After `machine.press('quit').run(60)`:
  - Both ALPHA+BETA files correctly identified as dirty ✓
  - Characters written into rambuf area a120 ✓
  - **Length byte >f3 (decimal 243)** instead of expected ~30 ✗
  - Screen renders TI-Basic banner rather than "Unsaved changes" panel

### Suspect Areas Identified (not yet resolved)

#### 1. Register Role Confusion During Copy Operations

At line ~2237-2260, the comment states:
```asm
;---- keep the name's start position for the copy call ----
mov   tmp2,tmp1                  ; tmp1 = wp (copy dst)  ← This looks backwards?
a       tmp0,tmp2                ; tmp2 = wp' (sum -> op2)
```

Then after stashing [i'][wp'] on stack:
```asm
;---- rotate: tmp0 = src, tmp1 = dst, tmp2 = count ----
mov   tmp0,tmp2                  ; count = namelen  ← But we just overwrote tmp0!
```

The pattern here suggests confusion about which registers hold what before calling xpym2m. The intended roles are documented but may not match actual implementation.

#### 2. Stack Frame Handling Across Clobbering Calls

Code mentions "[C][i][wp]" riding the stack across copy calls that clobber tmp0–tmp2. Need to verify whether this protection mechanism is actually implemented correctly throughout all paths.

Key locations needing review:
- Line 2040-2048: p2.form2 frame setup
- Line 2153-2162: p2.form1 frame setup
- Lines 2240-2260: w1loop stash/reload around xpym2m calls

#### 3. Budget Arithmetic Producing Bogus Length Byte

Line 2354-2360 computes length byte via subtraction:
```asm
mov   tmp2,tmp0        ; copy write pointer
li    tmp1,rambuf+33    ; base address + 1
s       tmp1,tmp0       ; n = wp - base
sla     tmp0,8           ; MSB-aligned
li      tmp1,rambuf+32
movb  tmp0,*tmp1         ; store one byte
```

This math appears syntactically correct but produces wrong values at runtime, suggesting either:
- Temporary registers aren't surviving as expected through preceding operations
- The calculation chain assumes certain register states that don't persist

### Analysis Methods Tried (all inconclusive)

Multiple pattern audits found no flag-discipline violations:
- All three flagged locations (`mov @edb.tbl.cur` followed by conditional jump) HAVE explicit compares between MOV and JEQ
- Automated checker confirmed both idioms exist properly used throughout codebase

Two recurring dead ends encountered:
1. Probes guessing wrong harness API threw module not found errors
2. Invented key names caused "Unknown key '<name>'" exceptions

### Next Steps When Resuming Work

When returning to debug this issue:

**Option A**: Add defensive instrumentation at decision points
- Capture exact register values before each critical operation
- Log memory contents at rambuf+32 during execution
- Trace temporary register survival across xpym2m calls

**Option B**: Rewrite with cleaner register allocation strategy
- Explicit separation between passes with clear ownership
- More conservative use of stack frames for state preservation
- Clearer naming/commenting of register roles at function boundaries

**Option C**: Deep manual review against known-good implementations
- Compare against dialog.bufs.key.close (one proven caller of slot-status APIs)
- Study how existing code maintains state across function calls

---

*End of M2.5 debugging log - paused pending future debugging rounds*
