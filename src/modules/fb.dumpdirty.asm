* FILE......: fb.dumpdirty.asm
* Purpose...: Partial VDP dump - copy only the flagged frame buffer rows

***************************************************************
* fb.dumpdirty
* Attempt a partial frame buffer dump: copy exactly the rows
* whose flag byte is set to the VDP SIT, then clear the flag
* block. Public entry point (bank 6 vector): decides whether a
* partial dump is possible at all and tells the caller what to
* do next.
***************************************************************
* bl @fb.dumpdirty            (cross-bank: via stub from bank 4)
*--------------------------------------------------------------
* INPUT
* Carried across the farjump boundary by the native caller
* (fb.vdpdump, bank 4) instead of a second vector slot (a new
* bank-4 stub costs 12 measured bytes and bank 4 runs at
* single-digit bytes spare - it does not fit; WIP §7 L1 covers
* values surviving the RETURN):
*   @parm1 = the COMPOSITE MARKER, written by the caller only
*            on the gutter-shown path (CLR -> >0000). The copier
*            choice follows: zero -> gutter-composite (each flagged
*            row composited like fb.linenum.dump: line number in
*            the gutter + text from column linenum.width);
*            nonzero -> raw (each flagged row copied as one 80-byte
*            SIT block - the original path). The hidden hot path
*            leaves @parm1 as the caller's row count, which every
*            fb.vdpdump caller sources from @fb.scrrows - always a
*            small positive count, never zero - so the zero test
*            cannot alias.
*   @parm3 = @tv.ruler.visible verbatim, staged only when the
*            gutter is shown. Nonzero shifts the composite VDP
*            base one row down (matches fb.linenum.dump's base
*            and fb.vdpdump.full); ignored in raw mode (the raw
*            path deliberately keeps its no-ruler-adjustment
*            start - see its comment).
* Sanitisation: nothing to clear at entry - the caller writes
* the marker on EVERY shown call and leaves a fresh nonzero row
* count on every hidden call (all FOUR external fb.vdpdump callers
* - pane.vdpdump, edb.find.replace, fm.callbacks.edb,
* edb.find.search - stage @parm1 from @fb.scrrows at the call
* site and nothing runs between the hook's decision and the
* call), and @parm3 is consumed at its
* single reader (the composite base below), which clears it
* right after the shift decision (review round 2026-12-28
* CRITICAL fix: an entry clear wiped the ruler word before its
* reader - every composite landed one SIT row HIGH under
* ruler-on). Raw mode never reads @parm3.
*   reads @fb.rowdirty, @fb.scrrows, @fb.top.ptr, @fb.topline,
*         @vdp.fb.toprow.sit, @edb.lines - and NOTHING from
*         tv.*: the gutter/ruler decision is made natively in
*         the caller and reaches this routine only as the mode
*         bit and the staged ruler word (WIP §7 L7 discipline).
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = >ffff  Partial dump ran, screen is up to date,
*                   the caller may skip its own dump
*           = >0000  Caller must run its full dump (a structural
*                   change is pending, or no row is flagged).
*                   Pending flags are cleared on this path too:
*                   the full dump supersedes them.
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2,tmp3 (tmp3 carries the mode word from entry to
*                      the dispatch - the scan and loops use
*                      tmp0-tmp2 plus their own state words)
* Memory usage
* rambuf+16 = Row being scanned          (survives the copies;
* rambuf+18 = Rows left                    fb.linenum.dump owns
* rambuf+20 = VDP target of current row    rambuf+8..+14, never
* rambuf+22 = FB source of current row     both run at once;
*                                          +8 rule per memory-map.md)
* Gutter mode (fb.dumpdirty.gut) keeps its OWN loop state here -
* the raw loop above never touches these offsets. The safety
* argument is NOT an owner map (memory-map.md: rambuf has no
* standing owner, and users DO reach past +40 - e.g.
* pane.cmdb.draw.asm copies its banner to rambuf+64 and fills a
* marker buffer at rambuf+80 during its own calls). It is
* INTRA-CALL EXCLUSIVITY: nothing else runs inside a
* fb.dumpdirty call chain (xpym2v/mknum touch only their
* documented operands - mknum's digits land in its p2 buffer,
* rambuf+0..+4 here, matching the fb.linenum.dump precedent;
* cooperative execution means no task/interrupt interleaves
* mid-call), and every gut entry re-initialises +48..+56 before
* first use, so the slice cannot collide with itself across
* calls either:
* rambuf+48 = Row being scanned
* rambuf+50 = Rows left
* rambuf+52 = VDP target of current row (ruler-adjusted base)
* rambuf+54 = FB source of current row
* rambuf+56 = Line number of current row (base 1)
* Digits go to rambuf+0..+4 via mknum's buffer operand - the same
* digit-scratch convention fb.linenum.dump documents for +0..+7.
********|*****|*********************|**************************
fb.dumpdirty:
        .pushregs 3                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Gutter-aware extension: NO entry work. The composite marker
        ; rides in @parm1 (a CLR written by the caller's shown path
        ; only) and is read at the fb.dumpdirty.mode dispatch below; the
        ; ruler word (@parm3) is staged by the caller only when the
        ; gutter is shown and consumed - and cleared - at its single
        ; reader fb.dumpdirty.gut.base (the 2026-12-28 review fix:
        ; an entry clear there wiped the ruler word before its
        ; reader, landing every composite one SIT row HIGH under
        ; ruler-on). An instruction-free entry restores the
        ; pre-gutter-aware shape of the per-keystroke hot path -
        ; probe-grid validated: entry stores measurably move the
        ; KSCAN sample-phase basins (see WIP-keyboard-timing.md).
        ;------------------------------------------------------
        ;------------------------------------------------------
        ; Decide: partial dump possible?
        ;   - @fb.dirty set    -> structural change, full dump
        ;   - gutter visible   -> composites per row, full dump
        ;   - no row flagged   -> nothing pending, full dump
        ;     (keeps the legacy contract of fb.vdpdump callers)
        ;------------------------------------------------------
        ; Decision order (WIP-dirtyrow-redraw §2.3 rev2):
        ; flags OVERRIDE @fb.dirty - the edit sites raise both,
        ; and the flagged rows fully describe the pixel change.
        ; With no flags at all the caller's full dump runs as
        ; before. Gutter visibility NO LONGER forces the full
        ; dump (gutter-aware extension): the caller stages the
        ; mode word above and the dispatch below picks between
        ; the raw row copy and the fb.linenum.dump-style
        ; composite copy. tv.* stays unread in here - the
        ; farjump-boundary readings are unreliable (WIP §7), so
        ; everything the mode needs arrives pre-decided.
        ;------------------------------------------------------
        ; Any flag set? Scan the 29 words covering rows 0..57.
        ; Word compares only - MOVB accesses into SAMS page #04
        ; silently drop (WIP-dirtyrow-redraw §7).
        ;------------------------------------------------------
        li    tmp0,fb.rowdirty
        li    tmp2,29
