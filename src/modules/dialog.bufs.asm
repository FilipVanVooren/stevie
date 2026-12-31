* FILE......: dialog.bufs.asm
* Purpose...: Dialog "File Buffers" - list the open editor buffers, switch between them

* The buffer-list switcher 
* One row per openable slot - the count follows edb.table.limit (the
* STEVCFG FILES cap, 1..10), so a lower cap shows fewer rows; the
* slot numbers stay a stable reference within the cap, and free
* slots show "(free)". Rows come from edb.file.bufrow (bank 8), which
* formats one fixed-column row into edb.diag.rowbuf at a time.
*
* The dialog strings (header, columns, hint, keys) live on the SAMS
* dialog pages (>b000), so dialog.bufs maps the pages and the pane
* draw / header / rule read them. The rows then format through the
* FCB table window (edb.file.bufrow), and a table remap + shadow
* restore would clobber the dialog pages (edb.table.asm's contract) -
* so show turns the pages OFF before the rows run. Everything after
* that point works from RAM: the rows from edb.diag.rowbuf (their
* '(free)' suffix is a RAM string in data.strings.asm, not a
* dialog-page string), the footer from rambuf+24 - with its
* 'SAMS free:' / 'pages' text likewise RAM strings.
*
* rambuf[0..23] is reserved as scratch: tv.uint16.unpack hands
* rambuf to mknum as its digit buffer (pane.topline does the same,
* and fb.linenum documents "mknum formats its digits at rambuf+0"),
* so the footer string lives at rambuf+24.
*
* The dialog ID is >= 100 (id.dialog.bufs = 109): no input prompt,
* no characters buffered (equ.asm's range), and SPACE closes the
* dialog (edkey.key.process). ENTER is dialog-scoped and acts on the
* selected row directly: an IN-USE slot switches to it through the
* pure edb.file.activate (§3.6 - no reload, no dirty prompt); a FREE
* slot yields as a New file through edb.file.prepare's target path
* (bank 8, WIP §15); a slot past the FILES cap stays silent, like a
* digit over it.
*
* Digit keys 1-9 and 0 (= #10) address that slot (Q10): one
* dialog-scoped keymap action per digit, all dispatching on
* @keycode1 in dialog.bufs.key. A digit switches straight away:
* an IN-USE slot rides the ENTER path (clear the ID, hide the
* pane, edb.file.activate); a FREE slot yields as a New file:
* the digit leaves the dialog and releases the slot through
* edb.file.prepare's target path (bank 8, WIP §15), which runs the
* identical carve tail the open flow uses, snapshotting the outgoing
* buffer first. A digit above the FILES cap stays silent, like the
* Ctrl+digit chords. F9 closes the dialog.

*---------------------------------------------------------------
* Rows of the buffer pane (the area above the command buffer)
*---------------------------------------------------------------
* The golden geometry: dialog.list.head/first (equ.asm) carry this
* module's original placement so the picker family (dialog.hist,
* dialog.loadbuf.panel) lands its lists on the same rows.
dialog.bufs.head    equ  dialog.list.head    ; Column header (row 2, two rows of margin)
dialog.bufs.first   equ  dialog.list.first   ; First slot row (head + 2: header, rule)
dialog.bufs.width   equ  78          ; Rule / color bar width (full 80-col screen)

***************************************************************
* dialog.bufs
* Open Dialog "File Buffers"
***************************************************************
* bl  @dialog.bufs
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
********|*****|*********************|**************************
dialog.bufs:
        .pushregs 0
        ;------------------------------------------------------
        ; WIP §24: refresh the ACTIVE slot's snapshot before any
        ; row renders - bufrow reads the FCB image, and while a
        ; slot is active the live state (typed row, dirty, locked,
        ; line count) lives in the resident structures. Runs
        ; first, before the dialog pages map: the save remaps
        ; >b000 and its shadow restore would clobber mapped dialog
        ; strings. Covers the list and the quit-confirm mode alike
        ; (both enter through here).
        ;------------------------------------------------------
        bl    @edb.file.syncactive
        ;------------------------------------------------------
        ; The dialog strings live on the SAMS dialog pages (the
        ; >b000 window), so they must be mapped while they are
        ; read - pane.cmdb.draw turns them off again, and
        ; dialog.bufs.show turns them back on for the header and
        ; then off again before the rows (which use the >b000
        ; table window - see show).
        ;------------------------------------------------------
        bl    @mem.sams.dialogs.on  ; Turn on SAMS pages #2 (>b000) and #3 (>c000)

        ;------------------------------------------------------
        ; Quit-confirm mode? The quit gate (edk.act.quit.raise)
        ; sets dialog.quitmode before the call (WIP §17.5), and the
        ; retry re-raise (edk.act.quit.enter) sets the quitretry
        ; marker: draw the "Unsaved changes" dialog - the same ten
        ; slot rows, dirty ones marked - instead of the buffer
        ; switcher. The buffer-list keymap path never sets the
        ; flag, so it reads 0 there - and THIS routine consumes the
        ; flag below: the show-trampoline callers tail-exit into the
        ; keyhook, so a caller-side post-call clear never runs and a
        ; leaked mode would redraw the quit confirm over every later
        ; buffer-list open (documented contract: the list path reads 0).
        ;------------------------------------------------------
        mov   @dialog.quitmode,tmp0
        ci    tmp0,0
        jeq   dialog.bufs.list
        dect  stack
        mov   tmp0,*stack               ; [mode] for the explainer select
        li    tmp0,id.dialog.quit
        mov   tmp0,@cmdb.dialog
        li    tmp0,txt.head.unsaved
        mov   tmp0,@cmdb.panhead
        ;---- Item B1 (user fix round 2026-12-29): slot-numbers prompt ----
        ; The gate set dialog.quitmode around this call, so dirty.list
        ; diverts to its private quit writer: wrapper "Unsaved changes
        ; in slot " + "#N, #M, ..." numbers ONLY, never filenames (new
        ; or unnamed buffers exist; the rows carry identity work). Copy
        ; out to the tv.unsaved.msg reservation first - the drawer
        ; stages padded rows through rambuf BASE while reading paninfo,
        ; so a paninfo pointing into the compose area gets eaten by its
        ; own renderer (WIP §38 P1 lesson). Count 0 keeps the line
        ; empty (defensive: the gate checks dirtiness first).
        bl    @edb.file.dirty.list  ; existing bank-8 stub (registry vec 24)
        mov   @outparm1,tmp0
        ;---- Explainer select + flag consumption (quit-dialog UX round) ----
        ; A RETRY raise (marker = dialog.quitretry) swaps the save
        ; invitation - ENTER already ran, nothing savable is left - for
        ; the manual-handling instruction naming the unsavable leftovers
        ; and the two ways out. First raises carry the gate's seto
        ; (>ffff), which never equals the marker. dirty.list above was
        ; the flag's last reader (it branches on it for the numbers-
        ; only form), so the flag is consumed HERE instead of being
        ; left for the caller - see the branch-head comment for the
        ; leak class this closes. The selected sentence rides the HINT
        ; row (@cmdb.panhint, botrow-2) - the quit-polish round moved
        ; it down one row when the shortcut string took the bottom
        ; status-line keys slot (house composition, see the common
        ; block below); panhint2 stays clear like every neighbor.
        mov   *stack,tmp1              ; [mode]
        ci    tmp1,dialog.quitretry
        jeq   dialog.bufs.quit.explain.manual
        li    tmp1,txt.quit.explain
        b     @dialog.bufs.quit.explain.done
