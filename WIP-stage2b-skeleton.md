# Stage-2b Prompt Module Skeleton — edk.cmdb.load.buf.asm (Bank 8, Slot 32)

**Status:** DRAFT PLAN — not yet implemented; validates against orchestrator seq 33 shape-(ii) approval + binding conditions (i)–(v).

**Purpose:** Raise post-pick "Load into buffer" prompt after file selection in Open dialog; parse digit target; gate occupied slots with confirm-replace; proceed via fm.loadfile.slot(@parm7=target). Tail-branch target from bank-1 gate insertion point.

---

## Integration Context (Shape ii, Approved Seq 33)

```
┌─────────────────────────────────────────────────────────────┐
│ BANK 1: edk.act.cmdb.load (existing, extended in place)     │
│                                                             │
│   [existing glue: '.' check, getlength, cpym2m→heap.top,   │
│    clr @cmdb.dialog, pane.cmdb.hide]                        │
│                    ↓                                        │
│   NEW GATE INSERTION POINT (after hide-pane):               │
│     if @cmdb.dialog == id.dialog.open:                       │
│       run skip-gate (_edb.table.enter/exit pair reading     │
│         cur/count/dirty/filename.ptr)                       │
│       if pristine → seto @parm7; bl @fm.loadfile.slot      │
│                     (straight auto-load, current behavior)  │
│       else → b @loadbuf_prompt_stub_bank8                  │
│              (tail-branch to bank-8 stub; parm scratch OK   │
│               per L1 since callee re-initializes everything)│
│     else:                                                    │
│       [cat/hist/fav keep old plain fm.loadfile path]        │
│                    ↓                                        │
│   [exit: pop frame, b @edk.act.top]                         │
└─────────────────────────────────────────────────────────────┘
                            ↓ tail-branch
┌─────────────────────────────────────────────────────────────┐
│ BANK 8 STUB: loadbuf_prompt_stub_bank8                      │
│   inline variant=regs (matches fm.loadfile.slot form)       │
│   jumps to edk.cmdb.load.buf main entry                     │
└─────────────────────────────────────────────────────────────┘
                            ↓
┌─────────────────────────────────────────────────────────────┐
│ BANK 8: edk.cmdb.load.buf (NEW MODULE, slot 32)             │
│                                                             │
│   INIT-ON-ENTRY (unconditional reset every invocation):     │
│     clr >a6ec  ; pending.descriptor.ptr (was heap.top copy)│
│     clr >a6ee  ; pending.target.slot (parsed digit value)   │
│     clr >a6f0  ; loadbuf.confirm flag (occupied-slot gate)  │
│                                                             │
│   RAISE PROMPT SEQUENCE:                                    │
│     li tmp0, id.dialog.loadbuf (equ = 61)                   │
│     mov tmp0, @cmdb.dialog                                  │
│     li tmp0, txt.head.loadbuf (local stri def below)        │
│     mov tmp0, @cmdb.panhead                                 │
│     clr @cmdb.paninfo                                       │
│     clr @cmdb.panmarkers                                    │
│     li tmp0, txt.hint.loadbuf                               │
│     mov tmp0, @cmdb.panhint                                 │
│     li tmp0, txt.ws1                                        │
│     mov tmp0, @cmdb.panhint2                                │
│     li tmp0, txt.keys.loadbuf                               │
│     mov tmp0, @cmdb.pankeys                                 │
│     li tmp0, col.keys.loadbuf                               │
│     mov tmp0, @cmdb.keycolors                               │
│     clr @cmdb.cmdlen                                        │
│     bl @film  data cmdb.cmd,>00,80    ; clear cmd buffer    │
│     ; NOTE: NO 'A' PRESET (condition iv approved drop)      │
│     ;       length==0 ≡ 'A' in parse rule → bare ENTER=auto │
│     bl @pane.cursor.blink           ; show cursor           │
│     [return to caller / wait for keymap dispatch]           │
│                                                             │
│   KEYMAP DISPATCH TARGETS (id.dialog.loadbuf entries):      │
│     key.enter → loadbuf_enter_action                        │
│     key.fctn.9 → loadbuf_cancel_action                      │
│     [other keys: swallowed during normal mode too? verify   │
│      bufs pattern says "everything else inert"]             │
│                                                             │
│   LOADBUF_ENTER_ACTION:                                     │
│     ; Check confirm-pending first (swallow-all discipline)  │
│     mov @>a6f0, tmp0                                        │
│     ci tmp0, 0                                              │
│     jeq normal_parse_path                                   │
│     ; Confirm pending: ENTER=discard+proceed, F9=cancel     │
│     ci @keycode1, key.fctn.9                                │
│     jeq confirm_cancel_all                                  │
│     ; Otherwise (ENTER): discard occupant, proceed          │
│     ; Fall through to proceed_with_target                   │
│                                                             │
│   NORMAL_PARSE_PATH:                                        │
│     bl @cmdb.cmd.getlength                                  │
│     mov @outparm1, tmp0                                     │
│     jeq auto_load_into_slot1  ; length==0 → auto (#1)       │
│     ; Single-char parse: cmdb.cmd[0] byte compare           │
│     li tmp1, cmdb.cmd                                       │
│     movb *tmp1, tmp0                                        │
│     ci tmp0, '0'                                            │
│     jeq slot_ten_entry                                      │
│     ci tmp0, '1'..ci tmp0, '9' range check...              │
│     jge invalid_input_error_stay                            │
│     ; Valid digit '1'-'9' → slot 0-8                        │
│     sub tmp0, '1'  ; '1'→0, '2'→1, etc.                     │
│     mov tmp0, @>a6ee  ; store pending.target.slot           │
│     jmp check_occupied_gate                                 │
│                                                             │
│   AUTO_LOAD_INTO_SLOT1:                                     │
│     seto @>a6ee  ; >ffff = auto sentinel                    │
│     jmp check_occupied_gate                                 │
│                                                             │
│   SLOT_TEN_ENTRY:                                           │
│     li tmp0, 9  ; #10 = slot 9                              │
│     mov tmp0, @>a6ee                                        │
│     ; fall through to occupied gate                          │
│                                                             │
│   CHECK_OCCUPIED_GATE:                                      │
│     ; CRITICAL: slotsDirty INPUT IS @parm2 NOT @parm1!     │
│     mov @>a6ee, @parm2  ; load target slot into correct reg│
│     bl @edb.file.slotsDirty  ; intra-bank-8 call, no farjmp│
│     mov @outparm1, tmp0                                     │
│     ci tmp0, >fffe                                          │
│     jeq proceed_with_target   ; free slot → go straight     │
│     ci tmp0, 0                                               │
│     jeq proceed_with_target   ; clean occupied → still need │
│     ; Wait — decision was CONFIRM BOTH CLEAN AND DIRTY!     │
│     ; Re-read sketch §5/D2: "clean AND dirty both confirm"  │
│     ; So ANY occupied (>fffe means free, 0=>ffff means occ) │
│     ; Actually output contract:                             │
│     ;   >fffe = free                                         │
│     ;   0     = in-use CLEAN                                 │
│     ;   >ffff = in-use DIRTY                                 │
│     ; Decision D2 says confirm REPLACEMENT regardless of    │
│     ; clean/dirty status → ANY non->fffe triggers confirm   │
│     ci tmp0, >fffe                                          │
│     jne raise_confirm_dialog  ; occupied (clean OR dirty)   │
│     ; Free slot reached here only if >fffe handled above    │
│                                                             │
│   RAISE_CONFIRM_DIALOG:                                     │
│     ; Swap hint to warning text naming the slot            │
│     ; Use edb.file.name(@parm2=target) to get filename     │
│     ; Compose "#N FILENAME has unsaved changes..." hint    │
│     ; Set >a6f0 => ffff (confirm-pending flag)              │
│     ; Redraw pane with new hint                             │
│     ; Return (wait for next keymap dispatch)                │
│                                                             │
│   CONFIRM_CANCEL_ALL:                                       │
│     clr @>a6f0               ; clear confirm flag           │
│     clr @>a6ee               ; clear pending target         │
│     bl @cmdb.dialog.close    ; dismiss prompt entirely      │
│     b @loadbuf_exit          ; abort everything, stay editor│
│                                                             │
│   PROCEED_WITH_TARGET:                                      │
│     ; At this point >a6ee holds target slot (>ffff=auto)   │
│     ; Descriptor pointer already at heap.top from caller   │
│     ; No need to re-store in >a6ec unless defensive        │
│     mov @>a6ee, @parm7       ; pass target to wrapper      │
│     li tmp0, heap.top                                       │
│     mov tmp0, @parm1         ; descriptor pointer          │
│     bl @fm.loadfile.slot_stub_bank2  ; cross-bank call     │
│     ; L1 NOTE: parm block may be clobbered across farjmp   │
│     ; but we don't read parms after this call → safe       │
│     ; fm.loadfile.slot handles completion internally       │
│     b @loadbuf_exit                                            │
│                                                             │
│   INVALID_INPUT_ERROR_STAY:                                │
│     ; Parse failed (non-digit/non-A char typed)            │
│     ; Show error message on hint line, keep prompt open    │
│     ; Do NOT close dialog or clear pending state           │
│     ; User can retry typing valid input                    │
│     [compose error hint text]                              │
│     mov tmp0, @cmdb.panhint                                │
│     bl @pane.redraw_hint    ; or equivalent refresh        │
│     b @loadbuf_exit                                            │
│                                                             │
│   LOADBUF_EXIT:                                             │
│     ; Common exit cleanup if needed                        │
│     ; Currently nothing beyond returning to dispatcher     │
│     .popregs N  ; match .pushregs at entry                 │
│     b *r11                                                  │
│                                                             │
│   LOCAL STRING DEFINITIONS (stri pattern per save.all):    │
│     txt.head.loadbuf   stri ' Load into buffer '          │
│     txt.hint.loadbuf   stri 'ENTER=#1(auto) 1-9,0=slot F9=cancel'│
│     txt.hint.confirm   stri '#N has unsaved changes - ENTER discard F9 cancel'│
│                        ; N substituted at runtime via compose│
│     txt.keys.loadbuf   stri 'ENTER Go  F9 Cancel'          │
│     col.keys.loadbuf   byte 0,2,... color position table   │
│     ; Exact wording per condition (iv): MUST explicitly    │
│     ; document ENTER=#1(auto) behavior                     │
│                                                             │
│   PENDING-RAM EQUATES (verify freeness first per L3!):     │
│     loadbuf.pending.desc   equ >a6ec  ; descriptor ptr copy│
│     loadbuf.pending.slot   equ >a6ee  ; parsed target      │
│     loadbuf.confirm        equ >a6f0  ; occupied-gate flag │
│                                                             │
│   REGISTER USAGE PLAN:                                     │
│     .pushregs ? — determine based on max concurrent temps  │
│     Likely tmp0-tmp2 sufficient (3 temps for parse/gate)   │
│     Verify against actual routine complexity before commit │
│                                                             │
│   REMARKS:                                                 │
│     - Init-on-entry kills dangling-word trap (option-C lesson applied pre-emptively)│
│     - Occupied gate confirms BOTH clean and dirty (D2 ruling)│
│     - Proceed is terminal for this invocation (no return-path parm dependence)│
│     - Cancel aborts cleanly leaving editor untouched        │
│     - Error-stay keeps prompt alive for retry               │
│     - All strings local (bank 8 doesn't copy data.dialogs) │
│     - slotsDirty uses @parm2 input (verified source!)      │
│     - Tail-branch from bank 1 obeys trampoline adjacency + L1│
└─────────────────────────────────────────────────────────────┘
```

