* FILE......: edk.act.cmdb.load.buf.asm
* Purpose...: Open-into-buffer prompt machinery (stage-2b, WIP §6 shape ii)
*            Raise the "Load into buffer" dialog after file selection;
*            parse digit target (#1-#9, #10='0'); gate occupied slots with
*            confirm-replace; proceed via fm.loadfile.slot(@parm7=target).
*
*            Cursor-key navigation (nav lane, stacked on #179): FCTN E/X
*            move a visible highlight through the slot panel (the File
*            Buffers mechanism mirrored - dialog.loadbuf.move/mark) and
*            ENTER picks the HIGHLIGHTED slot by feeding @loadbuf.pending.slot
*            into the SAME occupancy-gate machinery the digits feed (free ->
*            straight proceed; occupied -> D2 confirm -> #179 same-slot
*            replace). Typed digits keep their shipped semantics and win
*            over the highlight when present.
*            Default-select lane (owner ruling): a FRESH raise pre-highlights
*            the FIRST FREE slot scanning 1->10, or #1 when every slot is
*            occupied (dialog.loadbuf.defaultsel computes it at init; the
*            raise sequence marks the bar after the panel render). ENTER
*            therefore ALWAYS follows the visible highlight - the old
*            ">ffff sentinel opens unselected + bare-ENTER auto-#1"
*            divergence is retired. The sentinel/past-limit guards in
*            dialog.loadbuf.move/mark/unmark and in edy_loadbuf_no_digits
*            survive ONLY as disclosed-unreachable corruption defence.
*
* Caller history (open-flow-autoslot lane): the stage-2b gate in
* edk.act.cmdb.load used to reach the raise through the bank-8
* pristine probe when state was non-pristine; skip-by-default made
* that raise opt-in. Today's caller is edk.act.cmdb.load.pick (bank
* 1, the id.dialog.open FCTN/B chord), which farjumps here directly
* (the bank-9 prompt entry). Everything below the raise sequence is
* unchanged.
*
* Key design decisions implemented here:
*   D1 duplicates: Honor target even if already open elsewhere (dedupe stays for normal opens)
*   D2 occupied: Confirm-replace both clean AND dirty slots via two-answer micro-state-machine
*   Entry point: Option B post-pick prompt; the boot-pristine skip
*     rule it carried is retired (skip-by-default promotes the skip
*     to ALL opens - see caller history above)
*   Self-contained: init-on-entry resets all pending RAM
*     unconditionally; no glue duplication from caller (Shape-A,
*     §15.2 precedent)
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
*  b   @edk.act.cmdb.load.buf       (bank 9; reached by
*                                   rom.farjump from the bank-1
*                                   FCTN/B chord handler - WIP
*                                   stage-2b, open-flow-autoslot)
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
* Seq 33b/33c rulings: the prompt strings live in data.dialogs.asm
* (SAMS dialog pages - pane.cmdb.draw dereferences the pan* pointers
* from its own bank context) and are wired by dialog.loadbuf.fields,
* which shares this bank's copy of that scaffold; bank-8-local stri
* copies are unreachable from the drawing context and were removed.
* The machinery moved from bank 8 to bank 9 (seq 33c: it could not fit
* under bank 8's island guard); the boot-pristine probe stayed behind
* in edk.act.loadbuf.probe.asm (bank 8) and - historically - handed off
* to this entry via rom.farjump when the state was not pristine (that
* gate is retired; today's hand-off comes from the FCTN/B chord
* handler instead).
* for ID < 100 command-line buffering context (swallow-during-confirm differs).
**************************************************************|*****|*********************|**************************
edk.act.cmdb.load.buf:
        .pushregs 3
                
                ;===========================================================
                ; TABLE-FULL REROUTE DISCRIMINATOR (owner decision, option A):
                ; the bank-8 prepare fail.noslot branches ALWAYS land here via
                ; the slot-8 farjump (the same hand-off edk.act.cmdb.load.pick
                ; uses). loadbuf.inflight=1 means the failure happened INSIDE a
                ; loadbuf-routed load: error-stay - the prompt SURVIVES with an
                ; honest message, because a bare re-raise would loop silently.
                ; inflight=0 (a plain open - cleared at edk.act.cmdb.load entry
                ; - or the FCTN/B chord) is the fresh raise below: its staged
                ; filename rides heap.top exactly like the chord's, so ONE
                ; central reroute covers Open ENTER + Recent + Favorites.
                ;===========================================================
                mov     @loadbuf.inflight,tmp0
                ci      tmp0,0
                jeq     edy_loadbuf_init           ; Fresh raise: fall into init
                b       @edy_loadbuf_fail_full     ; In-session failure: the tail
                                           ; handler (the long b @ form - the
                                           ; short Jcc cannot reach past the file)
edy_loadbuf_init:
                ;===========================================================
                ; INIT-ON-ENTRY: Reset all pending-state words unconditionally
                ; This prevents stale values from previous abandoned sessions
                ;===========================================================
                clr     @loadbuf.pending.desc      ; Descriptor pointer will be set fresh below
                clr     @loadbuf.pending.slot      ; Target slot parsed during this invocation only  
                clr     @loadbuf.confirm           ; Clear any prior confirm-pending state
                clr     @loadbuf.inflight          ; No load in flight until proceed starts one
                seto    @loadbuf.outgoing        ; >ffff = no outgoing slot pending
                                           ; (0 is a VALID slot index - the
                                           ; digit-'1'-at-slot-0 case!)
                ;-----------------------------------------------------------
                ; Default-select lane (owner ruling): a fresh raise
                ; PRE-HIGHLIGHTS the first free slot scanning 1->10, or #1
                ; when every slot is occupied. @cmdb.dialog.var is the
                ; picker family's shared selected-row field (dialog.bufs/
                ; .hist/.fav); the picker that preceded this prompt leaves
                ; ITS entry's selection behind, so the word is recomputed
                ; here unconditionally - never inherited. Compute-only:
                ; the bar is painted after the panel render below (the
                ; render strip-clears TAT, an earlier mark would be wiped).
                ; CONFIRM-REPAINT discipline: this init runs on the fresh
                ; raise paths ONLY - the confirm swap and the error-stay
                ; reroute re-enter through dialog.loadbuf.fields WITHOUT
                ; re-initialising, so they preserve the live selection and
                ; their existing mark calls repaint the preserved bar.
                ;-----------------------------------------------------------
                bl      @dialog.loadbuf.defaultsel ; Same-bank (bank 9): scan via
                                           ; the registered slotsDirty stub
                
                ;===========================================================
                ; Capture current descriptor pointer from heap.top
                ; (already copied there by edk.act.cmdb.load before we're called)
                ;===========================================================
                li      tmp0,heap.top
                mov     tmp0,@loadbuf.pending.desc


                ;===========================================================
                ; RAISE PROMPT SEQUENCE (house pattern per dialog.fav/
                ; append: fields -> pane.cmdb.show -> pane.cmdb.draw ->
                ; blink. pane.cmdb.draw manages the SAMS dialog pages
                ; itself - on at entry, off before its exit - so the
                ; machinery does NO manual page toggling. Ruling seq 33f
                ; supersedes the disabled-on/deferred-off scaffold.)
                ;===========================================================
                li      tmp0,id.dialog.loadbuf     ; Dialog ID = 61 (< 100 buffering band, >30 catalog band)
                mov     tmp0,@cmdb.dialog          ; Set active dialog identifier FIRST:
                                           ; §11.21 ordering - the new scope must own
                                           ; the keys while the pane re-shows below
                clr     @cmdb.paninfo              ; No info message (input prompt mode)
                clr     @cmdb.panmarkers           ; No key markers initially
                clr     @parm1                     ; Normal raise (not confirm mode)
                bl      @dialog.loadbuf.fields     ; Same-bank helper: wire the pane
                                           ; fields to the SAMS-page dialog strings
                bl      @dialog.loadbuf.mark       ; Paint the default-highlight bar
                                           ; over the freshly rendered panel (the
                                           ; render strip-clears TAT). Guarded and
                                           ; idempotent - the same fields->mark
                                           ; order the confirm swap and the
                                           ; error-stay reroute use.
                
                ; Clear command buffer (no 'A' preset per condition iv approved drop)
                ; Clear command buffer (no 'A' preset per condition iv approved drop)
                clr     @cmdb.cmdlen               ; Length byte reset
                bl      @film                      ; Resident macro expanding inline
                              data cmdb.cmd,>00,80 ; Fill 80 bytes with nulls
                ;       data cmdb.cmd,>00,80         ; Fill 80 bytes with nulls
                
                bl      @pane.cmdb.show            ; Re-show the pane: the picker's
                                           ; submit consumed it; the prompt needs
                                           ; the command pane back (verified: no
                                           ; show => nothing paints)
                bl      @pane.cmdb.draw            ; Paint header/hint/keys - maps and
                                           ; unmaps the SAMS pages around the reads
                bl      @pane.cursor.blink         ; Show cursor for the input field
                
                ; Return to caller frame — dispatcher will route subsequent keys
                ; based on @cmdb.dialog == id.dialog.loadbuf bindings added to keymap
                .popregs 3                    ; Terminal return (callee-saved restored by caller)
                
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
                
                ;---------------------------------------------------
                ; Cursor-key list navigation (nav lane): FCTN E/X are
                ; the house cursor-up/down chords - the same scan-code
                ; class dialog.bufs binds under its own ID (equ.keys
                ; key.fctn.e/key.fctn.x), dispatched through the
                ; dialog-scoped keymap entries. One dispatch action
                ; serves every dialog-scoped key and reads @keycode1
                ; itself - the dialog.bufs.key convention.
                ;---------------------------------------------------
                ci      tmp0,key.fctn.e
                jeq     edy_loadbuf_move.up
                ci      tmp0,key.fctn.x
                jeq     edy_loadbuf_move.down
                
                ; Otherwise assume ENTER (or any other bound key) -> enter path
                jmp     edy_loadbuf_enter_dispatch
                
                ;===========================================================
                ; ARROW HANDLERS (nav lane)
                ;===========================================================
edy_loadbuf_move.up:
                ; Confirm pending? Every key except the ENTER/F9 pair is
                ; swallowed (the dialog.bufs M2.4 discipline: moving under
                ; a pending confirm would act on a slot the user is not
                ; looking at).
                mov     @loadbuf.confirm,tmp0
                ci      tmp0,0
                jne     edy_loadbuf_key_exit
                clr     @parm1                ; Move up in the list
                b       @edy_loadbuf_move.do
edy_loadbuf_move.down:
                mov     @loadbuf.confirm,tmp0
                ci      tmp0,0
                jne     edy_loadbuf_key_exit
                seto    @parm1                ; Move down in the list
edy_loadbuf_move.do:
                ; Typed text is deliberately NOT cleared here: digits keep
                ; priority over the highlight (edy_loadbuf_normal_parse),
                ; and the visible command-line text is what explains the
                ; next ENTER's outcome - hidden state mutation would lie.
                bl      @dialog.loadbuf.move  ; Same-bank (bank 9) panel helper:
                                              ; wrap-at-both-ends move + repaint
                                              ; of the TAT-only color bar
edy_loadbuf_key_exit:
                .popregs 2
                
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
                
                ; Confirm-pending branch: ENTER means discard-and-proceed.
                ; Route via the replace path so the outgoing buffer in the
                ; target slot is closed first (D2 confirm-replace).
                jmp     edy_loadbuf_proceed
                
edy_loadbuf_cancel_entry:
                ;=== CANCEL ENTRY POINT (from edk.act.loadbuf.key FCTN.9 check) ===
                ; Direct jump to cancel handler
                jmp     edy_loadbuf_cancel_action
                
edy_loadbuf_normal_parse:
                ;=== NORMAL PARSE PATH (not in confirm mode) ===
                ; Get command length; empty -> highlighted slot or auto (#1)
                bl      @cmdb.cmd.getlength        ; Bank3 vec.N via existing stub
                mov     @outparm1,tmp0
                jeq     edy_loadbuf_no_digits      ; Length==0 -> nav/auto route below

                ;---------------------------------------------------
                ; Parse the typed target with the resident packer
                ; (edk.act.cmdb.goto precedent). Hand-rolled byte
                ; compares proved unreliable here: MOVB places the
                ; source byte in the HIGH half of the destination
                ; register (measured at runtime), so ci/sub against
                ; ASCII constants mis-fire. tv.uint16.pack owns the
                ; encoding contract and validates the conversion.
                ;---------------------------------------------------
                li      tmp0,cmdb.cmd
                mov     tmp0,@parm1            ; String pointer, no length prefix
                bl      @tv.uint16.pack        ; o @outparm1 value, @outparm2 status
                c       @outparm2,@w$ffff
                jeq     edy_parse_bad          ; Invalid number (goto idiom)
                mov     @outparm1,tmp0
                ci      tmp0,0
                jeq     edy_loadbuf_slot_ten   ; '0' = buffer #10 = slot 9
                ci      tmp0,9
                jgt     edy_parse_bad          ; Past #9: invalid (error-stay)
                ai      tmp0,-1                ; '1'..'9' -> slots 0..8
                mov     tmp0,@loadbuf.pending.slot
                jmp     edy_loadbuf_check_occupied

edy_parse_bad:
                b       @edy_loadbuf_invalid_error

edy_loadbuf_no_digits:
                ;=== NO TYPED TARGET (nav lane) ===
                ; Command line empty: the HIGHLIGHTED slot picks, routed
                ; INTO the identical occupancy gate the digits feed - free
                ; slot loads straight in, occupied slot raises the D2
                ; confirm and the confirmed ENTER takes the #179 same-slot
                ; replace path. Under the default-select invariant the
                ; highlight ALWAYS exists here (init computed it), so the
                ; jle branch below is UNREACHABLE DEFENCE: a corrupted
                ; selection word must never reach the gate as an
                ; out-of-window slot index; the auto-#1 canonicalisation
                ; route is its safe landing (#179 spec §6 behaviour,
                ; retained verbatim as the defensive fallback).
                mov     @cmdb.dialog.var,tmp0
                c       @edb.table.limit,tmp0 ; Sentinel (>ffff) or past
                jle     edy_loadbuf_auto_slot1 ; the cap? -> auto (the
                                              ; bufs/cfg.fav idiom: jle =
                                              ; sel >= limit)
                mov     tmp0,@loadbuf.pending.slot
                b       @edy_loadbuf_check_occupied

edy_loadbuf_slot_ten:
                ; '0' maps to buffer #10 = slot index 9
                li      tmp0,9
                mov     tmp0,@loadbuf.pending.slot
                ; Do NOT fall through: the next label is
                ; edy_loadbuf_auto_slot1, whose seto clobbers the 9 back
                ; to >ffff (auto) - that was the slot-ten defect (a lone
                ; '0' could never reach buffer #10; wip-loadbufdiag
                ; REPORT.md §4.2, byte-census chain). Branch past it
                ; straight into the occupancy gate.
                b       @edy_loadbuf_check_occupied

edy_loadbuf_auto_slot1:
                ; Auto target fallback: >ffff rides fm.loadfile.slot's
                ; canonicalisation into the normal (dedupe + first-free)
                ; prepare flow - spec §6. Under the default-select
                ; invariant the visible-bare-ENTER route here is
                ; UNREACHABLE DEFENCE (the no_digits guard above);
                ; >ffff pending.slot ALSO still serves the internal
                ; resets (fail_full retry shape, case-C reseed) which do
                ; not go through this dispatch.
                seto    @loadbuf.pending.slot

edy_loadbuf_check_occupied:
                ;=== OCCUPIED-SLOT GATE (D2 ruling: BOTH clean AND dirty confirm) ===
                ; Call slotsDirty to determine target slot status
                ; CRITICAL: slotsDirty uses @parm2 NOT @parm1 (verified source dirty.asm:L3)
                mov     @loadbuf.pending.slot,@parm2
                bl      @edb.file.slotsDirty       ; Intra-bank-8 call, no farjump today
                mov     @outparm1,tmp0
                
                ci      tmp0,>fffe
                jeq     edy_loadbuf_proceed              ; Free slot (>fffe) -> go straight
                
                ; Any other value (0=clean occupied, >ffff=dirty occupied) triggers confirm
                ; Decision D2 requires confirmation REGARDLESS of dirty/clean status
                jmp     edy_loadbuf_raise_confirm
                
edy_loadbuf_raise_confirm:
                ;=== CONFIRM DIALOG STATE (mirror dialog.bufs confirm pattern) ===
                ; C2(b) owner addition: the confirm NAMES THE INCOMING FILE -
                ; the file that will actually load into the in-use buffer.
                ; Composition rides dialog.loadbuf.confirmmsg (bank 9): the
                ; staged [len][path] carrier at loadbuf.pending.desc feeds a
                ; '<INCOMING> -> #N Buffer in use - ENTER replace F9 cancel'
                ; sentence into the tv.unsaved.msg reservation (WIP §38 third
                ; tenant - see the equ.asm RAMBUF TENANT MAP row), over the
                ; static >ffff hint fields wires below.
                ; The retired V1 plan fetched the OUTGOING slot name via
                ; edb.file.name for an unrealized "#N <OUTGOING> unsaved"
                ; message - the fetch died with the plan: the outgoing
                ; identity is already visible on the panel (its row carries
                ; the name AND the selection bar marks it), and the owner's
                ; wording names the INCOMING file, whose carrier needs no
                ; table query at all. One fewer cross-bank call per confirm.
edy_loadbuf_confirm_setup:
                seto    @parm1                     ; Confirm mode
                bl      @dialog.loadbuf.fields     ; Same-bank helper: re-point the
                                           ; hint at the confirm variant string
                bl      @dialog.loadbuf.confirmmsg ; C2(b): overwrite the static
                                           ; hint with the composed incoming-file
                                           ; sentence (skips defensively on a
                                           ; zero-length stage - disclosed:
                                           ; user paths cannot produce one)
                bl      @dialog.loadbuf.mark       ; The fields call re-rendered the
                                           ; whole panel snapshot and wiped the
                                           ; highlight bar - repaint it. Guarded:
                                           ; the sentinel/past-cap path is now
                                           ; unreachable defence under the
                                           ; default-select invariant (every
                                           ; prompt carries a selection).
                bl      @pane.cmdb.draw            ; Repaint so the swapped hint is
                                           ; visible without waiting for a cycle
                ; Set confirm-pending flag (swallow-all-other-keys discipline kicks in next dispatch)
                seto    @loadbuf.confirm           ; >ffff = confirm active
                
                ; Return — wait for next keypress (ENTER=discard+proceed, F9=cancel-all)
                .popregs 2
                
                
edy_loadbuf_cancel_action:
                ;=== CANCEL ACTION (key.fctn.9 binding) ===
                ; Always cancels everything regardless of confirm state
                clr     @loadbuf.pending.desc      ; Clear descriptor
                clr     @loadbuf.pending.slot      ; Clear target
                clr     @loadbuf.confirm           ; Clear confirm flag
                clr     @loadbuf.inflight          ; Kill a stale marker (a failed
                                           ; auto retry left it set while the
                                           ; prompt was up; the plain-open entry
                                           ; and init-on-entry also clear it)
                seto    @loadbuf.outgoing          ; Re-arm: no outgoing slot
                
                bl      @cmdb.dialog.close         ; Dismiss entire dialog stack
                ; Stay in editor unchanged (nothing claimed/carved yet)
                .popregs 2
                
edy_loadbuf_proceed:

                ; Single entry for every route (free slot, auto #1, digit
                ; target, confirm-replace). House order per dialog.bufs.key.free:
                ; clear the ID first (§11.21 - a lingering id would keep
                ; dialog-scoped keys dispatching to the dead prompt), hide
                ; the pane, then let the file machinery take over.
                clr     @cmdb.dialog
                bl      @pane.cmdb.hide
                ; Replace path only: arriving via the occupied-gate ENTER
                ; leaves the confirm flag set; release the outgoing buffer
                ; FIRST (D2) so fm.loadfile.slot loads into a released slot.
                ; edb.file.close takes @parm1 = slot index.
                mov     @loadbuf.confirm,tmp0
                ci      tmp0,0
                jeq     edy_loadbuf_proceed.load    ; Not a replace -> plain proceed
                clr     @loadbuf.confirm            ; Confirm consumed
                ; TRUE same-slot replace (owner ruling): release the target
                ; slot itself through the M2.4 teardown, then load INTO the
                ; freed slot - the proven takeover shape that the FULL-table
                ; path has always completed with (two committed tests pinned
                ; it; frame-traced working on the current tree before this
                ; rewiring). The old beside detour (park outgoing, clobber
                ; pending.slot to auto, close afterwards) made the dialog's
                ; meaning flip with table fullness: the user targeted #1,
                ; confirmed replace, and the file landed beside while #1
                ; ended up FREE (wip-loadbufdiag REPORT.md §4.1, frame-
                ; traced). The historical "close-before-load is dead in
                ; every nested shape" claim predates this branch's
                ; existence; it was re-measured against the current tree
                ; before shipping (lane report). Data-loss window unchanged:
                ; the outgoing buffer dies once confirmed either way.
                mov     @loadbuf.pending.slot,@parm1 ; the digit-targeted slot
                bl      @edb.file.close              ; M2.4 teardown: runs + slot
                seto    @loadbuf.outgoing            ; re-arm: nothing to defer
                ; CASE-C RESULT PROBE (owner-approved option A): closing the
                ; ACTIVE slot when it is the table's ONLY allocation takes
                ; edb.file.close's case C - the slot is reseeded IN PLACE as
                ; a clean [New file] and stays allocated+active (the editor
                ; always keeps a current buffer; edb.file.close.asm banner:
                ; "C. active and the last slot -> a New file"). An explicit
                ; claim on the reseeded slot would then hit _edb.file.claim's
                ; in-use refusal (prepare fail.busy) - a measured dead end:
                ; content gone, incoming file never lands. Detect the shape
                ; by its RESULT through the already-registered slotsDirty
                ; stub (prediction is impossible from bank 9: edb.tbl.count/
                ; cur are WINDOWED addresses, unreadable unmapped - Q4 maps
                ; around its own read): freed (>fffe, cases A/B) -> keep the
                ; explicit target; still in use -> case C reseeded it, hand
                ; the load to the AUTO target. At #0 the untouched-sole-
                ; occupant [New file] then satisfies Q4's reuse conditions
                ; (prepare step 3: cur==0, edb.dirty==0, filename==txt.newfile,
                ; count==1 - all read mapped) and the file lands IN the
                ; replaced slot via the same idiom every session's first open
                ; rides. A higher reseeded slot skips Q4 (cur!=0) and the
                ; carve takes the first free slot - no worse than the old
                ; beside-load for that obscure edge (disclosed limitation;
                ; the proper fix belongs to a bank-8-scoped lane extending
                ; claim/Q4 past slot 0).
                mov     @loadbuf.pending.slot,@parm2   ; slotsDirty reads parm2
                bl      @edb.file.slotsDirty           ; bank-8 stub (panel idiom)
                mov     @outparm1,tmp0
                ci      tmp0,>fffe
                jeq     edy_loadbuf_proceed.load       ; freed: keep the target
                ; The reseeded buffer is genuinely clean, but the RESIDENT
                ; dirty mirror still carries the outgoing buffer's flag:
                ; tv.reset/edb.init deliberately leave edb.dirty alone
                ; (edb.file.carve.asm L211-217: "edb.init leaves edb.dirty
                ; ... alone"), and prepare's carve tail - the code that
                ; normally clears it - runs AFTER Q4's decision. Q4 would
                ; read "Edited New file" and reject the reuse, carving
                ; beside instead (measured: the dirty last-buffer landed
                ; #2, not #1). Align the mirror with the reality the
                ; teardown just created before routing auto.
                clr     @edb.dirty
                seto    @loadbuf.pending.slot          ; case C reseed: auto route
                b       @edy_loadbuf_proceed.load
edy_loadbuf_proceed.load:
                ; Gold-parity clears (edk.act.cmdb.load.file precedent):
                clr     @edb.special.file
                clr     @tv.specmsg.ptr
                ; pending.slot holds the resolved target (digit index, or
                ; >ffff auto); pending.desc carries the descriptor pointer
                ; captured at raise (heap.top word, verified stable).
                mov     @loadbuf.pending.desc,@parm1 ; Descriptor pointer
                mov     @loadbuf.pending.slot,@parm7 ; Target slot
                seto    @loadbuf.inflight           ; In-flight marker: a failing
                                           ; load from here error-stays instead
                                           ; of re-raising (bank-8 reroute reads
                                           ; it at the prompt entry)
                
                bl      @fm.loadfile.slot           ; Generated inline-variant stub

                                           ; (@stubs bank9, mirrors stage-2a)
                ; SESSION END: the marker means "a loadbuf-routed load is
                ; IN FLIGHT" - it ends here whether the load succeeded OR
                ; diverted (fail.noslot unwinds prepare -> wrapper -> back
                ; through this point, fail_full having already run inside
                ; the farjump). Leaving it set stranded the NEXT explicit
                ; FCTN/B chord raise in the fail_full error-stay branch:
                ; cmdb.cmd survived uncleared (the staged filename lingered),
                ; the wrong hint showed, and typed digits appended to the
                ; stale name -> silent invalid parse, dead prompt (measured;
                ; only plain-open entry / cancel / init-on-entry used to
                ; clear it, so any digit-load followed by another chord
                ; raise hit this). The entry discriminator reads the marker
                ; only at ARRIVAL - before this point or deep inside the
                ; call - so clearing here cannot mask a genuine mid-session
                ; reroute.
                clr     @loadbuf.inflight

                ; Status-line dirty flag: the nested caller does not ride
                ; the classic path's post-action presentation; marking the
                ; status lines lets the idle pipeline refresh them. (edb.file
                ; .activate from here was measured to free the outgoing slot
                ; ~10 frames later - do not reintroduce.)
                seto    @fb.status.dirty
                ;---------------------------------------------------
                ; View-sync: the classic load caller terminates through
                ; edk.act.top (cursor-to-line-1 + debounce). Without the
                ; cursor step the freshly loaded buffer never paints
                ; (measured: correct tag over a blank body). Replicate
                ; just the cursor half inline and keep the return-style
                ; exit (dialog-action shape) - a full act.top tail-jump
                ; would expose the stub's farjump plumbing to the
                ; debounce stack contract. Runs on EVERY proceed path.
                ;---------------------------------------------------
                bl      @fb.cursor.top
                ; The old deferred-postclose block retired WITH the beside
                ; branch it served: since the true same-slot replace
                ; releases the target BEFORE the load, loadbuf.outgoing is
                ; re-armed (>ffff) on every path by the time control gets
                ; here, and nothing parks a slot anymore - the deferred
                ; close could never fire. The outgoing word keeps its
                ; lifecycle (init/cancel/fail_full/takeover re-arm it).
edy_loadbuf_proceed.done:
                .popregs 2

edy_loadbuf_invalid_error:
                ;=== INVALID INPUT ERROR-STAY (parse failed) ===
                ; User typed non-digit/non-'0' character at prompt
                ; Show brief error indication, keep prompt alive for retry
                
                ; For v1: simply ignore invalid input silently
                ; Future enhancement could flash error message or beep
                ; Current behavior matches many TI-BASIC dialogs where bad input just waits
                
                ; Don't change pending state — allow user to correct typing
                ; Natural return lets them try again without restarting flow
                .popregs 2

***************************************************************
* edy_loadbuf_fail_full
* In-session table-full failure: error-stay (owner option A)
***************************************************************
*  Reached from the bank-8 prepare fail.noslot reroute (the slot-8
* farjump) while loadbuf.inflight proves a loadbuf-routed load was
* in flight - in practice the bare-ENTER AUTO attempt under a full
* table (a digit target either finds a free slot or takes over, and
* the dedupe switch never allocates). The prompt SURVIVES: restore
* its scope and pane and swap the hint for the honest full-table
* message. Nothing was allocated and the pending state stays valid
* for a digit retry or F9. Never re-inits/re-raises: a silent
* re-route loop is exactly what the ruling forbids. Each retry is
* user-driven, so the cycle cannot run away on its own.
********|*****|*********************|**************************
edy_loadbuf_fail_full:
                seto    @loadbuf.pending.slot      ; back to auto (the retry shape)
                seto    @loadbuf.outgoing          ; re-arm: no deferred close
                clr     @loadbuf.confirm           ; any confirm was consumed
                li      tmp0,id.dialog.loadbuf
                mov     tmp0,@cmdb.dialog          ; keys route back to the prompt
                clr     @cmdb.paninfo
                clr     @cmdb.panmarkers
                li      tmp0,>fffe
                mov     tmp0,@parm1                ; fields: full-table hint variant
                bl      @dialog.loadbuf.fields     ; Same-bank helper: swap the hint
                bl      @dialog.loadbuf.mark       ; Repaint the surviving highlight
                                           ; (error-stay keeps the selection; guarded
                                           ; for the unselected prompt)
                bl      @pane.cmdb.show            ; Re-show: proceed hid the pane
                bl      @pane.cmdb.draw            ; before the load attempt
                bl      @pane.cursor.blink
                .popregs 3                         ; Return to the bank-8 continuation
                                                  ; (symmetric with the entry frame;
                                                  ; popregs ends in b *r11)