dialog.bufs.quit.explain.manual:
        li    tmp1,txt.quit.explain.manual
dialog.bufs.quit.explain.done:
        mov   tmp1,@cmdb.panhint
        clr   @dialog.quitmode
        ai    stack,2                   ; pop [mode] - balance
        ci    tmp0,0                    ; re-establish the count flags: the
                                        ; select block's CI/AI clobbered the
                                        ; ones dirty.list left behind, and the
                                        ; noinfo jump below keys off count==0
                                        ; (the gate can raise with a zero
                                        ; table count when only the resident
                                        ; dirty flag disagrees)
        jeq   dialog.bufs.quit.noinfo
        ; Sentence = wrapper (bank-3 raw template, no len byte) + the
        ; composer's numbers-only list ([len][chars] at rambuf+32).
        ; Assembled directly into the stable reservation: wrapper at
        ; msg+1.., entries after, length byte last. xpym2m's odd-address
        ; paths cover the mixed parities here (the merge module's header
        ; documents them); the earlier one-byte-copy scare turned out to
        ; be the half-byte template emission, not parity.
        ; Re-assert the dialog pages first: dirty.list maps the TABLE
        ; page through >b000 internally and the shadow-restore contract
        ; left the wrapper template reading as zeros until the dialog
        ; pages are explicitly turned back on here.
        bl    @mem.sams.dialogs.on
        ; Wrapper via the parity-proof pair-copy loop (xpym2m's mixed
        ; even->odd path proved unreliable here: source even template
        ; to odd destination). Same idiom as the unsaved-dialog suffix
        ; append: word load, MOVB high-half stores, ai stepping. The
        ; WORD LOADS need an even SOURCE - tpl.quit.wrapper pins its
        ; alignment with an `even` directive (an odd source reads back
        ; one byte shifted: the 'lUnsaved changes in slot#1' report).
        li    tmp0,tpl.quit.wrapper     ; 24 raw chars
        li    tmp1,tv.unsaved.msg + 1   ; dst cursor
        li    tmp2,12                   ; 12 words
