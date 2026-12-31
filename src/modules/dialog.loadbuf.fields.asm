* FILE......: dialog.loadbuf.fields.asm
* Purpose...: Wire the open-into-buffer prompt's pane fields to the
*            dialog strings. Bank 9 hosts the data.dialogs scaffold
*            for the picker family, so this is where the prompt's
*            string pointers get assembled; the bank-8 machinery
*            reaches us through a rom.farjump triple (the resident
*            farjump carries the return bank - no stub-layer block
*            and no extra trampoline emission in the tight bank 8).
*
* Why not bank-local strings (seq 33b ruling): pane.cmdb.draw
* dereferences @cmdb.pan* from its OWN bank context, so the strings
* must live where every bank can read them - the SAMS dialog pages
* holding the canonical data.dialogs.asm copy (rom.dialogs2ram
* installs them at boot). Residency rules forbid further copies of
* that dataset; bank 8 therefore cannot resolve the labels itself.
*
*---------------------------------------------------------------
* Calling convention
*---------------------------------------------------------------
*  bl via hand farjump triple from the bank-8 raise sequence:
*        bl      @rom.farjump
*              data bank9.rom,vec.7,bankid
*---------------------------------------------------------------
* INPUT
* @parm1 = 0        normal raise (standard hint)
* @parm1 = >ffff    confirm-swap mode (re-point @cmdb.panhint at
*                   the confirm variant; everything else identical)
* @parm1 = >fffe    full-table error-stay variant (owner decision,
*                   option A: edy_loadbuf_fail_full re-points the
*                   hint at txt.hint.loadbuf3 while the prompt
*                   survives)
*---------------------------------------------------------------
* OUTPUT
* @cmdb.panhead / .panhint / .panhint2 / .pankeys / .keycolors set;
* the slot panel above the pane rendered (dialog.loadbuf.panel)
*---------------------------------------------------------------
* Register usage
* tmp0 only (.pushregs 0)
***************************************************************
dialog.loadbuf.fields:
        .pushregs 0                 ; Push return address and tmp0
        ;-------------------------------------------------------
        ; Fields shared by both modes
        ;-------------------------------------------------------
        li      tmp0,txt.head.loadbuf
        mov     tmp0,@cmdb.panhead         ; Header: " Load into buffer "
        li      tmp0,txt.keys.loadbuf
        mov     tmp0,@cmdb.pankeys         ; Key legend
        li      tmp0,col.keys.loadbuf
        mov     tmp0,@cmdb.keycolors       ; Colour positions for the legend
        li      tmp0,txt.ws1
        mov     tmp0,@cmdb.panhint2        ; Shared single-space string
        ;-------------------------------------------------------
        ; Mode-select hint (@parm1 read at entry, before any
        ; scratch use - the L1 post-farjump shielding rule)
        ;-------------------------------------------------------
        mov     @parm1,tmp0
        ci      tmp0,0
        jeq     dialog.loadbuf.fields.hint
        ci      tmp0,>ffff
        jeq     dialog.loadbuf.fields.confirm
        li      tmp0,txt.hint.loadbuf3     ; Full-table error-stay variant
        jmp     dialog.loadbuf.fields.set
dialog.loadbuf.fields.confirm:
        li      tmp0,txt.hint.loadbuf2     ; Confirm variant
        jmp     dialog.loadbuf.fields.set
dialog.loadbuf.fields.hint:
        li      tmp0,txt.hint.loadbuf
dialog.loadbuf.fields.set:
        mov     tmp0,@cmdb.panhint
        ;-------------------------------------------------------
        ; Slot panel (slot-panel lane): render the per-slot rows
        ; above the pane. Same-bank call; tmp0 is dead here, and
        ; the renderer preserves everything through its own frame.
        ; Runs on BOTH invoke paths (raise + confirm repaint), so
        ; the snapshot re-renders identically - slots cannot mutate
        ; while this dialog is modal (see dialog.loadbuf.panel's
        ; banner for the modality proof).
        ;-------------------------------------------------------
        bl      @dialog.loadbuf.panel
        ;-------------------------------------------------------
        ; Exit
        ;-------------------------------------------------------
        .popregs 0                  ; Pop registers and return to caller