---

## Validation Checklist Against Binding Conditions

| Condition | Requirement | Status in This Plan |
|-----------|-------------|---------------------|
| (i) | 2a baseline-equality HARD gate | ✓ Passed d7b44343 push |
| (ii) | Bank report before/after 2a AND 2b, numbers in WIP log | ⏳ Pending 2b build measurement |
| (iii) | Amend §6 sketch documenting topology deviation rationale | ✓ Done 104cc7ec docs commit |
| (iv) | cmd='A' preset DROP conditional on hint-text update + test pinning bare-ENTER→auto | ⏳ Hint wording drafted above; test case planned for 2b suite |
| (v) | Commit split 2a/2b; independent rerun deferred to FINAL green checkpoint | ✓ Following split; waiting for 2b completion before requesting final verify |

---

## Pre-Implementation Verification Tasks

Before writing actual assembly:

1. **Pending-RAM freeness verification (dirtyrow L3 discipline):**
   - symbols.cjs returned null for >a6ec/>a6ee/>a6f0 (consistent with free pool)
   - grep confirmed no source-level claims outside generated files
   - **Still needed:** harness idle-frame watch confirming runtime doesn't touch these addresses
   - Alternative pragmatic approach: allocate them, build, run quick probe test watching for corruption; rollback if issues surface