qwrap3.loop:
        mov   *tmp0,tmp3
        movb  tmp3,*tmp1
        ai    tmp1,1
        sla   tmp3,8
        movb  tmp3,*tmp1
        ai    tmp1,1
        ai    tmp0,2
        dec   tmp2
        jne   qwrap3.loop
        movb  @rambuf+32,tmp0           ; entries length (MOVB high half)
        srl   tmp0,8                    ; plain length
        jeq   dialog.bufs.quit.noinfo   ; defensive: nothing composed
        dect  stack
        mov   tmp0,*stack               ; [len_e] across the second move
        li    tmp0,rambuf+33            ; source chars
        li    tmp1,tv.unsaved.msg + 25  ; dst after the wrapper
        mov   *stack,tmp2
        bl    @xpym2m
        mov   *stack+,tmp0              ; len_e back
        ai    tmp0,24                   ; total sentence length
        sla   tmp0,8                    ; MSB-aligned
        li    tmp1,tv.unsaved.msg
        movb  tmp0,*tmp1                ; length byte covers the sentence
        li    tmp0,tv.unsaved.msg
        mov   tmp0,@cmdb.paninfo        ; info line shows the sentence
        b     @dialog.bufs.quit.common
dialog.bufs.quit.noinfo:
        ; W1 (review round 2): the defensive jumps land here WITHOUT having
        ; assigned paninfo, and nothing resets it centrally - statlines
        ; restores panhint/panhint2/pankeys but never paninfo. Clear it so
        ; id-113 can never render a PRIOR dialog's info-line pointer under
        ; the "Unsaved changes" header (the exact bug class Item B kills).
        clr   @cmdb.paninfo
dialog.bufs.quit.common:
        ;---- Quit-dialog polish round: house composition. The owner
        ; asked for "the shortcuts ... in the bottom row, where the
        ; normal shortcuts are" - the key list now rides the BOTTOM
        ; STATUS LINE (@cmdb.pankeys, drawn at X=0 by pane.cmdb.draw)
        ; with recomputed color markers (@cmdb.keycolors ->
        ; col.keys.quit), exactly like the buffer list and the id-101
        ; unsaved dialog; the explainer sentence (selected above) holds
        ; the single hint row (@cmdb.panhint, botrow-2) and panhint2
        ; stays clear. W4's stale-marker hazard is resolved, not dodged:
        ; col.keys.quit was recomputed for the current 42-char string
        ; (derivation in data.dialogs.asm), so pane.botline.keycolor's
        ; unconditional 80-byte TAT dump repaints the F9/F6/ENTER
        ; spans onto their real glyphs - the same call pattern every
        ; marked neighbor dialog uses. Binding-faithful wording per
        ; keymap reality: fctn.9 renders as F9 (house convention),
        ; there is NO F0 binding, and discard takes FCTN/6 only (SPACE
        ; is swallowed).
        li    tmp0,txt.keys.quit
        mov   tmp0,@cmdb.pankeys
        li    tmp0,col.keys.quit
        mov   tmp0,@cmdb.keycolors
        clr   @cmdb.panmarkers
        clr   @cmdb.panhint2
        clr   @cmdb.dialog.var
        clr   @dialog.bufs.confirm
        bl    @dialog.bufs.show     ; Header, rule, rows and footer
        bl    @pane.cursor.hide     ; No input prompt - hide the cursor
        b     @dialog.bufs.exit
