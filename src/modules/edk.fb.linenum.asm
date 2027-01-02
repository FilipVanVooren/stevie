* FILE......: edk.fb.linenum.asm
* Purpose...: Toggle line numbers in the editor pane

***************************************************************
* edk.act.toggle.linenum
* Toggle line numbers in the editor pane
***************************************************************
* b   @edk.act.toggle.linenum
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0
*--------------------------------------------------------------
* Notes
* The toggle is reached from the "Shortcuts" menu, so it takes
* the same actions as when hiding the CMDB - the menu's panel
* yields to the editor. Unlike the ruler, the gutter does not
* consume a row of the frame buffer, so there is no overflow
* check on the bottom row. The setting survives a reboot through
* the settings file (LINENUM, see data.cfg.asm).
********|*****|*********************|**************************
edk.act.toggle.linenum:
        ;------------------------------------------------------
        ; CYCLE-CHORD DIVERSION (cycle-chord fast-follow lane, Jan-2
        ; owner ratification). While the split is ENGAGED and the chord
        ; arrives editor-focused, dialog-free and overlay-free, this
        ; action's role is DISPLACED: tail into the bank-9 contextual
        ; cycle dispatcher (registry stub -> split.cycle.key) instead.
        ; Every other context -- mode 0, dialogs (replace-walk skip wins
        ; upstream by map precedence anyway), overlays, the Shortcuts-
        ; menu consumer of this same action -- falls through to the
        ; shipped body byte-for-byte unchanged. Design note (measured,
        ; disclosed): the decision lives HERE, not in the keymap record,
        ; because the shipped handler is TAIL-FORM (its exit branches
        ; onward into the keyscan-hook/editor-main chain); a cross-bank
        ; detour arranged OUTSIDE the handler left stack/context residue
        ; (two build iterations proved it: toggle parity broke, overlay
        ; chord crashed). A tail taken BEFORE any prologue keeps the
        ; native path pristine and the cycle path on the proven
        ; action-hop contract (identical shape to save.all et al).
        ; Scratch discipline: tmp0 only -- the shipped body saves and
        ; restores tmp0 around its own work, so action-context tmp0
        ; clobbering is the established norm for this entry.
        ;------------------------------------------------------
        mov   @tv.split.mode,tmp0
        jeq   edk.act.toggle.linenum.prologue ; split off: native gutter role
        mov   @cmdb.dialog,tmp0
        jne   edk.act.toggle.linenum.prologue ; a dialog owns its keys (T2)
        abs   @tv.error.visible
        jne   edk.act.toggle.linenum.prologue ; overlay up: native (G2 lineage;
                                            ; cyclechord T2b proved the need)
        mov   @tv.pane.focus,tmp0
        ci    tmp0,pane.focus.fb
        jne   edk.act.toggle.linenum.prologue ; non-editor consumer: native
        b     @edk.act.split.cycle          ; TAIL: the cycle owns this chord
edk.act.toggle.linenum.prologue:
        dect  stack
        mov   tmp0,*stack           ; Push tmp0
        dect  stack
        mov   @wyx,*stack           ; Push cursor YX. pane.cmdb.hide below
                                    ; repositions it from cmdb.fb.yxsave,
                                    ; which is stale when toggling from the
                                    ; editor, so the cursor task it schedules
                                    ; would draw at the wrong row
        mov   @tv.linenum.visible,tmp0
        jeq   edk.act.toggle.linenum.on
        ;------------------------------------------------------
        ; Turn line numbers off
        ;------------------------------------------------------
        clr   @tv.linenum.visible
        jmp   edk.act.toggle.linenum.fb
        ;------------------------------------------------------
        ; Turn line numbers on
        ;------------------------------------------------------
edk.act.toggle.linenum.on:
        seto  @tv.linenum.visible
        ;------------------------------------------------------
        ; Update the editor pane
        ;------------------------------------------------------
edk.act.toggle.linenum.fb:
        seto  @fb.dirty             ; Screen refresh necessary
        bl    @pane.cmdb.hide       ; Same actions as when hiding CMDB
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
edk.act.toggle.linenum.exit:
        mov   *stack+,@wyx          ; Restore cursor YX
        mov   *stack+,tmp0          ; Restore tmp0
        b     @edkey.keyscan.hook.debounce; Back to editor main