fb.dumpdirty.any:
        mov   *tmp0,tmp1            ; Load one flag word
        ci    tmp1,0                ; Zero test via CI, NOT 'c reg,0':
                                    ; measured unreliable at this site in
                                    ; both lanes' images (phantom flags at
                                    ; rest -> verdict >ffff swallowed
                                    ; structural full dumps; and the C-form
                                    ; retry on the hot path measurably
                                    ; misrouted dumps into the composite
                                    ; copier). CI is the documented idiom
                                    ; (equ.asm struct note; cfg.apply /
                                    ; cfg.fav use it throughout). The
                                    ; per-row tests below keep their proven
                                    ; 'c reg,0' form: converting THEM was
                                    ; measured to regress the dirtyrow
                                    ; scrolled-view case.
        jne   fb.dumpdirty.mode     ; Flagged row found - pick the copier
        ai    tmp0,2
        dec   tmp2
        jne   fb.dumpdirty.any
        jmp   fb.dumpdirty.full     ; Nothing flagged
        ;------------------------------------------------------
        ; Mode dispatch: raw vs gutter-composite. Kept separate
        ; routines instead of a per-row branch so the proven raw
        ; loop stays byte-identical and the composite loop can
        ; carry its own state slice (rambuf+48..) undisturbed.
        ;------------------------------------------------------