dialog.bufs.list:
        li    tmp0,id.dialog.bufs
        mov   tmp0,@cmdb.dialog     ; Set dialog ID

        li    tmp0,txt.head.bufs
        mov   tmp0,@cmdb.panhead    ; Header for dialog

        clr   @cmdb.paninfo         ; No info message (the ID >= 100 hides the prompt)

        li    tmp0,txt.hint.bufs
        mov   tmp0,@cmdb.panhint    ; Hint in bottom line

        ; Owner directive: 'Select a buffer and press ENTER.' rides the
        ; second hint row (@cmdb.panhint2) - the pane row that renders
        ; blank directly above the legend hint, so nothing shifts. The
        ; quit-confirm branch below keeps panhint2 clear for its own
        ; composition; every open sets or clears it explicitly here.
        li    tmp0,txt.hint.bufs2
        mov   tmp0,@cmdb.panhint2   ; Select-and-ENTER hint sentence

        clr   @cmdb.panmarkers      ; No key markers

        li    tmp0,txt.keys.bufs
        mov   tmp0,@cmdb.pankeys    ; Keylist in status line

        li    tmp0,col.keys.bufs
        mov   tmp0,@cmdb.keycolors  ; Color position for key markers
        ;------------------------------------------------------
        ; Show the list with the first buffer selected
        ;------------------------------------------------------
        clr   @cmdb.dialog.var      ; Base 0 index of the selected slot
        clr   @dialog.bufs.confirm  ; A stale confirm can only come from
                                    ; an ENTER bypass (edk.act.cmdb.load
                                    ; leaves the dialog without passing
                                    ; through the key action) - never
                                    ; carry one into a fresh session

        bl    @dialog.bufs.show     ; Header, rule, rows and footer
        bl    @dialog.bufs.mark     ; Color bar on the selected row

        bl    @pane.cursor.hide     ; No input prompt - hide the cursor
dialog.bufs.exit:
        ;------------------------------------------------------
        ; Exit - show left the dialog pages off (they are off
        ; before the rows run), so there is nothing to restore
        ;------------------------------------------------------
        .popregs 0                  ; Pop registers and return to caller

        ;------------------------------------------------------
        ; F9 range relay - the dispatcher's conditional branch
        ; cannot reach dialog.bufs.key.back directly once the
        ; routine outgrew the short-branch range (the same wall
        ; edb.file.close documents with its b @ exit). This stub
        ; sits above the routine's entry, off every fall-through
        ; path - the open path above returns through .popregs'
        ; b *r11 - so the jeq stays short and the b @ here
        ; carries the long distance.
        ;------------------------------------------------------
dialog.bufs.key.f9:
        b     @dialog.bufs.key.back

***************************************************************
* dialog.bufs.key
* Dialog key dispatch: FCTN E/X select, digits jump, F6 close,
* F9 back - and the close-confirm states (M2.4b)
***************************************************************
* b   @dialog.bufs.key      (keyboard action, via vector)
********|*****|*********************|**************************
* INPUT
* @keycode1 = the scanned key (plain byte)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
*--------------------------------------------------------------
* Notes
* One action serves every dialog-scoped key: the dispatcher has no
* per-entry payload, so the action reads the key itself. ENTER, F6
* and F9 ride here (the dialog ID is >= 100: there is no command
* line for ENTER to ride - it acts on the selected row directly).
*
* The confirm states (WIP M2.4): F6 on a dirty slot sets
* dialog.bufs.confirm and swaps the hint; while it is set, F6
* discards and F9 cancels, and every other key is swallowed - the
* hint names exactly those two keys, and moving or switching under a
* pending confirm would act on a slot the user is not looking at.
* A stale flag can only enter through a path that leaves the dialog
* without the key action seeing it (SPACE closes the dialog under
* the ID >= 100 range behavior) - dialog.bufs clears it on open.
********|*****|*********************|**************************
dialog.bufs.key:
        .pushregs 2
        mov   @keycode1,tmp0
        ;------------------------------------------------------
        ; Confirm pending? F6 discards, F9 cancels, everything
        ; else is swallowed.
        ;------------------------------------------------------
        mov   @dialog.bufs.confirm,tmp1
        ci    tmp1,0
        jeq   dialog.bufs.key.normal
        ci    tmp0,key.fctn.6
        jeq   dialog.bufs.key.confirm.discard
        ci    tmp0,key.fctn.9
        jeq   dialog.bufs.key.confirm.cancel
        b     @dialog.bufs.key.exit
        ;------------------------------------------------------
        ; F6 confirmed the discard: close the selected slot, then fall
        ; into the shared redraw (the hint goes back to normal either way).
        ;------------------------------------------------------
dialog.bufs.key.confirm.discard:
        mov   @cmdb.dialog.var,tmp0
        mov   tmp0,@parm1           ; the selected slot
        bl    @edb.file.close       ; bank-3 stub: free runs + release
dialog.bufs.key.confirm.cancel:
        clr   @dialog.bufs.confirm  ; either outcome clears the flag
        li    tmp0,txt.hint.bufs
        mov   tmp0,@cmdb.panhint    ; the normal hint back
