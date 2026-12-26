# M2.5 Debugging Status

## Current State
- **Build**: ✅ Success (with bank space warnings)
- **Tests**: ✅ 24/24 passing
- **Runtime behavior**: ❌ Produces corrupted output when triggered via FCTN+=

## Key Observations

### Evidence from probe runs:
```
--- Before trigger ---
rambuf[32]: [17] (=23 decimal, initial value)

--- After triggering quit action ---  
rambuf[32]: [f3] (=243 decimal, bogus!)
Screen shows garbage characters instead of "Unsaved changes" dialog
Machine reaches TI-Basic banner after trigger
```

Expected format per §3.6 spec: "#N NAME, #M NAME have/has unsaved changes"
Actual result: Corrupted/unpredictable output

### Suspected Root Causes (from constraints section):

1. **Flag discipline issue**: Two idioms exist in codebase that must not be mixed:
   - Idiom A: `mov @X,tmp0` → branch directly on inherited flags (WRONG for TMS990)
   - Idiom B: `mov @X,tmp0 / ci tmp0,val` → explicit compare before branching (CORRECT)
   
   On TMS990 architecture, MOV doesn't set status flags, so you need an explicit CI/C instruction before testing.

2. **Stack frame ordering**: Hand-rolled frames inside w1loop/w2loop possibly popping wrong order across xpym2m calls that clobber temporary registers.

## Potential Bug Areas Identified

### In edb.file.asm around line 560:
```asm
jne     _edb.file.prepare.ixclear.loop
```
This follows a MOV instruction without explicit compare first.

### In wdone epilogue (line ~2268+):
Character-by-character emission using manual inc/mov sequences could have off-by-one errors or wrong length calculation.

## Next Steps Needed

The implementation exists but has runtime issues not caught by unit tests. Need to either:
1. Review specific assembly patterns for flag-related bugs
2. Examine stack frame management during complex operations involving register clobbering
3. Trace through actual execution paths to find where corruption occurs

Given extensive testing attempts shown without resolution, systematic review of both files focusing on flag handling patterns would likely be most productive.