fb.dumpdirty.mode:
        ; Router: the caller writes the >0000 COMPOSITE MARKER into
        ; @parm1 (CLR on the shown path); the gutter-hidden path
        ; leaves @parm1 as the row count staged by the caller, which
        ; every fb.vdpdump caller sources from @fb.scrrows - always
        ; a small positive count, never zero. Zero test in CI (the
        ; reliable idiom at these sites - see the scan-loop history
        ; note above). The caller's shielded *stack copy restores
        ; the clean row count for its full-dump path.
        mov   @parm1,tmp3
        ci    tmp3,0
        jeq   fb.dumpdirty.gut      ; Zero marker -> gutter shown
        ; Fall through: the raw partial dump below
        ;------------------------------------------------------
        ; Partial: scan the visible rows, copy the flagged ones.
        ; Walking dst/src pointers advanced with AI (house
        ; idiom); the countdown uses dec/jeq like fb.linenum.dump.
        ; dst starts exactly where fb.vdpdump starts its own dump:
        ; vdp.fb.toprow.sit, with NO ruler adjustment - the ruler
        ; owns its own SIT row above the editor and is drawn by
        ; the ruler/gutter routines, not here (matching the full
        ; path keeps partial and full output identical).
        ; Flag tests use whole-word loads with a parity-selected
        ; half compare - never MOVB (see §7). Even rows live in
        ; the HIGH half of their word (block base >a3c6 even,
        ; big-endian memory).
        ;------------------------------------------------------
fb.dumpdirty.partial:
        clr   @rambuf+16            ; Row = 0
        mov   @fb.scrrows,@rambuf+18 ; Rows left
        inc   @rambuf+18             ; ...plus one: this countdown decrements BEFORE
                                     ; its zero test, consuming an iteration up front,
                                     ; so seeding plain scrrows services only rows
                                     ; 0..scrrows-2 - the LAST visible row was never
                                     ; scanned or copied, freezing stale pixels there
                                     ; under sustained typing while the data plane
                                     ; stayed healthy (fast-pin repro, 2026-12-30).
                                     ; fb.linenum.dump and the gut loop avoid the
                                     ; class by testing BEFORE decrementing; the +1
                                     ; seed keeps this loop's proven shape stable.
                                     ; Introduced by the #133/ad33b4a8 partial-dump
                                     ; restructure; 717f81f8 fixed the same class in
                                     ; the gut loop only.
        li    tmp0,vdp.fb.toprow.sit
        ;--- Split mirror dst offset (stage 3b): the row offset added
        ; by fb.vdpdump's @parm2 staging (§9.1 crossing pattern; zero
        ; when off or lens A => placement byte-identical to before).
        ; Flag indices stay WINDOW-relative under the mirror scheme
        ; (markrow untouched): the shifted @fb.top.ptr below already
        ; sources the active band, so only the SIT destination needs
        ; the layout-row shift.
        mov   @parm2,tmp1
        a     tmp1,tmp0
        mov   tmp0,@rambuf+20       ; VDP target of the current row
        mov   @fb.top.ptr,tmp0
        mov   tmp0,@rambuf+22       ; Frame buffer source of the row
fb.dumpdirty.loop:
        mov   @rambuf+18,tmp0       ; Rows left
        dec   tmp0                  ; Sets the flags
        jeq   fb.dumpdirty.done     ; None left (scrrows >= 1 always)
        mov   tmp0,@rambuf+18       ; Store back
        ;--- Row flagged? (word load + half compare) ---
        ; All flag-block refs go through *tmp0 - see fb.markrow
        ; and WIP §7 (*tmp1-indirect access drops into page #04).
        mov   @rambuf+16,tmp3       ; Row index (kept for parity)
        mov   tmp3,tmp0
        andi  tmp0,>fffe            ; Word-aligned offset
        li    tmp1,fb.rowdirty      ; Flag block base
        a     tmp0,tmp1             ; tmp1 = word address of the row
        mov   tmp1,tmp0             ; Address -> tmp0
        mov   *tmp0,tmp2            ; Load the word
        mov   tmp3,tmp1
        andi  tmp1,1                ; Parity
        jeq   fb.dumpdirty.testeven
        andi  tmp2,>00ff            ; Odd row: LOW half is the flag
        jmp   fb.dumpdirty.tested
fb.dumpdirty.testeven:
        andi  tmp2,>ff00            ; Even row: HIGH half is the flag
fb.dumpdirty.tested:
        c     tmp2,0
        jeq   fb.dumpdirty.next     ; Not flagged, next row
        ;--- Clear THIS row's flag before copying (lost-update race:
        ; a markrow landing mid-copy must survive into the next pass;
        ; clearing afterwards would swallow it). Word RMW, *tmp0 form.
        mov   *tmp0,tmp1            ; Fresh word (races included)
        mov   tmp3,tmp2             ; Row index -> parity source
        andi  tmp2,1
        jeq   fb.dumpdirty.ceven
        andi  tmp1,>ff00            ; Odd row:  flag = LOW half  -> zero it
        jmp   fb.dumpdirty.cstore