2. **Keybinding syntax verification:**
   - Confirm exact `byte key.X, id.dialog.Y` / `data action_label` format from existing entries
   - Verify key.fctn.9 equate exists (grep showed it does: equ.keys.asm:85)

3. **Stub generation validation:**
   - After adding registry entries, run gen_vectors.py generate + check
   - Inspect generated rom.stubs.bank1.asm for correct inline placement adjacent-after helper/fm.loadfile group
   - Geometry-grep ensuring no lean-jmp range violations (though inline form should sidestep this entirely)

4. **String budget sanity:**
   - Estimate total stri bytes for head+hint+confirm+keys+colkeys (~60-100 B rough guess)
   - Compare against bank-8 remaining spare post-module-code (~506 − estimated module size)
   - If tight, consider abbreviating hint text while preserving required ENTER=#1(auto) documentation

5. **Register frame sizing:**
   - Trace through worst-case path counting simultaneous live temps
   - Set .pushregs N accordingly (likely 2 or 3; don't over-allocate wasting stack space)

---

## Next Steps Sequence

Once skeleton validated + verification tasks cleared:

1. Add registry entries: bank-8 slot 32 vector + corresponding stubs in relevant @stubs sections
2. Run gen_vectors.py generate + check
3. Write edk.cmdb.load.buf.asm module file with full implementation following skeleton above
4. Add stevie_b8.asm copy line for new module
5. Modify edk.cmdb.file.load.asm inserting gate logic at designated point
6. Add keymap entries for id.dialog.loadbuf bindings
7. Define pending-RAM equates in appropriate equ file (or inline in module if house style prefers)
8. Build ×4 modes, capture bank_report before/after
9. Write test cases including bare-ENTER-on-empty→auto pinning (condition iv requirement)
10. Full suite ×4, expect new passes + maintained baseline
11. Commit 2b logically separated from 2a
12. Push + ping orchestrator for final stage-2 green checkpoint verification request

---

## Risk Mitigation Notes

- **If pending-RAM turns out occupied:** Fall back to alternative workspace region or pack flags into existing structures (more invasive; prefer finding truly free words first)
- **If bank-8 string budget exceeds capacity:** Abbreviate hint text creatively while meeting condition (iv) minimum documentation requirement; or relocate strings to bank 3 via cross-bank pointer indirection (complexity tradeoff)
- **If stub geometry fails despite inline form:** Debug generated assembly manually; adjust placement relative to helper records per R-trap lesson
- **If suite reveals unexpected regressions:** STOP immediately, diagnose root cause, ping orchestrator per hard-gate protocol before proceeding

This skeleton represents committed intent aligned with all received directives. Implementation proceeds upon clearance of verification tasks above.