dialog.bufs.key.redraw:
        ;------------------------------------------------------
        ; Film the (possibly moved) active slot before the rows
        ; render: closing the ACTIVE slot activates the next in-use
        ; slot or reseeds a New file (edb.file.close cases B/C), and
        ; bufrow formats rows from the FCB image - the live state of
        ; the new active slot lives in the resident structures until
        ; syncactive snapshots it (the same §24 rule the open path
        ; follows). It runs before show maps the dialog pages:
        ; syncactive's table remap would clobber mapped dialog
        ; strings.
        ;------------------------------------------------------
        bl    @edb.file.syncactive
        bl    @dialog.bufs.show     ; redraw the list with the hint
        bl    @dialog.bufs.mark     ; selection bar back - show clears
                                    ; the whole screen and repaints the
                                    ; rows unmarked, so without this
                                    ; the current row loses its
                                    ; highlight after a close
        b     @dialog.bufs.key.exit
dialog.bufs.key.normal:
        ci    tmp0,key.fctn.e
        jeq   dialog.bufs.key.up
        ci    tmp0,key.fctn.x
        jeq   dialog.bufs.key.down
        ci    tmp0,key.fctn.6
        jeq   dialog.bufs.key.close
        ci    tmp0,key.fctn.9
        jeq   dialog.bufs.key.f9       ; range relay -> key.back
        ;------------------------------------------------------
        ; ENTER: act on the selected row (the dialog ID is
        ; >= 100: there is no command line to ride). In use ->
        ; pure activate (§3.6); free -> New file (the shared
        ; carve tail); past the cap -> silence (the digit rule).
        ;------------------------------------------------------
        ci    tmp0,key.enter
        jeq   dialog.bufs.key.enter
        ;------------------------------------------------------
        ; Digits '0'..'9': jump to slot #10 / #1..#9 (Q10)
        ;------------------------------------------------------
        ci    tmp0,>30
        jlt   dialog.bufs.key.exit
        ci    tmp0,>39
        jgt   dialog.bufs.key.exit
        ci    tmp0,>30
        jne   dialog.bufs.key.digit
        li    tmp0,9                ; '0' selects #10
        jmp   dialog.bufs.key.apply
dialog.bufs.key.digit:
        ai    tmp0,-49              ; '1'..'9' -> 0..8