fb.dumpdirty.ceven:
        andi  tmp1,>00ff            ; Even row: flag = HIGH half -> zero it
fb.dumpdirty.cstore:
        mov   tmp1,*tmp0            ; Store back (plain *tmpR: house form)
        ;--- Copy the row: xpym2v(dst, src, width) ---
        ; Full 80-byte rows: a per-row length would need bookkeeping
        ; the scroll machinery does not keep for non-current rows,
        ; and copying the zero padding is still ~20x cheaper than a
        ; full-screen dump. Every supported mode is 80 columns and
        ; SIT rows are 80 bytes apart, so this is safe.
        mov   @rambuf+20,tmp0       ; VDP target
        mov   @rambuf+22,tmp1       ; Frame buffer source
        li    tmp2,80               ; Full SIT row width
        bl    @xpym2v
        ;--- Advance both pointers to the next row ---
fb.dumpdirty.next:
        inc   @rambuf+16
        mov   @rambuf+20,tmp0
        ai    tmp0,80
        mov   tmp0,@rambuf+20
        mov   @rambuf+22,tmp1
        ai    tmp1,80
        mov   tmp1,@rambuf+22
        jmp   fb.dumpdirty.loop
        ;------------------------------------------------------
        ; Done: every visible row was cleared before its copy,
        ; so no wholesale clear here - a flag set DURING the
        ; copy (live typing) must survive for the next pass.
        ;------------------------------------------------------
fb.dumpdirty.done:
        clr   @fb.dirty             ; Consume the trigger the partial
                                    ; dump just serviced (markrow and
                                    ; the edit sites raised it)
        li    tmp1,>ffff
        mov   tmp1,@outparm1        ; Screen up to date
        jmp   fb.dumpdirty.exit
        ;------------------------------------------------------
        ; Full dump requested: clear the flags (superseded by
        ; the caller's full dump) and let it run
        ;------------------------------------------------------
fb.dumpdirty.full:
        bl    @fb.rowdirty.clear    ; All 29 flag words
        clr   tmp1
        mov   tmp1,@outparm1        ; Caller: run your full dump
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
fb.dumpdirty.exit:
        .popregs 3                  ; Pop registers and return to caller

***************************************************************
* fb.dumpdirty.gut
* Gutter-composite partial dump: the same flag scan, pre-clear
* race handling, @fb.dirty consumption and @outparm1 contract as
* fb.dumpdirty above, but each flagged row is composited the way
* fb.linenum.dump composites a dumped row - five-digit line
* number + separating blank in the gutter, text from column
* linenum.width - instead of being copied as one raw 80-byte SIT
* block. Unflagged rows are skipped WITHOUT touching their SIT
* bytes (their flags are not set; nothing changed).
*
* Entered by jmp from fb.dumpdirty.mode (the @parm1 composite
* marker) - NOT by its own vector slot: bank 4 cannot spare the 12
* bytes a stub costs (WIP-dirtyrow-redraw extension). tmp3
* arrives holding the marker word (a plain load) and is free again here
* (the loop never re-reads the mode); the exit shares
* fb.dumpdirty.done/.exit above, so no further pushregs/popregs.
*
* Per-row rendering mirrors fb.linenum.dump step for step (same
* pitches, same below-buffer rule incl. the typed-but-unpacked
* exception, same mknum digit scratch at rambuf+0..+4) so the
* partial output is identical to the full-dump reference whenever
* the ruler is visible too.
********|*****|*********************|**************************
fb.dumpdirty.gut:
        clr   @rambuf+48            ; Row = 0
        mov   @fb.scrrows,@rambuf+50 ; Rows left
        ;------------------------------------------------------
        ; VDP target of the first row, ruler included - mirrors
        ; fb.linenum.dump's base computation (the caller staged
        ; @tv.ruler.visible verbatim into @parm3; NO tv.* read
        ; happens in here - WIP §7 discipline). Ruler test keeps the
        ; CI form (composite-only path). Do not generalise from this
        ; site: the raw loop's per-row tests keep their proven
        ; 'c reg,0' form separately - converting THEM regressed the
        ; dirtyrow scrolled-view case (the L10 asymmetry) - and the
        ; hook prologue's hidden-path test remains CI, where the C
        ; form measurably misroutes; both choices carry their evidence
        ; in the scan-loop history note above.
        ;------------------------------------------------------
        li    tmp0,vdp.fb.toprow.sit
        mov   @parm3,tmp1           ; Ruler word, verbatim
        ci    tmp1,0                ; Ruler hidden?
        jeq   fb.dumpdirty.gut.base
        a     @fb.colsline,tmp0     ; Yes: the ruler occupies the row above
