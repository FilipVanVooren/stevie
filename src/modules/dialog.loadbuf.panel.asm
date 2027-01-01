* FILE......: dialog.loadbuf.panel.asm
* Purpose...: Slot panel for the "Load into buffer" prompt - one row per
*            file-buffer slot rendered above the command pane while the
*            picker waits for its target (slot-panel lane).
*
*            Cursor-key list navigation (nav lane, stacked on #179):
*            FCTN E/X move a visible highlight through the rows and
*            ENTER picks the highlighted slot - the File Buffers (^K)
*            mechanism mirrored onto this panel (dialog.loadbuf.move /
*            .mark / .unmark / .paint / .rowxy below copy the
*            dialog.bufs/dialog.hist vocabulary). The selection rides
*            @cmdb.dialog.var - the picker family's shared selected-row
*            field. Default-select lane (owner ruling): a FRESH raise
*            pre-highlights the FIRST FREE slot scanning 1->10, or #1
*            when every slot is occupied (dialog.loadbuf.defaultsel
*            below computes it; edk.act.cmdb.load.buf wires the raise).
*            The old ">ffff opens unselected + bare-ENTER auto-#1"
*            divergence is retired - ENTER always follows the
*            highlight. The sentinel/past-limit branches in move/mark/
*            unmark survive ONLY as disclosed-unreachable corruption
*            defence (each carries the note). Highlight rendering is
*            TAT-only (attribute memory): no row shifts, nothing
*            resizes - the #173 golden geometry stands.
*
*            Default-select lane follow-on (C2(b), owner addition):
*            the D2 'Buffer in use' confirm NAMES THE INCOMING FILE -
*            dialog.loadbuf.confirmmsg below composes
*            '<INCOMING> -> #N Buffer in use - ENTER replace F9 cancel'
*            into the tv.unsaved.msg reservation (WIP §38 third tenant,
*            see the equ.asm RAMBUF TENANT MAP row) and re-points
*            @cmdb.panhint at it. The legacy literals survive verbatim:
*            'Buffer in use' is a cross-suite detector contract
*            (confirmUp() regexes) and 'ENTER replace F9 cancel' is the
*            standing affordance wording.
*
*---------------------------------------------------------------
* Architecture (owner-approved shape, two study precedents)
*---------------------------------------------------------------
* The stage-2b prompt composition is preserved byte-for-byte: this
* module adds rendering only, hooked from dialog.loadbuf.fields so
* BOTH invoke paths (the raise sequence and the confirm repaint in
* edk.act.cmdb.load.buf) pick it up without caller-side changes.
*
*   - List placement follows the golden File Buffers geometry
*     (dialog.list.head/first in equ.asm): the list lives in the area
*     ABOVE the command pane, cleared with the same filv idiom, at
*     absolute screen rows starting at dialog.list.first - the same
*     first-list row the ^K switcher and the pickers use (owner
*     directive; the panel used to start at screen row 0). The pane
*     itself (header/hint/keys/prompt line) is never touched, so
*     pane.cmdb.draw - shared machinery - keeps working unchanged and
*     never writes a panel cell: the rows survive every full pane
*     repaint, including the confirm-mode redraw.
*   - Row formatting follows the File-Buffers list machinery (M2.2,
*     edb.file.bufrow's fixed-column discipline) rather than calling
*     bufrow itself: bufrow has no bank-9 stub (adding one means a
*     registry/vector change), and the panel's vocabulary differs by
*     design (FREE + active markers instead of the line-count and lock
*     columns). Per-slot state comes from the two bank-8 queries that
*     ALREADY have bank-9 stubs - edb.file.slotsDirty and
*     edb.file.name - so the vector delta is zero.
*
* Snapshot semantics (verified modality): slots cannot mutate while
* this dialog is modal - every proceed path dismisses the dialog and
* hides the pane before touching the table, F9 cancels, and the
* invalid-char error-stay changes nothing; the active slot and the
* dirty flags only move through those exits. Rendering is therefore
* a raise-time snapshot, re-run identically on the confirm repaint.
* The same modality makes edb.file.name's failure word unreachable on
* the in-use path (slotsDirty and name read the same table window in
* the same serialized frame); no speculative failure branch is added -
* were the invariant ever broken the worst outcome is a stale name
* field, cosmetic only; the D2 occupancy gate stays the safety net.
*
* SAMS page discipline: NONE. The compose literals live outside the
* >b000 window (this bank's image + the ram.resident region), the
* table queries map their own window internally, and pane.cmdb.draw
* maps the pages at its own entry - so this routine never touches the
* page registers, and the name copy-out reads edb.file.name's rambuf
* output directly after the query phase with nothing in between.
*
* Row layout (fixed columns inside edb.diag.rowbuf[1..78], drawn at
* column 2 like the ^K list - trailing spaces are invisible, so the
* layout needs no character counter):
*   [1]     '#'
*   [2..3]  slot number, left-aligned ("1 " / "10")
*   [4]     ' '
*   [5..64] filename, clamped to edb.diag.namemax (60); an unnamed
*           buffer shows '[New file]' (txt.newfile, the top status
*           line's string); a FREE slot shows '(free)' (txt.bufs.free
*           - the ^K list's spelling, one concept one spelling)
*   [65..66]" *" when the slot is dirty (bufrow's columns)
*   [69..74]"(here)" on the ACTIVE slot (matches the '(free)'
*           parenthesised-word house style; the mockup's notation)
* Rows run from dialog.list.first down (the golden first-list row -
* two rows of margin above, as in the File Buffers switcher), one per
* slot up to @edb.table.limit (the STEVCFG FILES cap, 1..10 -
* config-driven, never hardcoded); the worst geometry (2480: 16 rows
* above the pane) hosts the full grid without scrolling or glyph
* compaction.
*
* The shared edb.diag.rowbuf (>ada6) is reused as the row scratch:
* both consumers are strictly serialised modal dialogs and every row
* is re-filmed to spaces before use, exactly as dialog.bufs.show does
* with the same buffer.
*
* Register usage
* tmp0-tmp3 scratch (.pushregs 4 also preserves tmp4): tmp4 = slot
* index; the slot state rides the stack across edb.file.name and the
* name copy (both clobber tmp0-tmp3 - the edb.file.bufrow register-
* discipline note), re-parked around each hazard.
***************************************************************
* dialog.loadbuf.panel
* Render the slot panel above the command pane
***************************************************************
* bl  @dialog.loadbuf.panel     (same-bank, from dialog.loadbuf.fields)
*--------------------------------------------------------------
* INPUT
* none (reads @edb.table.limit, edb.slot.num, the FCB table via the
*        bank-8 queries)
*--------------------------------------------------------------
* OUTPUT
* screen rows dialog.list.first..(dialog.list.first + limit - 1)
* above the pane = the panel; @wyx restored
*--------------------------------------------------------------
* Register usage
* tmp0-tmp4
********|*****|*********************|**************************
dialog.loadbuf.panel:
        .pushregs 4                 ; Preserve tmp0-tmp4 + return address
        dect  stack
        mov   @wyx,*stack           ; Save the cursor position - drawing uses
                                    ; @wyx as scratch (the dialog.hist.show
                                    ; contract: the keyhook hands @wyx on)
        ;------------------------------------------------------
        ; Clear the area above the command buffer - the dialog.hist
        ; idiom: everything above the pane band goes, the pane itself
        ; (cmdb.rows + 1 rows at the bottom) is left to pane.cmdb.draw.
        ;------------------------------------------------------
        bl    @filv
              data vdp.sit.base,32,vdp.sit.size - ((cmdb.rows + 1) * 80)
        ;------------------------------------------------------
        ; Mirror the clear into TAT (the per-cell attribute memory).
        ; The picker's selection highlight lives ONLY here: the filv
        ; above fills pattern memory and xutst0 draws characters -
        ; neither ever addresses TAT - so without this strip every
        ; coloured cell under the raised band survives verbatim
        ; (wip-loadbufdiag REPORT.md Bug A: a 25-cell bar measured
        ; inside the dialog frame, row 3 cols 26..50 in the 3080
        ; census). Same extent as the pattern clear; the fill byte
        ; comes from the colourscheme shadow word exactly like
        ; pane.colorscheme.load's fb-area dump does (scheme-driven,
        ; never hardcoded; scheme-1 default reads ~>f4). cat.barpos
        ; retires with the bar itself: a stale position would let a
        ; later colbar.remove scribble nomarkers over the live
        ; editor (pane.filebrowser.hilight / dialog.main call sites).
        ; Runs on BOTH invoke paths (raise + confirm repaint) and is
        ; idempotent; rendering-only - the pane band keeps its own
        ; TAT via the same extent boundary the pattern clear uses.
        ;------------------------------------------------------
        li    tmp0,vdp.tat.base
        mov   @tv.color,tmp1
        srl   tmp1,8                  ; MSB to LSB (fb-area attribute)
        li    tmp2,vdp.sit.size - ((cmdb.rows + 1) * 80)
        bl    @xfilv                  ; Fill colors
                                      ; i \  tmp0 = start address
                                      ; i |  tmp1 = byte to fill
                                      ; i /  tmp2 = number of bytes to fill
        clr   @cat.barpos             ; Picker-bar bookkeeping retired
        ;------------------------------------------------------
        ; NO SAMS page management in this routine - all three reasons
        ; hold independently:
        ;   - the compose literals are NOT behind >b000 (txt.loadbuf.here
        ;     lives in this bank's image; txt.bufs.free / txt.newfile in
        ;     the ram.resident region) - no dialog-window read happens;
        ;   - the table queries map/unmap their own window internally;
        ;   - pane.cmdb.draw maps the pages at its own entry, so whatever
        ;     state this routine leaves is irrelevant to both callers.
        ;------------------------------------------------------
        clr   tmp4                  ; Slot index (row)
dialog.loadbuf.panel.loop:
        ;------------------------------------------------------
        ; Queries: slotsDirty/name walk the FCB table through their
        ; own >b000 window mapping (edb.table.asm contract).
        ;------------------------------------------------------
        mov   tmp4,@parm2           ; Slot index -> edb.file.slotsDirty
        bl    @edb.file.slotsDirty  ; bank-8 stub: >fffe free / 0 clean / >ffff dirty
        mov   @outparm1,tmp3        ; The slot state
        mov   @parm2,tmp4           ; MEASURED: the stub round trip eats tmp4 -
                                    ; reload the index from @parm2 (which the
                                    ; query path preserves) before ANY reuse
        dect  stack
        mov   tmp3,*stack           ; Parked across edb.file.name (clobbers tmp0-tmp3)
        ci    tmp3,>fffe
        jeq   dialog.loadbuf.panel.noname ; Free slot: no name to fetch
        mov   tmp4,@parm2
        bl    @edb.file.name        ; bank-8 stub: rambuf+32 = [len][name]
        mov   @parm2,tmp4           ; Same reload discipline after the second query
dialog.loadbuf.panel.noname:
        ; Clear the row to spaces first (bufrow discipline - the
        ; fixed-column layout assembles field by field).
        bl    @film
              data edb.diag.rowbuf,>20,79
        ;---- "#N " prefix (edb.file.bufrow's writer, verbatim idiom) ----
        mov   tmp4,tmp3
        inc   tmp3                  ; N = idx + 1 (1..10)
        li      tmp1,edb.diag.rowbuf+1
        li      tmp2,>2300                 ; '#'
        movb    tmp2,*tmp1
        inc     tmp1
        ci      tmp3,>000a
        jhe     dialog.loadbuf.panel.twodigits
        sla     tmp3,8
        li      tmp2,>3000                 ; '0'
        a       tmp3,tmp2                  ; tmp2 <- '0' + N
        movb    tmp2,*tmp1
        inc     tmp1
        li      tmp2,>2000                 ; ' '
        movb    tmp2,*tmp1
        jmp     dialog.loadbuf.panel.prefixdone
dialog.loadbuf.panel.twodigits:
        li      tmp2,>3100                 ; '1' (N is 10)
        movb    tmp2,*tmp1
        inc     tmp1
        ai      tmp3,-10
        sla     tmp3,8
        li      tmp2,>3000
        a       tmp3,tmp2
        movb    tmp2,*tmp1
dialog.loadbuf.panel.prefixdone:
        li      tmp1,edb.diag.rowbuf+4
        li      tmp2,>2000                 ; ' '
        movb    tmp2,*tmp1
        ;---- field select on the parked state ----
        mov   *stack+,tmp3
        ci    tmp3,>fffe
        jeq   dialog.loadbuf.panel.free
        ;------------------------------------------------------
        ; In use: filename field [5..64]. Register roles follow
        ; edb.file.bufrow EXACTLY (a divergent first draft read the
        ; length into tmp0 and lost the source pointer with it - the
        ; loop then copied from an absolute low-memory address):
        ;   tmp0 = source address, tmp1 = length -> clamp -> dst,
        ;   tmp2 = copy counter, tmp3 = char scratch.
        ; The state re-parks across the copy because the loop burns
        ; tmp0-tmp3 - the dirty test after it needs the state back.
        ;------------------------------------------------------
        dect  stack
        mov   tmp3,*stack           ; [state] across the name copy
        li    tmp0,rambuf+33        ; source chars (skip the length byte)
        li    tmp1,rambuf+32
        movb  *tmp1,tmp1
        srl   tmp1,8                     ; name length
        ci    tmp1,edb.diag.namemax
        jhe   dialog.loadbuf.panel.nameclamp
        jmp   dialog.loadbuf.panel.namecopy
dialog.loadbuf.panel.nameclamp:
        li    tmp1,edb.diag.namemax
dialog.loadbuf.panel.namecopy:
        mov   tmp1,tmp2                  ; copy counter
        li    tmp1,edb.diag.rowbuf+5     ; dst
        ci    tmp2,0
        jne   dialog.loadbuf.panel.namecopyloop
        ;---- Empty name: an unsaved New file - show txt.newfile, the
        ; same string the top status line uses (bufrow's case). ----
        li    tmp0,txt.newfile+1         ; source (skip the length byte)
        li    tmp2,txt.newfile           ; the length byte lives there
        movb  *tmp2,tmp2
        srl   tmp2,8                     ; name length
dialog.loadbuf.panel.namecopyloop:
        movb  *tmp0+,tmp3                ; char (plain byte)
        movb  tmp3,*tmp1
        inc   tmp1
        dec   tmp2
        jne   dialog.loadbuf.panel.namecopyloop
        mov   *stack+,tmp3               ; the state back for the dirty test
        ;---- dirty -> " *" at [65..66] (bufrow's columns) ----
        ci    tmp3,>ffff
        jne   dialog.loadbuf.panel.notdirty
        li    tmp1,edb.diag.rowbuf+65
        li    tmp2,>2000
        movb  tmp2,*tmp1
        inc   tmp1
        li    tmp2,>2a00                 ; '*'
        movb  tmp2,*tmp1
dialog.loadbuf.panel.notdirty:
        ;------------------------------------------------------
        ; Active slot -> "(here)" at [69..74]. edb.slot.num is the
        ; resident 1-based mirror; the active slot is always an
        ; allocated one, so a free row can never carry the marker.
        ;------------------------------------------------------
        mov   tmp4,tmp1
        inc   tmp1                       ; idx -> display number
        li    tmp0,edb.slot.num
        mov   *tmp0,tmp0
        c     tmp1,tmp0
        jne   dialog.loadbuf.panel.nohere
        li    tmp0,txt.loadbuf.here+1    ; skip the length byte
        li    tmp1,edb.diag.rowbuf+69
        li    tmp2,6
        bl    @xpym2m                    ; clobbers tmp0-tmp2; state is spent
dialog.loadbuf.panel.nohere:
        jmp   dialog.loadbuf.panel.lengthset
dialog.loadbuf.panel.free:
        ;---- "#N (free)" - txt.bufs.free, the ^K list's spelling ----
        li    tmp0,txt.bufs.free+1
        li    tmp1,edb.diag.rowbuf+5
        li    tmp2,6
        bl    @xpym2m
dialog.loadbuf.panel.lengthset:
        ;---- length byte = 78 (constant, bufrow's closer) ----
        li      tmp1,edb.diag.rowbuf
        li      tmp2,>4e00
        movb    tmp2,*tmp1
        ;------------------------------------------------------
        ; Show the row: screen row = dialog.list.first + slot index
        ; (the golden first-list row - the dialog.bufs.show /
        ; dialog.hist.show idiom), column 2. xutst0 leaves @wyx past
        ; the row - recomputed every pass, so no restore is needed
        ; here.
        ;------------------------------------------------------
        mov   tmp4,tmp0
        ai    tmp0,dialog.list.first   ; Shared first-list row (equ.asm)
        sla   tmp0,8                    ; Row in the MSB of the YX position
        ori   tmp0,2                    ; One column inside the pane
        mov   tmp0,@wyx                 ; Set cursor position
        li    tmp1,edb.diag.rowbuf
        bl    @xutst0                   ; Display the row
        inc   tmp4                      ; Next slot
        mov   @edb.table.limit,tmp0     ; Rows shown = the FILES cap (config-
        c     tmp4,tmp0                 ; driven; C-compare, jlt = tmp4 < limit)
        jlt   dialog.loadbuf.panel.reloop ; range relay below - the loop-back
                                          ; grew past the short-branch range
                                          ; (the dialog.bufs.key.f9 wall)
        ;------------------------------------------------------
        ; Exit - the dialog pages stay ON (both callers follow with
        ; pane.cmdb.draw, which maps them at its entry; documented
        ; above). Restore the caller's cursor position.
        ;------------------------------------------------------
        mov   *stack+,@wyx
        .popregs 4                      ; Pop registers and return to caller

        ;------------------------------------------------------
        ; Range relay - sits below the routine's exit, off every
        ; fall-through path: the jlt stays short and the b @ here
        ; carries the long distance back to the loop head.
        ;------------------------------------------------------
dialog.loadbuf.panel.reloop:
        b     @dialog.loadbuf.panel.loop

***************************************************************
* List-navigation helpers (nav lane) - the File Buffers mechanism
* mirrored: dialog.bufs.move wraps at both ends over the same row
* bound (@edb.table.limit), and mark/unmark/paint/rowxy copy the
* dialog.hist/dialog.bufs colour-bar idiom cell-for-cell (same tv.color
* vocabulary: low byte = the bar, swpb = the normal-row attribute that
* matches this panel's strip-cleared background, fill extent col 1 ..
* width over TAT only - pattern memory is never touched, so the rows
* cannot shift or resize).
***************************************************************
dialog.loadbuf.width   equ  78          ; Bar fill width - the dialog.bufs.width vocabulary

***************************************************************
* dialog.loadbuf.move
* Select the previous or next slot row of the panel
***************************************************************
* bl  @dialog.loadbuf.move
*--------------------------------------------------------------
* INPUT
* @parm1 = >0000 select the previous row, >ffff the next one
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
*--------------------------------------------------------------
* Notes
* Wraps around at both ends, like dialog.bufs.move.
* SENTINEL DISPOSITION (default-select lane): the fresh raise now
* pre-selects (dialog.loadbuf.defaultsel), so @cmdb.dialog.var is
* always a valid row while this prompt is modal and the .fresh
* branch below is UNREACHABLE DEFENCE - kept because a sane
* walk-in-from-either-end fallback costs fewer bytes than the crash
* surface a corrupted selection word would open in rowxy/paint.
********|*****|*********************|**************************
dialog.loadbuf.move:
        .pushregs 3
        mov   @cmdb.dialog.var,tmp1 ; Current row (>ffff = none yet)
        ci    tmp1,>ffff
        jeq   dialog.loadbuf.move.fresh ; Nothing marked - no bar to lift
        bl    @dialog.loadbuf.unmark ; Normal colors again
        mov   @parm1,tmp2           ; Direction of the move
        jne   dialog.loadbuf.move.down
        dec   tmp1                  ; One row up
        ci    tmp1,0                ; Above the top of the list?
        jlt   dialog.loadbuf.move.wrap ; Yes, wrap around (the
        b     @dialog.loadbuf.move.set ; dialog.bufs.move idiom)
dialog.loadbuf.move.wrap:
        mov   @edb.table.limit,tmp1 ; Last selectable row = limit-1
        dec   tmp1
        b     @dialog.loadbuf.move.set
dialog.loadbuf.move.down:
        inc   tmp1                  ; One row down
        mov   @edb.table.limit,tmp0 ; Past the last shown slot? (tmp0 free here)
        c     tmp1,tmp0             ; C-compare: jlt = tmp1 < limit
        jlt   dialog.loadbuf.move.set ; No, keep the new row
        clr   tmp1                  ; Yes, continue at the first slot
dialog.loadbuf.move.fresh:
        ; The sentinel start: DOWN enters at the first row, UP at the
        ; last (the wrap treats "none" as one step beyond each end).
        mov   @parm1,tmp2
        jne   dialog.loadbuf.move.fresh.down
        mov   @edb.table.limit,tmp1
        dec   tmp1
        b     @dialog.loadbuf.move.set
dialog.loadbuf.move.fresh.down:
        clr   tmp1
dialog.loadbuf.move.set:
        mov   tmp1,@cmdb.dialog.var ; Selected row
        bl    @dialog.loadbuf.mark  ; Color bar on the new row
        .popregs 3                  ; Pop registers and return to caller

***************************************************************
* dialog.loadbuf.mark
* Color bar on the selected row
***************************************************************
* bl  @dialog.loadbuf.mark
*--------------------------------------------------------------
* INPUT
* @cmdb.dialog.var = Selected row (base 0); >ffff / >= limit = none
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp3
*--------------------------------------------------------------
* Notes
* Guarded: the repaint callers (the confirm swap and the error-stay
* reroute in edk.act.cmdb.load.buf) run on EVERY prompt path, and the
* raise path marks right after the panel render - the sentinel/past-cap
* check makes mark idempotent AND keeps a corrupted selection word from
* painting a bar BELOW the pane rows (rowxy would address pane chrome).
* Under the default-select invariant the guard's negative path is
* UNREACHABLE DEFENCE. The dialog.bufs.mark shape otherwise.
********|*****|*********************|**************************
dialog.loadbuf.mark:
        .pushregs 3
        dect  stack
        mov   @wyx,*stack           ; Save the caller's cursor position
        mov   @cmdb.dialog.var,tmp0 ; Selection guard: no bar while
        c     @edb.table.limit,tmp0 ; unselected (sentinel) or past the
        jle   dialog.loadbuf.mark.done ; cap (bufs idiom: jle = sel >= limit)
        bl    @dialog.loadbuf.rowxy ; Cursor position of the selected row
        mov   @tv.color,tmp3        ; Color combination (low byte is the bar)
        bl    @dialog.loadbuf.paint ; Paint the row
dialog.loadbuf.mark.done:
        mov   *stack+,@wyx          ; Restore the caller's cursor position
        .popregs 3                  ; Pop registers and return to caller

***************************************************************
* dialog.loadbuf.unmark
* Remove the color bar from the selected row
***************************************************************
* bl  @dialog.loadbuf.unmark
*--------------------------------------------------------------
* INPUT
* @cmdb.dialog.var = Selected row (base 0)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp3
********|*****|*********************|**************************
dialog.loadbuf.unmark:
        .pushregs 3
        dect  stack
        mov   @wyx,*stack           ; Save the caller's cursor position
        mov   @cmdb.dialog.var,tmp0 ; Same guard as mark: past-cap / sentinel
        c     @edb.table.limit,tmp0 ; is unreachable defence under the
        jle   dialog.loadbuf.unmark.done ; default-select invariant
        bl    @dialog.loadbuf.rowxy ; Cursor position of the selected row
        mov   @tv.color,tmp3        ; Color combination
        swpb  tmp3                  ; Swap to the colors of a normal row
        bl    @dialog.loadbuf.paint ; Paint the row
dialog.loadbuf.unmark.done:
        mov   *stack+,@wyx          ; Restore the caller's cursor position
        .popregs 3                  ; Pop registers and return to caller

***************************************************************
* dialog.loadbuf.paint
* Paint one row - entered from mark and unmark (dialog.hist's
* shared-body shape, minus its pop contract: each caller restores
* and pops its own frame, which keeps the guards above local)
***************************************************************
* @wyx = Position of the row, tmp3 = color combination
*--------------------------------------------------------------
* Notes
* Its OWN register frame (.pushregs 0): the two internal BLs leave
* R11 pointing at whatever instruction follows them - a bare
* 'b *r11' tail after bl @xfilv would jump INTO ITSELF (measured:
* the CPU pinned at that instruction, every later key dead). The
* frame restores the caller's R11 before returning, the way
* dialog.hist's shared paint body does through its POPREGS.
********|*****|*********************|**************************
dialog.loadbuf.paint:
        .pushregs 0                 ; Save the caller's R11 across the BLs
        bl    @yx2pnt               ; Get VDP PNT address for current YX pos.
                                    ; \ i  @wyx = Cursor position
                                    ; / o  tmp0 = VDP target address
        ai    tmp0,vdp.tat.base     ; Position in the color table
        mov   tmp3,tmp1             ; Color combination (low byte is used)
        li    tmp2,dialog.loadbuf.width+1
                                    ; One row plus the column on the left
        bl    @xfilv                ; Fill colors
                                    ; i \  tmp0 = Start address in VDP memory
                                    ; i |  tmp1 = Byte to fill with
                                    ; i /  tmp2 = Number of bytes to fill
        .popregs 0                  ; Restore R11 and return to mark/unmark

***************************************************************
* dialog.loadbuf.rowxy
* Screen position of the selected row
***************************************************************
* bl  @dialog.loadbuf.rowxy
*--------------------------------------------------------------
* INPUT
* @cmdb.dialog.var = Selected row (base 0)
*--------------------------------------------------------------
* OUTPUT
* @wyx = Position of that row
*--------------------------------------------------------------
* Register usage
* tmp0
********|*****|*********************|**************************
dialog.loadbuf.rowxy:
        mov   @cmdb.dialog.var,tmp0 ; Selected row
        ai    tmp0,dialog.list.first ; Golden first-list row (equ.asm) -
                                    ; the bar tracks the rendered rows and
                                    ; nothing moves
        sla   tmp0,8                ; Row in the MSB of the YX position
        ori   tmp0,1                ; First column of the bar span (col 0
                                    ; stays margin, the dialog.bufs.paint
                                    ; extent)
        mov   tmp0,@wyx             ; Set cursor position
        b     *r11                  ; Return to caller

***************************************************************
* dialog.loadbuf.defaultsel
* Compute the fresh-raise default highlight (owner default-select
* ruling): the FIRST FREE slot scanning 1->limit, or row #1 when
* every slot is occupied
***************************************************************
* bl  @dialog.loadbuf.defaultsel
*--------------------------------------------------------------
* INPUT
* none (reads @edb.table.limit; occupancy comes from the same
*        bank-8 slotsDirty query the render loop uses)
*--------------------------------------------------------------
* OUTPUT
* @cmdb.dialog.var = the default selected row (base 0). NO paint - the
*        caller marks AFTER the panel render: the render strip-clears
*        TAT, so an earlier bar would be wiped.
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1 (.pushregs 2)
*--------------------------------------------------------------
* Notes
* Occupancy source: edb.file.slotsDirty (farjump: bank 8, slot 22 -
* already REGISTERED in the vector registry, zero delta). No native
* FCB-table window mapping exists for bank 9 (the table enter/exit
* pair is bank-8-private), and adding a stub would touch
* build/vector-registry.txt - the existing registered stub is the
* brief-preferred route. Stub-result
* stability in this exact modal context is pinned by the committed
* suite cross-checking the computed selection against the white-box
* FCB state word across boot-empty, partial-fill and full-table
* states. Call discipline copied verbatim from the render loop:
* the slot index lives in @parm2 (it SURVIVES the stub round trip;
* scratch registers do NOT - measured, see the loop's tmp4 note),
* and the state is read from @outparm1 immediately after each call
* with nothing in between that could clobber it. The active-slot
* resident-dirty exception inside slotsDirty colors only the
* dirty-vs-clean split - the FREE verdict (>fffe) comes from the
* edb.fcb.state word, the same one the white-box oracle reads.
* Context parity: this runs inside the very raise flow whose
* fields -> panel render has called slotsDirty + edb.file.name per
* row since #179/#180 shipped - no new framed-hop exposure.
********|*****|*********************|**************************
dialog.loadbuf.defaultsel:
        .pushregs 2                 ; Preserve R11 + tmp0-tmp2
        clr     @parm2              ; Scan starts at slot 0 (#1)
dialog.loadbuf.defaultsel.loop:
        bl      @edb.file.slotsDirty ; i @parm2 = slot; o @outparm1 state
        mov     @outparm1,tmp1      ; State, read IMMEDIATELY after the call
        ci      tmp1,>fffe
        jeq     dialog.loadbuf.defaultsel.set ; First free slot wins - the
                                              ; INDEX rides @parm2, NOT the
                                              ; state word (>fffe is the
                                              ; FREE MARKER, not a row!)
        inc     @parm2              ; The index survived the round trip
        mov     @edb.table.limit,tmp0
        c       @parm2,tmp0         ; C-compare: jlt = @parm2 < limit
        jlt     dialog.loadbuf.defaultsel.loop
        clr     @parm2              ; Scan exhausted: every slot occupied ->
                                    ; row #1 (owner ruling)
dialog.loadbuf.defaultsel.set:
        mov     @parm2,@cmdb.dialog.var
        .popregs 2                  ; Restore and return

***************************************************************
* dialog.loadbuf.confirmmsg
* Compose the D2 confirm sentence naming the INCOMING file
* (owner addition C2(b)):
*   '<INCOMING> -> #N Buffer in use - ENTER replace F9 cancel'
* where <INCOMING> is the staged path from the raise-context
* carrier (@loadbuf.pending.desc -> heap.top [len][path]), clamped
* by the pin-locked rule: over 26 chars it renders first-26 + '..'
* (honest visible marker, never overflow).
***************************************************************
* bl  @dialog.loadbuf.confirmmsg
*--------------------------------------------------------------
* INPUT
* @loadbuf.pending.desc = staged descriptor ([len][path])
* @loadbuf.pending.slot = target slot index (0-based)
*--------------------------------------------------------------
* OUTPUT
* [len][sentence] at tv.unsaved.msg; @cmdb.panhint -> it.
* DEFENSIVE (disclosed): a zero-length stage skips composition and
* leaves fields' static >ffff hint standing - user paths cannot
* produce an empty stage (both raisers guard), so the branch is
* unreachable-defence, not a UX state.
*--------------------------------------------------------------
* Register usage
* tmp0-tmp4 (.pushregs 4). The compose cursor advances in tmp1;
* the length byte is written LAST, reconstructed term-by-term from
* the same stable words the phases consume (the dialog.unsaved
* "length derived at exit" discipline - no carry-prone arithmetic
* mid-stream). Copies are BYTE loops in the panel's own
* namecopyloop idiom: immune to the word/parity hazard classes the
* pair-copy loops and tpl.* even-pin rituals exist for, because
* the sources here are stria/heap bytes read one at a time.
*--------------------------------------------------------------
* Notes
* Destination: tv.unsaved.msg (rambuf+120..255) is the sanctioned
* stable compose store - pane.cmdb.draw stages padded rows through
* rambuf BASE (+0..75) while reading pan* pointers, so anything in
* the +32 compose area gets eaten by its own renderer (WIP §38 P1).
* Modality: the reservation's tenants are temporally exclusive -
* the loadbuf dialog scope owns every key while its confirm is up,
* so the quit/unsaved flows cannot compose here concurrently (see
* the equ.asm tenant-map row).
********|*****|*********************|**************************
dialog.loadbuf.confirmmsg:
        .pushregs 4                 ; Preserve R11 + tmp0-tmp4
        ;-------------------------------------------------------
        ; Staged carrier: pending.desc -> heap.top [len][path].
        ; Zero length -> skip (defensive, see banner). The guards
        ; branch to the LOCAL popret trampoline (short-range safe)
        ; and the live path bypasses it with the long b @ - the
        ; documented range-relay discipline, since the normal
        ; epilogue sits a full routine away.
        ;-------------------------------------------------------
        mov     @loadbuf.pending.desc,tmp0
        ci      tmp0,0
        jeq     dialog.loadbuf.confirmmsg.popret
        movb    *tmp0,tmp4          ; length byte (MOVB high half)
        srl     tmp4,8              ; tmp4 = plain staged length
        jeq     dialog.loadbuf.confirmmsg.popret
        b       @dialog.loadbuf.confirmmsg.stageok
dialog.loadbuf.confirmmsg.popret:   ; disclosed-defensive exit: nothing staged
        .popregs 4                  ; the static >ffff hint stands
dialog.loadbuf.confirmmsg.stageok:
        ;-------------------------------------------------------
        ; Name field: copy min(len,26) chars from the carrier.
        ; tmp0 = src, tmp1 = dst cursor, tmp2 = counter,
        ; tmp3 = char scratch; tmp4 (len) survives the loop -
        ; the clamp re-test below depends on it.
        ;-------------------------------------------------------
        mov     tmp4,tmp2           ; candidate count = len
        ci      tmp4,>001a          ; vs the 26 ceiling
        jle     dialog.loadbuf.confirmmsg.docopysetup ; fits whole: keep len
        li      tmp2,>001a          ; clamped: copy exactly 26
dialog.loadbuf.confirmmsg.docopysetup:
        mov     @loadbuf.pending.desc,tmp0
        ai      tmp0,1              ; source chars past the length byte
        li      tmp1,tv.unsaved.msg+1 ; dst (msg[0] takes the length byte LAST)
        ; LOOP HEAD ON THE FIRST BODY INSTRUCTION - the label must NOT sit
        ; above the src/dst setup: a loop-back that re-runs the setup resets
        ; src and cursor every iteration and rewrites one cell forever
        ; (MEASURED: the composed sentence carried a single character while
        ; the length term still counted the full name - probe-c2-msg2.cjs).
        ; The panel's namecopyloop keeps its label on the movb for the same
        ; reason.
dialog.loadbuf.confirmmsg.docopy:
        movb    *tmp0+,tmp3
        movb    tmp3,*tmp1
        inc     tmp1
        dec     tmp2
        jne     dialog.loadbuf.confirmmsg.docopy
        ;---- clamp marker: '..' only when the ceiling cut in ----
        ci      tmp4,>001a
        jle     dialog.loadbuf.confirmmsg.arrow
        li      tmp3,>2e00          ; '.' packed high (movb stores it)
        movb    tmp3,*tmp1
        inc     tmp1
        movb    tmp3,*tmp1
        inc     tmp1
        ;-------------------------------------------------------
        ; Arrow separator: ' -> #' (verbatim template below)
        ;-------------------------------------------------------
dialog.loadbuf.confirmmsg.arrow:
        li      tmp0,tpl.confirm.arrow+1
        li      tmp2,confirm.arrow.len
dialog.loadbuf.confirmmsg.arrowloop:
        movb    *tmp0+,tmp3
        movb    tmp3,*tmp1
        inc     tmp1
        dec     tmp2
        jne     dialog.loadbuf.confirmmsg.arrowloop
        ;-------------------------------------------------------
        ; Slot number: N = pending.slot + 1 rendered 1..10 -
        ; the panel prefix writer's idiom verbatim (the '#N ' field
        ; in panel.loop). A corrupt selection word riding the
        ; disclosed-unreachable defence path would render its own
        ; garbage here; no extra guard is added for it.
        ;-------------------------------------------------------
        mov     @loadbuf.pending.slot,tmp0
        inc     tmp0                ; N (1-based)
        ci      tmp0,>000a
        jhe     dialog.loadbuf.confirmmsg.twodigits
        sla     tmp0,8
        li      tmp3,>3000          ; '0'
        a       tmp0,tmp3           ; tmp3 <- '0' + N (high-half char math)
        movb    tmp3,*tmp1
        inc     tmp1
        b       @dialog.loadbuf.confirmmsg.tailphase
dialog.loadbuf.confirmmsg.twodigits:
        li      tmp3,>3100          ; '1' (N is 10)
        movb    tmp3,*tmp1
        inc     tmp1
        ai      tmp0,-10
        sla     tmp0,8
        li      tmp3,>3000
        a       tmp0,tmp3
        movb    tmp3,*tmp1
        inc     tmp1
        ;-------------------------------------------------------
        ; Legacy tail: ' Buffer in use - ENTER replace F9 cancel'
        ; - the txt.hint.loadbuf2 wording VERBATIM with a leading
        ; space, so the composed sentence ends with the exact
        ; string every detector regex and the standing affordance
        ; wording know. Local copy (not a data.dialogs reference):
        ; reading the SAMS-page stria would depend on transient
        ; >b000 mapping state at confirm time; the renderer-private
        ; literal keeps the residency rule clean (literals-block
        ; note below).
        ;-------------------------------------------------------
dialog.loadbuf.confirmmsg.tailphase:
        li      tmp0,tpl.confirm.tail+1
        li      tmp2,confirm.tail.len
dialog.loadbuf.confirmmsg.tailloop:
        movb    *tmp0+,tmp3
        movb    tmp3,*tmp1
        inc     tmp1
        dec     tmp2
        jne     dialog.loadbuf.confirmmsg.tailloop
        ;-------------------------------------------------------
        ; Length byte LAST, term-by-term (mirrors the phase order
        ; above; the pin in loadbuf-nav.test.cjs locks the rendered
        ; result against drift between the two):
        ;   field = 28 when clamped else len | arrow 5 | digits 1-2 | tail 40
        ;-------------------------------------------------------
        mov     tmp4,tmp0           ; start from the staged length
        ci      tmp4,>001a
        jle     dialog.loadbuf.confirmmsg.lenfield
        li      tmp0,>001c          ; 28 = 26 copied + 2 marker
dialog.loadbuf.confirmmsg.lenfield:
        ai      tmp0,confirm.arrow.len
        mov     @loadbuf.pending.slot,tmp3
        inc     tmp3                ; N
        ci      tmp3,>000a
        jlt     dialog.loadbuf.confirmmsg.lendigit
        ai      tmp0,2              ; two digits (N == 10)
        jmp     dialog.loadbuf.confirmmsg.lendone
dialog.loadbuf.confirmmsg.lendigit:
        ai      tmp0,1              ; one digit
dialog.loadbuf.confirmmsg.lendone:
        ai      tmp0,confirm.tail.len
        sla     tmp0,8              ; MSB-aligned for the movb store
        li      tmp1,tv.unsaved.msg
        movb    tmp0,*tmp1          ; [len] covers the sentence
        mov     tmp1,@cmdb.panhint  ; the drawer reads the composed sentence
dialog.loadbuf.confirmmsg.done:
        .popregs 4                  ; Restore and return

***************************************************************
* Panel-local literals
***************************************************************
* Read only by this bank-9 renderer (no cross-bank drawer ever
* dereferences them), so they live here rather than on the SAMS
* dialog pages - the seq 33b residency rule binds strings handed
* through @cmdb.pan* pointers, not renderer-private stria.
* '(free)' is NOT duplicated: txt.bufs.free (data.strings, resolved
* in every bank image) keeps the one spelling of that concept.
* The confirmmsg templates follow the same rule: the COMPOSED
* sentence (what panhint points at) lives in common RAM
* (tv.unsaved.msg); these stria are consumed by the bank-9 composer
* alone. tpl.confirm.tail intentionally mirrors txt.hint.loadbuf2
* verbatim (plus a leading space) - change one, change both, or the
* detector contract and the affordance wording drift apart.
***************************************************************
txt.loadbuf.here    stri '(here)'
confirm.arrow.len   equ  5                      ; ' -> #'
confirm.tail.len    equ  40                     ; ' Buffer in use - ENTER replace F9 cancel'
tpl.confirm.arrow   stri ' -> #'
tpl.confirm.tail    stri ' Buffer in use - ENTER replace F9 cancel'