dialog.bufs.key.apply:
        ;------------------------------------------------------
        ; FILES cap: a digit above the limit names no buffer -
        ; the same silence as the Ctrl+digit chords (WIP §15).
        ;------------------------------------------------------
        c     @edb.table.limit,tmp0 ; Is the slot past the cap? (the
        jle   dialog.bufs.key.exit  ; cfg.fav drop idiom: slot >= limit)
        ;------------------------------------------------------
        ; Slot state: >fffe free / 0 clean / >ffff dirty. A digit
        ; switches straight away either way: a free slot yields
        ; as a New file through the shared machinery (edb.file.
        ; prepare's target path, WIP §15); an in-use slot rides
        ; the ENTER path below - clear the ID, hide the pane,
        ; activate (which re-checks the cap and the slot state,
        ; harmlessly).
        ;------------------------------------------------------
        mov   tmp0,@parm2           ; target slot
        bl    @edb.file.slotsDirty  ; bank-8 stub
        mov   @outparm1,tmp1
        ci    tmp1,>fffe
        jeq   dialog.bufs.key.free
        mov   tmp0,@cmdb.dialog.var ; the jumped-to row becomes the selection
        b     @dialog.bufs.key.enter
        ;------------------------------------------------------
        ; Free slot: yield it as a New file and leave the list.
        ; prepare's target path snapshots the outgoing buffer
        ; first (§3.5), zeroes the fresh runs and resets the
        ; editor; the table runs with the dialog pages off -
        ; show turned them off before the rows. The ID clears
        ; before the hide, the same order as the load path
        ; (§11.21 leak fix): a lingering ID would keep
        ; dialog-scoped keys (digits, FCTN E/X, F6) dispatching
        ; to the hidden dialog.
        ;------------------------------------------------------
dialog.bufs.key.free:
        clr   @cmdb.dialog          ; Leave the dialog
        bl    @pane.cmdb.hide       ; Hide the command pane
        mov   tmp0,@parm2           ; target slot (@parm1 is
        bl    @edb.file.prepare     ; unused on the target path)
        mov   @outparm1,tmp1
        ci    tmp1,>fffe
        jeq   dialog.bufs.key.exit  ; failed: prepare reported
        ; The fresh buffer's cursor YX - NOT @wyx: prepare's
        ; tv.reset leaves @wyx at pane.botrow,0 (its closing
        ; hchar draws there and hchar leaves @wyx at the last
        ; position), and fb.restore writes @parm1 back to @wyx
        ; - the cursor task would then paint off-screen and the
        ; editor would come up without a cursor. The invariant
        ; is @wyx = fb.row<<8 | fb.column (fb.keep.cursor's
        ; formula); prepare's tv.reset leaves the fresh buffer
        ; at its top row.
        mov   @fb.row,tmp0
        sla   tmp0,8
        a     @fb.column,tmp0       ; A leaves the sum in op2
        mov   tmp0,@parm1           ; cursor YX
        bl    @fb.restore           ; redraw for the new file
        jmp   dialog.bufs.key.exit
        ;------------------------------------------------------
        ; ENTER (the dialog ID is >= 100: no command line): act
        ; on the selected row. In use -> leave the dialog (the ID
        ; clears before the hide, the §11.21 order), then the pure
        ; activate (§3.6): snapshot -> load -> rebuild -> remap ->
        ; redraw. Free -> the shared carve tail (the digit path
        ; above). Past the FILES cap -> silence (the digit rule,
        ; WIP §15).
        ;------------------------------------------------------
dialog.bufs.key.enter:
        mov   @cmdb.dialog.var,tmp0 ; the selected row
        c     @edb.table.limit,tmp0 ; Is the slot past the cap? (the
        jle   dialog.bufs.key.exit  ; cfg.fav drop idiom: slot >= limit)
        mov   tmp0,@parm2           ; slot -> edb.file.slotsDirty
        bl    @edb.file.slotsDirty  ; bank-8 stub: >fffe free / 0 / >ffff
        mov   @outparm1,tmp1
        ci    tmp1,>fffe
        jeq   dialog.bufs.key.enter.free
        clr   @cmdb.dialog          ; Leave the dialog (ID before hide)
        bl    @pane.cmdb.hide       ; Hide the command pane
        mov   @cmdb.dialog.var,tmp0 ; slotsDirty clobbered tmp0
        mov   tmp0,@parm1           ; target slot
        bl    @edb.file.activate    ; bank-8 stub: full switch, redraw included
        jmp   dialog.bufs.key.exit
dialog.bufs.key.enter.free:
        mov   @cmdb.dialog.var,tmp0 ; the selected (free) slot
        b     @dialog.bufs.key.free ; carve it as a New file (WIP §15)
dialog.bufs.key.up:
        clr   @parm1                ; Move up in the list
        bl    @dialog.bufs.move
        jmp   dialog.bufs.key.exit
dialog.bufs.key.down:
        seto  @parm1                ; Move down in the list
        bl    @dialog.bufs.move
        jmp   dialog.bufs.key.exit
        ;------------------------------------------------------
        ; F6: close the selected buffer (M2.4b / WIP §3.6). The
        ; slot's dirty flag lives in its FCB snapshot when it is
        ; not the active buffer, so the prompt asks the table
        ; (edb.file.slotsDirty), not the resident edb.dirty:
        ; free -> nothing to close; clean -> close straight
        ; away; dirty -> raise the confirm (hint swapped, list
        ; redrawn). Save-and-close is deferred - v1 offers
        ; discard/cancel only.
        ;------------------------------------------------------
dialog.bufs.key.close:
        mov   @cmdb.dialog.var,tmp0
        mov   tmp0,@parm2           ; slot -> edb.file.slotsDirty
        bl    @edb.file.slotsDirty  ; bank-3 stub
        mov   @outparm1,tmp0
        ci    tmp0,>fffe
        jeq   dialog.bufs.key.exit  ; free slot - nothing to close
        ci    tmp0,0
        jeq   dialog.bufs.key.close.clean
        ;---- dirty: raise the confirm, swap the hint, redraw ----
        seto  @dialog.bufs.confirm
        li    tmp0,txt.bufs.confirm
        mov   tmp0,@cmdb.panhint
        bl    @dialog.bufs.show     ; redraw with the confirm hint
        bl    @dialog.bufs.mark     ; selection bar back on the row
        jmp   dialog.bufs.key.exit
dialog.bufs.key.close.clean:
        mov   @cmdb.dialog.var,tmp0
        mov   tmp0,@parm1           ; the selected slot
        bl    @edb.file.close       ; bank-3 stub: free runs + release
        b     @dialog.bufs.key.redraw
        ;------------------------------------------------------
        ; F9: close the dialog (the confirm flag is 0 here - a
        ; pending confirm never reaches the normal dispatch).
        ;------------------------------------------------------
dialog.bufs.key.back:
        bl    @cmdb.dialog.close    ; bank-3 stub
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
dialog.bufs.key.exit:
        .popregs 2                  ; Pop registers and return to caller

***************************************************************
* dialog.bufs.move
* Select the previous or next buffer in the list
***************************************************************
* bl  @dialog.bufs.move
*--------------------------------------------------------------
* INPUT
* @parm1 = >0000 select the previous buffer, >ffff the next one
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3
*--------------------------------------------------------------
* Notes
* Wraps around at both ends, like dialog.hist.pick.
********|*****|*********************|**************************
dialog.bufs.move:
        .pushregs 3
        bl    @dialog.bufs.unmark   ; Normal colors again

        mov   @cmdb.dialog.var,tmp1 ; Current row
        mov   @parm1,tmp2           ; Direction of the move
        jne   dialog.bufs.move.down
        dec   tmp1                  ; One row up
        ci    tmp1,0                ; Above the top of the list?
        jlt   dialog.bufs.move.wrap ; Yes, wrap around
        jmp   dialog.bufs.move.mark
dialog.bufs.move.wrap:
        mov   @edb.table.limit,tmp1 ; Last selectable row = limit-1
        dec   tmp1
        jmp   dialog.bufs.move.mark
dialog.bufs.move.down:
        inc   tmp1                  ; One row down
        mov   @edb.table.limit,tmp0 ; Past the last shown slot? (tmp0 free here)
        c     tmp1,tmp0             ; C-compare: jlt = tmp1 < limit
        jlt   dialog.bufs.move.mark ; No, keep the new row
        clr   tmp1                  ; Yes, continue at the first slot
dialog.bufs.move.mark:
        mov   tmp1,@cmdb.dialog.var ; Selected row
        bl    @dialog.bufs.mark     ; Color bar on the new row
        .popregs 3                  ; Pop registers and return to caller

***************************************************************
* dialog.bufs.set
* Select the buffer in tmp1
***************************************************************
* bl  @dialog.bufs.set
*--------------------------------------------------------------
* INPUT
* tmp1 = Selected row (base 0)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1
*--------------------------------------------------------------
* Notes
* The row rides the stack: dialog.bufs.unmark destroys tmp1.
********|*****|*********************|**************************
dialog.bufs.set:
        .pushregs 0
        dect  stack
        mov   tmp1,*stack           ; [row]
        bl    @dialog.bufs.unmark   ; Normal colors again
        mov   *stack+,tmp1
        mov   tmp1,@cmdb.dialog.var ; Selected row
        bl    @dialog.bufs.mark     ; Color bar on the new row
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* dialog.bufs.show
* Draw the header, the rule, the ten rows and the footer
***************************************************************
* bl  @dialog.bufs.show
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3,tmp4
********|*****|*********************|**************************
dialog.bufs.show:
        .pushregs 4
        dect  stack
        mov   @wyx,*stack           ; Save the cursor position - drawing uses
                                    ; @wyx as scratch
        ;------------------------------------------------------
        ; Clear the screen - including the command-buffer pane
        ; area. The pane is redrawn from scratch right below
        ; (colorscheme.load), so clearing it costs nothing -
        ; and it must be cleared: a no-prompt dialog (ID >= 100)
        ; never refreshes the prompt line (pane.cmdb.draw
        ; skips it), so whatever the previous dialog left there
        ; - the main menu's row, an old '>' prompt - would
        ; otherwise shine through the buffer list.
        ;------------------------------------------------------
        bl    @filv
              data vdp.sit.base,32,vdp.sit.size
                                    ; Clear the whole screen
        ;------------------------------------------------------
        ; Load colorscheme and turn on screen - this draws the cmdb
        ; pane: header, hint, keys and the input line
        ;------------------------------------------------------
        clr   @parm1                ; Screen on while reloading color scheme
        seto  @parm2                ; Skip colorizing marked lines
        clr   @parm3                ; Colorize all panes

        bl    @pane.colorscheme.load
                                    ; Reload color scheme
        ;------------------------------------------------------
        ; The draw above turned the dialog pages off - turn them
        ; back on for the header strings, then off again before
        ; the rows: the rows format through the >b000 table window,
        ; and a table remap + shadow restore would clobber the
        ; dialog pages (edb.table.asm's contract). Everything that
        ; reads a >b000 string happens before this point; the rows
        ; and the footer work from RAM (edb.diag.rowbuf / rambuf).
        ;------------------------------------------------------
        bl    @mem.sams.dialogs.on  ; The draw above turned the pages
                                    ; off - reload them for the strings
        ;------------------------------------------------------
        ; Column header and rule
        ;------------------------------------------------------
        bl    @putat
              byte dialog.bufs.head,2
              data txt.bufs.colhead1

        bl    @putat
              byte dialog.bufs.head,67
              data txt.bufs.colhead2

        bl    @hchar
              byte dialog.bufs.head+1,1,1,dialog.bufs.width + 1
              data EOL              ; Horizontal line below the header

        bl    @mem.sams.dialogs.off ; The strings are read - free
                                    ; >b000 for the table window
        ;------------------------------------------------------
        ; The shown slots - one row per slot up to the FILES cap
        ; (edb.table.limit), so the slot numbers are a stable
        ; reference within the cap. 
        ; The row suffixes ('(free)' / ' lines') are RAM
        ; strings (data.strings.asm), not dialog-page strings, so
        ; they survive the pages being off - only the header/rule
        ; above need the pages.
        ;------------------------------------------------------
        clr   tmp4                  ; Slot index (row)
dialog.bufs.show.loop:
        mov   tmp4,@parm2           ; Slot index -> edb.file.bufrow
        bl    @edb.file.bufrow      ; rowbuf = formatted row (films it first)
        mov   tmp4,tmp0             ; Screen row of the slot
        ai    tmp0,dialog.bufs.first
        sla   tmp0,8                ; Row in the MSB of the YX position
        ori   tmp0,2                ; One column inside the pane
        mov   tmp0,@wyx             ; Set cursor position
        li    tmp1,edb.diag.rowbuf
        bl    @xutst0               ; Display the row
        inc   tmp4                  ; Next slot
        mov   @edb.table.limit,tmp0 ; Rows shown = the FILES cap. tmp0 is
        c     tmp4,tmp0             ; dead here (reloaded as the row each
        jlt   dialog.bufs.show.loop ; pass); C-compare, jlt = tmp4 < limit
        ;   (the dialog.hist.show.loop idiom - ci reg,reg mis-assembles)
        ;------------------------------------------------------
        ; Footer: free SAMS pages (RAM strings, rambuf+24) -
        ; edb.file.showfooter (bank 8, moved under the
        ; rebalancing playbook: bank 3 sat at its bin limit)
        ;------------------------------------------------------
        bl    @edb.file.showfooter
        mov   *stack+,@wyx          ; Restore the caller's cursor position
        .popregs 4                  ; Pop registers and return to caller

***************************************************************
* dialog.bufs.mark
* Color bar on the selected row
***************************************************************
* bl  @dialog.bufs.mark
*--------------------------------------------------------------
* INPUT
* @cmdb.dialog.var = Selected row (base 0)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3
********|*****|*********************|**************************
dialog.bufs.mark:
        .pushregs 3
        dect  stack
        mov   @wyx,*stack           ; Save the caller's cursor position - rowxy
                                    ; below overwrites @wyx with the row
                                    ; position, and paint restores it again
        bl    @dialog.bufs.rowxy    ; Cursor position of the selected row

        mov   @tv.color,tmp3        ; Color combination (low byte is the bar)
        jmp   dialog.bufs.paint     ; Paint the row

***************************************************************
* dialog.bufs.unmark
* Remove the color bar from the selected row
***************************************************************
* bl  @dialog.bufs.unmark
*--------------------------------------------------------------
* INPUT
* @cmdb.dialog.var = Selected row (base 0)
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3
********|*****|*********************|**************************
dialog.bufs.unmark:
        .pushregs 3
        dect  stack
        mov   @wyx,*stack           ; Save the caller's cursor position

        bl    @dialog.bufs.rowxy    ; Cursor position of the selected row

        mov   @tv.color,tmp3        ; Color combination
        swpb  tmp3                  ; Swap to the colors of a normal row

***************************************************************
* dialog.bufs.paint
* Paint one row - entered from mark and unmark, which pushed the
* registers and the caller's cursor position that are popped below
***************************************************************
* @wyx = Position of the row, tmp3 = color combination
*--------------------------------------------------------------
dialog.bufs.paint:
        bl    @yx2pnt               ; Get VDP PNT address for current YX pos.
                                    ; \ i  @wyx = Cursor position
                                    ; / o  tmp0 = VDP target address

        ai    tmp0,vdp.tat.base     ; Position in the color table
        mov   tmp3,tmp1             ; Color combination (low byte is used)
        li    tmp2,dialog.bufs.width+1
                                    ; One row plus the column on the left

        bl    @xfilv                ; Fill colors
                                    ; i \  tmp0 = Start address in VDP memory
                                    ; i |  tmp1 = Byte to fill with
                                    ; i /  tmp2 = Number of bytes to fill

        mov   *stack+,@wyx          ; Restore the caller's cursor position
        .popregs 3                  ; Pop registers and return to caller

***************************************************************
* dialog.bufs.rowxy
* Screen position of the selected row
***************************************************************
* bl  @dialog.bufs.rowxy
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
dialog.bufs.rowxy:
        mov   @cmdb.dialog.var,tmp0 ; Selected row
        ai    tmp0,dialog.bufs.first; Row on screen
        sla   tmp0,8                ; Row in the MSB of the YX position
        ori   tmp0,1                ; First column of the pane
        mov   tmp0,@wyx             ; Set cursor position
        b     *r11                  ; Return to caller