fb.dumpdirty.gut.base:
        ;--- Split mirror dst offset (stage 3b): same @parm2 staging as
        ; the raw copier. Defensive reach: engage hides the gutter D4-style
        ; (the composite cannot number pane-B band rows correctly while the
        ; mirror offset exists), so this only runs if the user re-toggles
        ; the gutter mid-split — text then lands at least row-correctly;
        ; the numbering wart stays disclosed (WIP §16.8).
        mov   @parm2,tmp1
        a     tmp1,tmp0
        clr   @parm3                ; Consume (caller restages every call)
        mov   tmp0,@rambuf+52       ; VDP target of the current row
        mov   @fb.top.ptr,tmp0
        mov   tmp0,@rambuf+54       ; Frame buffer source of the row
        mov   @fb.topline,tmp0
        inc   tmp0                  ; First line number (base 1)
        mov   tmp0,@rambuf+56       ; Line number of the first row
        ;------------------------------------------------------
        ; Loop over the visible rows
        ;------------------------------------------------------
fb.dumpdirty.gut.loop:
        mov   @rambuf+50,tmp0       ; Rows left
        jeq   fb.dumpdirty.done     ; None left. Test-then-post-
                                    ; decrement (the fb.linenum.dump
                                    ; form, mirrored per mandate)
                                    ; services EXACTLY scrrows rows
                                    ; 0..scrrows-1 INCLUDING the
                                    ; bottom visible row; the raw
                                    ; loop's pre-decrement form above
                                    ; skips it (pre-existing since
                                    ; 0f97aa25 - kept byte-identical
                                    ; there per the dev-equivalence
                                    ; mandate, noted as a follow-up
                                    ; in WIP-dirtyrow-redraw §9.7).
        ;--- Row flagged? (word load + half compare - identical
        ; discipline to the raw loop: *tmp0 indirect only, even
        ; rows in the HIGH half of their word, odd in the LOW
        ; half; block base >a3c6 even, big-endian memory) ---
        mov   @rambuf+48,tmp3       ; Row index (kept for parity)
        mov   tmp3,tmp0
        andi  tmp0,>fffe            ; Word-aligned offset
        li    tmp1,fb.rowdirty      ; Flag block base
        a     tmp0,tmp1             ; tmp1 = word address of the row
        mov   tmp1,tmp0             ; Address -> tmp0
        mov   *tmp0,tmp2            ; Load the word
        mov   tmp3,tmp1
        andi  tmp1,1                ; Parity
        jeq   fb.dumpdirty.gteven
        andi  tmp2,>00ff            ; Odd row: LOW half is the flag
        jmp   fb.dumpdirty.gtested
fb.dumpdirty.gteven:
        andi  tmp2,>ff00            ; Even row: HIGH half is the flag
fb.dumpdirty.gtested:
        c     tmp2,0
        jeq   fb.dumpdirty.gtadvance ; Not flagged: skip the row WITHOUT
                                    ; touching its SIT bytes
        ;--- Clear THIS row's flag before copying (lost-update race:
        ; a markrow landing mid-copy must survive into the next pass;
        ; clearing afterwards would swallow it). Word RMW, *tmp0 form.
        mov   *tmp0,tmp1            ; Fresh word (races included)
        mov   tmp3,tmp2             ; Row index -> parity source
        andi  tmp2,1
        jeq   fb.dumpdirty.gtceven
        andi  tmp1,>ff00            ; Odd row:  flag = LOW half  -> zero it
        jmp   fb.dumpdirty.gtcstore
fb.dumpdirty.gtceven:
        andi  tmp1,>00ff            ; Even row: flag = HIGH half -> zero it
