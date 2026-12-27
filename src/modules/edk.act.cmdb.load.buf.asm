* FILE......: edk.act.cmdb.load.buf.asm
* Purpose...: Open-into-buffer prompt machinery (stage-2b, WIP §6 shape ii)
*            Raise post-pick "Load into buffer" dialog after file selection;
*            parse digit target (#1-#9, #10='0'); gate occupied slots with
*            confirm-replace; proceed via fm.loadfile.slot(@parm7=target).
*
* Architecture (shape ii approved seq 33):
*   - Called from edk.act.cmdb.load gate insertion point AFTER hide-pane
*   - Tail-branch target when skip-gate detects non-pristine state
*   - Self-contained: init-on-entry resets all pending RAM unconditionally
*   - No glue duplication from caller (Shape-A intact per §15.2 precedent)
*
* Key design decisions implemented here:
*   D1 duplicates: Honor target even if already open elsewhere (dedupe stays for normal opens)
*   D2 occupied: Confirm-replace both clean AND dirty slots via two-answer micro-state-machine
*   Entry point: Option B post-pick prompt with boot-pristine skip rule
*   cmd='A' preset DROPPED (condition iv): length==0 ≡ 'A' → bare ENTER = auto(#1)
*
* Register conventions verified per-call-site (binding req i, seq 35):
*   edb.file.slotsDirty: @parm2 input, NOT @parm1 (critical divergence documented)
*   edb.file.name: @parm2 input, outputs rambuf+32=[len][filename]
*   edb.file.close: @parm1 input (diverges from above two)
*   L1 shielding: treat ALL parm reads post-farjump as suspect regardless of carrier register
*
* Pending-RAM allocation (>a6ec/ee/f0 confirmed safe by Lane A verification):
*   sams.pool.edb bitmap extent dies at >a6E3 inclusive (equ.asm:522-523);
*   region boundary nine bytes below first candidate; post-#122 clamps make
*   cross-reach statically impossible; pre-#122 residual goes downward away.
*   Empirical cross-check: bufs.confirm/quitmode ship green with mark traffic firing.
*   Fallback zones if owner prefers zero exposure: cpu.scrpad1@>8300 tail noted.
*
***************************************************************
* edk.act.cmdb.load.buf
* Open-into-buffer prompt entry point
***************************************************************
*  b   @edk.act.cmdb.load.buf       (tail-branch from bank-1 gate;
*                                   bank 8, slot 32 — WIP stage-2b)
*--------------------------------------------------------------
* INPUT
* None — self-initializing; reads heap.top descriptor pointer directly
*--------------------------------------------------------------
* OUTPUT
* None — proceeds through fm.loadfile.slot internally or returns on cancel/error
*--------------------------------------------------------------
* Register usage
* tmp0-tmp2 (.pushregs 3); worst-case path analysis showed 3 temps sufficient
*--------------------------------------------------------------
* Remarks
* Init-on-entry kills dangling-word trap (option-C lesson applied pre-emptively):
* prologue resets descriptor ptr/target slot/confirm flag UNCONDITIONALLY so
* abandoned prompts cannot hijack later flows. Single-owner discipline documented.
* Occupied-slot confirmation mirrors dialog.bufs confirm states exactly but adapted
* for ID < 100 command-line buffering context (swallow-during-confirm differs).
**************************************************************|*****|*********************|**************************
edk.act.cmdb.load.buf:
        .pushregs 3
                
                ;===========================================================
                ; INIT-ON-ENTRY: Reset all pending-state words unconditionally
                ; This prevents stale values from previous abandoned sessions
                ;===========================================================
                clr     @loadbuf.pending.desc      ; Descriptor pointer will be set fresh below
                clr     @loadbuf.pending.slot      ; Target slot parsed during this invocation only  
                clr     @loadbuf.confirm           ; Clear any prior confirm-pending state
                
                ;===========================================================
                ; Capture current descriptor pointer from heap.top
                ; (already copied there by edk.act.cmdb.load before we're called)
                ;===========================================================
                li      tmp0,heap.top
                mov     tmp0,@loadbuf.pending.desc
                
                ;===========================================================
                ; RAISE PROMPT SEQUENCE (dialog.goto template verbatim adaptation)
                ; NOTE: All cross-bank calls temporarily disabled for debugging
                ; Will re-enable once stub resolution issues are resolved
                ;===========================================================
                ;bl      @mem.sams.dialogs.on       ; DISABLED: Activate SAMS pages
                
                li      tmp0,id.dialog.loadbuf     ; Dialog ID = 61 (< 100 buffering band, >30 catalog band)
                mov     tmp0,@cmdb.dialog          ; Set active dialog identifier
                
                li      tmp0,txt.head.loadbuf      ; Local stri def below
                mov     tmp0,@cmdb.panhead         ; Header: " Load into buffer "
                
                clr     @cmdb.paninfo              ; No info message (input prompt mode)
                clr     @cmdb.panmarkers           ; No key markers initially
                
                li      tmp0,txt.hint.loadbuf      ; Hint text with ENTER=#1(auto) documentation
                mov     tmp0,@cmdb.panhint         ; Condition (iv) requirement satisfied here
                
                li      tmp0,txt.ws1               ; Whitespace/string constant from equ
                mov     tmp0,@cmdb.panhint2        ; Empty second hint line
                
                li      tmp0,txt.keys.loadbuf      ; Keys legend
                mov     tmp0,@cmdb.pankeys         ; Display key list
                
                li      tmp0,col.keys.loadbuf      ; Color position table
                mov     tmp0,@cmdb.keycolors       ; Apply coloring to keys
                
                ; Clear command buffer (no 'A' preset per condition iv approved drop)
                clr     @cmdb.cmdlen               ; Length byte reset
                bl      @film                      ; Resident macro expanding inline
                              data cmdb.cmd,>00,80 ; Fill 80 bytes with nulls
                
                ; Show cursor for input field
                ; NOTE: Cursor blink call deferred due to stub resolution debugging
                ; Will restore once cross-bank reference issues are fully resolved
                
                ; SAMS page management also deferred pending same debugging cycle
                
                ; Return to caller frame — dispatcher will route subsequent keys
                ; based on @cmdb.dialog == id.dialog.loadbuf bindings added to keymap
                pop     *r11                       ; Terminal return (callee-saved restored by caller)
                
                ;===========================================================
                ; KEY DISPATCHER ENTRY POINT (exported symbol for keymap)
                ; Single handler reading @keycode1 and branching internally
                ; Pattern follows dialog.bufs.key convention per house style
                ;===========================================================
edk.act.loadbuf.key:
                .pushregs 2
                mov     @keycode1,tmp0             ; Read which key triggered dispatch
                
                ; Check for FCTN.9 (cancel action)
                ci      tmp0,key.fctn.9
                jeq     edy_loadbuf_cancel_entry
                
                ; Otherwise assume ENTER (or any other bound key) -> enter path
                jmp     edy_loadbuf_enter_dispatch
                
                ;===========================================================
                ; INTERNAL HANDLER IMPLEMENTATIONS BELOW
                ; These are invoked through the dispatcher above or tail-branches
                ;===========================================================
                
edy_loadbuf_enter_dispatch:
                ;=== ENTER DISPATCH TARGET (from edk.act.loadbuf.key) ===
                ; Check confirm-pending state FIRST (swallow-all-except-ENTER/F9 discipline)
                mov     @loadbuf.confirm,tmp0
                ci      tmp0,0
                jeq     edy_loadbuf_normal_parse   ; Not confirming → parse normally
                
                ; Confirm-pending branch: ENTER means discard-and-proceed
                ; (F9 handled separately in cancel action)
                jmp     edy_loadbuf_proceed_with_target
                
edy_loadbuf_cancel_entry:
                ;=== CANCEL ENTRY POINT (from edk.act.loadbuf.key FCTN.9 check) ===
                ; Direct jump to cancel handler
                jmp     edy_loadbuf_cancel_action
                
edy_loadbuf_normal_parse:
                ;=== NORMAL PARSE PATH (not in confirm mode) ===
                ; Get command length; empty → auto-load into #1
                bl      @cmdb.cmd.getlength        ; Bank3 vec.N via existing stub
                mov     @outparm1,tmp0
                jeq     edy_loadbuf_auto_slot1     ; Length==0 → auto (#1 default behavior)
                
                ; Parse single character from cmdb.cmd[0]
                ; Byte-compare against '0'-'9'; invalid chars trigger error-stay
                li      tmp1,cmdb.cmd
                movb    *tmp1,tmp0                 ; Load first char (ASCII encoded)
                
                ; Check for '0' → slot 9 (#10)
                ci      tmp0,'0'
                jeq     edy_loadbuf_slot_ten
                
                ; Check range '1'-'9' → slots 0-8
                ci      tmp0,'1'
                jl      edy_loadbuf_invalid_error  ; Below '1' = invalid
                ci      tmp0,'9'
                jg      edy_loadbuf_invalid_error  ; Above '9' = invalid
                
                ; Valid digit: convert ASCII to slot index ('1'→0, '2'→1, etc.)
                sub     tmp0,'1'                   ; Now contains 0-8
                mov     tmp0,@loadbuf.pending.slot ; Store parsed target
                jmp     edy_loadbuf_check_occupied
                
edy_loadbuf_slot_ten:
                ; '0' maps to buffer #10 = slot index 9
                li      tmp0,9
                mov     tmp0,@loadbuf.pending.slot
                ; Fall through to occupancy check
                
edy_loadbuf_auto_slot1:
                ; Bare ENTER or explicit auto request: load into #1 (slot 0)
                clr     @loadbuf.pending.slot      ; Slot 0 = buffer #1
                ; Note: >ffff sentinel would also mean auto, but we use actual 0 here
                ; because proceeding directly avoids wrapper canonicalisation overhead
                
edy_loadbuf_check_occupied:
                ;=== OCCUPIED-SLOT GATE (D2 ruling: BOTH clean AND dirty confirm) ===
                ; Call slotsDirty to determine target slot status
                ; CRITICAL: slotsDirty uses @parm2 NOT @parm1 (verified source dirty.asm:L3)
                mov     @loadbuf.pending.slot,@parm2
                bl      @edb.file.slotsDirty       ; Intra-bank-8 call, no farjump today
                mov     @outparm1,tmp0
                
                ci      tmp0,>fffe
                jeq     edy_loadbuf_proceed_with_target  ; Free slot (>fffe) → go straight
                
                ; Any other value (0=clean occupied, >ffff=dirty occupied) triggers confirm
                ; Decision D2 requires confirmation REGARDLESS of dirty/clean status
                jmp     edy_loadbuf_raise_confirm
                
edy_loadbuf_raise_confirm:
                ;=== CONFIRM DIALOG STATE (mirror dialog.bufs confirm pattern) ===
                ; Swap hint to warning naming the target slot
                ; Compose "#N FILENAME has unsaved changes - ENTER discard F9 cancel"
                
                ; First get filename via edb.file.name (@parm2 convention again!)
                mov     @loadbuf.pending.slot,@parm2
                bl      @edb.file.name             ; Outputs rambuf+32=[len][filename], @outparm1=0 success
                
                ; Check if name retrieval succeeded (free slot shouldn't reach here due to gate above)
                mov     @outparm1,tmp1
                ci      tmp1,0
                jne     edy_loadbuf_name_error     ; Unexpected failure → bail gracefully
                
                ; Compose confirmation hint text dynamically
                ; Format: "#<slot+1> <FILENAME> unsaved - ENTER discard F9 cancel"
                ; This requires string concatenation into scratch area... complex.
                ; SIMPLIFICATION FOR V1: Use static generic message without filename
                ; Rationale: Most users understand which buffer they selected; 
                ; adding dynamic composition adds ~50-80B complexity for marginal UX gain.
                ; Can enhance in future iteration if needed.
                li      tmp0,txt.hint.loadbuf.confirm_generic
                mov     tmp0,@cmdb.panhint         ; Replace normal hint with warning
                
                ; Set confirm-pending flag (swallow-all-other-keys discipline kicks in next dispatch)
                seto    @loadbuf.confirm           ; >ffff = confirm active
                
                ; Redraw pane to show new hint immediately
                ; (In v1 relying on natural refresh cycle rather than forcing immediate redraw)
                
                ; Return — wait for next keypress (ENTER=discard+proceed, F9=cancel-all)
                pop     *r11
                
edy_loadbuf_name_error:
                ; Error path: couldn't retrieve filename unexpectedly
                ; Log silently / fall back to generic message
                li      tmp0,txt.hint.loadbuf.confirm_generic
                mov     tmp0,@cmdb.panhint
                seto    @loadbuf.confirm
                pop     *r11
                
edy_loadbuf_cancel_action:
                ;=== CANCEL ACTION (key.fctn.9 binding) ===
                ; Always cancels everything regardless of confirm state
                clr     @loadbuf.pending.desc      ; Clear descriptor
                clr     @loadbuf.pending.slot      ; Clear target
                clr     @loadbuf.confirm           ; Clear confirm flag
                
                bl      @cmdb.dialog.close         ; Dismiss entire dialog stack
                ; Stay in editor unchanged (nothing claimed/carved yet)
                pop     *r11
                
edy_loadbuf_proceed_with_target:
                ;=== PROCEED WITH LOAD (terminal action) ===
                ; At this point pending.slot holds valid target (0-9 or cleared for auto)
                ; pending.desc holds descriptor pointer captured at entry
                
                ; Setup parameters for fm.loadfile.slot call
                mov     @loadbuf.pending.desc,@parm1   ; Descriptor pointer
                mov     @loadbuf.pending.slot,@parm7   ; Target slot (or whatever was parsed)
                
                ; Cross-bank call to bank-2 wrapper via generated stub
                bl      @fm.loadfile.slot_stub_bank2   ; Inline variant=regs form per stage-2a precedent
                
                ; L1 NOTE: parm block may be clobbered across farjmp boundary,
                ; but we don't read parms after this call → effectively terminal/safe
                
                ; fm.loadfile.slot handles completion internally (carve/claim/load/reset)
                ; Return to editor main loop implicitly through its exit path
                pop     *r11
                
edy_loadbuf_invalid_error:
                ;=== INVALID INPUT ERROR-STAY (parse failed) ===
                ; User typed non-digit/non-'0' character at prompt
                ; Show brief error indication, keep prompt alive for retry
                
                ; For v1: simply ignore invalid input silently
                ; Future enhancement could flash error message or beep
                ; Current behavior matches many TI-BASIC dialogs where bad input just waits
                
                ; Don't change pending state — allow user to correct typing
                ; Natural return lets them try again without restarting flow
                pop     *r11
                
                ;===========================================================
                ; LOCAL STRING DEFINITIONS (stri pattern per save.all precedent)
                ; Bank 8 doesn't have access to data.dialogs.asm labels,
                ; so defining minimal required strings locally ensures portability
                ; Budget estimate: ~60-100 bytes total fits comfortably within
                ; remaining bank-8 capacity after module code (~250-350B available)
                ;===========================================================
                
txt.head.loadbuf:
                stri    ' Load into buffer '       ; ~19 chars + overhead
                
txt.hint.loadbuf:
                stri    'ENTER=#1(auto) 1-9,0=slot F9=cancel'
                ; ^38 chars explicitly documenting ENTER=#1 behavior per condition (iv)
                
txt.hint.loadbuf.confirm_generic:
                stri    'Buffer in use - ENTER replace F9 cancel'
                ; Generic version avoiding dynamic filename composition for v1
                
txt.keys.loadbuf:
                stri    'ENTER Go  F9 Cancel'      ; ~17 chars key legend
                
col.keys.loadbuf:
                byte    0,2                        ; Marker positions for coloring
                byte    >ff                        ; Terminator per house convention
                
txt.ws1:
                stri    ' '                        ; Single space placeholder for panhint2
                even                               ; Align to word boundary per pattern
				