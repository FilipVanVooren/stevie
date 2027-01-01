* FILE......: dialog.loadbuf.panel.asm
* Purpose...: Slot panel for the "Load into buffer" prompt - one row per
*            file-buffer slot rendered above the command pane while the
*            picker waits for its target (slot-panel lane).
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
* Panel-local literals
***************************************************************
* Read only by this bank-9 renderer (no cross-bank drawer ever
* dereferences them), so they live here rather than on the SAMS
* dialog pages - the seq 33b residency rule binds strings handed
* through @cmdb.pan* pointers, not renderer-private stria.
* '(free)' is NOT duplicated: txt.bufs.free (data.strings, resolved
* in every bank image) keeps the one spelling of that concept.
***************************************************************
txt.loadbuf.here    stri '(here)'