fb.dumpdirty.gtcstore:
        mov   tmp1,*tmp0            ; Store back (plain *tmpR: house form)
        ;--- Copy the row text to column linenum.width (mirrors
        ; fb.linenum.dump: the text window is colrow-linenum.width
        ; wide; the rest of a longer line stays reachable with the
        ; horizontal scroll keys, exactly like the full path) ---
        mov   @rambuf+52,tmp0       ; \ VDP target
        ai    tmp0,linenum.width    ; | Text starts at column linenum.width
        mov   @rambuf+54,tmp1       ; | Frame buffer source
        li    tmp2,colrow-linenum.width ; / Bytes of text per row
        bl    @xpym2v
        ;--- Draw the gutter: the line number when the row is
        ; inside the editor buffer, blanks below it ---
        mov   @rambuf+56,tmp0       ; Line number of this row (base 1)
        dec   tmp0                  ; Index in the editor buffer (base 0)
        c     tmp0,@edb.lines       ; Row inside the buffer?
        jlt   fb.dumpdirty.gtnumber
        ;------------------------------------------------------
        ; Below the buffer: number only when text was typed into
        ; the row - the frame buffer holds it until it is packed,
        ; and the status line already counts it as a line.
        ;------------------------------------------------------
        mov   @rambuf+54,tmp1       ; Frame buffer source
        clr   tmp0
        movb  *tmp1,tmp0            ; First character of the row
                                    ; (MOVB lands the byte in the HIGH
                                    ; half - the >0000 compare catches
                                    ; either half, same as fb.linenum.dump)
        ci    tmp0,>0000            ; Empty row?
        jeq   fb.dumpdirty.gtblank
fb.dumpdirty.gtnumber:
        mov   @rambuf+56,tmp0       ; Line number (base 1)
        mov   tmp0,@parm1
        bl    @mknum                ; \ i p0  = Pointer to 16-bit number
              data parm1            ;   (right aligned, leading 0's
              data rambuf           ;    replaced by blanks)
              byte 48               ;   ASCII offset for digit 0
              byte 32               ;   Fill character
        li    tmp1,rambuf           ; Digits, column 0
        mov   @rambuf+52,tmp0       ; VDP target
        li    tmp2,5                ; Five digit columns
        bl    @xpym2v
        ;------------------------------------------------------
        ; Separating blank at column linenum.width-1
        ;------------------------------------------------------
        mov   @rambuf+52,tmp0
        ai    tmp0,linenum.width-1
        li    tmp1,gut.sep          ; Bank-local copy of the separating
                                    ; blank (the original linenum.blank
                                    ; lives in bank 4's fb.linenum.asm -
                                    ; a bank 4 ROM address would be
                                    ; unreadable from here)
        clr   tmp2
        inc   tmp2                  ; One byte
        bl    @xpym2v
        jmp   fb.dumpdirty.gtadvance
        ;------------------------------------------------------
        ; Row below the editor buffer: blank the whole gutter
        ;------------------------------------------------------
fb.dumpdirty.gtblank:
        mov   @rambuf+52,tmp0       ; VDP target, column 0
        li    tmp1,gut.blanks       ; Bank-local copy (see gut.sep above)
        li    tmp2,linenum.width
        bl    @xpym2v
        ;------------------------------------------------------
        ; Step the pointers to the next row. Pitches mirror
        ; fb.linenum.dump.advance symbolically: VDP rows are
        ; colrow apart, frame buffer rows @fb.colsline apart
        ; (both 80 in every supported mode - kept symbolic so
        ; the two routines can never drift apart).
        ;------------------------------------------------------
fb.dumpdirty.gtadvance:
        dec   @rambuf+50            ; One row less (post-decrement,
                                    ; fb.linenum.dump.advance form)
        inc   @rambuf+48            ; Next row index
        mov   @rambuf+52,tmp0
        ai    tmp0,colrow           ; Next VDP row
        mov   tmp0,@rambuf+52
        mov   @rambuf+54,tmp0
        a     @fb.colsline,tmp0     ; Next frame buffer row
        mov   tmp0,@rambuf+54
        inc   @rambuf+56            ; Next line number
        jmp   fb.dumpdirty.gut.loop

***************************************************************
* Gutter constants - byte-identical copies of fb.linenum.asm's
* linenum.blank / linenum.blanks. Duplicated here because the
* originals assemble into BANK 4 and their ROM addresses are
* unreachable while bank 4 is switched out (distinct names keep
* the symbol tables unambiguous).
***************************************************************
gut.sep         byte  >20,>00    ; Separating blank (space)
               even
gut.blanks      byte  >20,>20    ; Blank gutter for rows below
               byte  >20,>20    ; the last line of the buffer
               byte  >20,>20
               even
