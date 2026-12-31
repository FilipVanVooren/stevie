* FILE......: edb.find.asm
* Purpose...: Initialize memory used for editor buffer find functionality
***************************************************************
* edb.find.init
* Scan source code for search string
***************************************************************
*  bl   @edb.find.init
*--------------------------------------------------------------
* INPUT
* NONE
*--------------------------------------------------------------
* OUTPUT
* NONE
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
********|*****|*********************|**************************
edb.find.init:
        .pushregs 2                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Initialisation
        ;------------------------------------------------------
        ; The shared match index (edb.srch.idx.rtop/.ctop, fixed
        ; CPU RAM >f100->f6ff) deliberately SURVIVES this init.
        ; It used to be filled with >ff here, but edb.find.init
        ; also runs from tv.reset inside the file-open/carve tail
        ; (_edb.file.prepare.windows): that fill wiped the index
        ; of whatever buffer held an active search while a NEW
        ; file was opened or a free slot carved elsewhere. The
        ; count fields ride the 222-byte struct snapshot in the
        ; FCB slot and came back intact on the round-trip, so the
        ; symptom was a visible match count over a dead index -
        ; every nav chord read a >ffff line number and landed on
        ; EOF/the file's last line instead of the next match.
        ; Nothing needs the fill: every reader (fb.goto.nextmatch/
        ; prevmatch, edb.find.replace.*, pane.topline/botline,
        ; edb.file.slottag) gates on srch.matches <> 0 and only
        ; inspects entries below matches, and edb.find.scan
        ; refills the index entry-by-entry on every scan, so stale
        ; entries beyond a shorter rescan stay unreachable behind
        ; the same gate.

        clr   @edb.srch.offset      ; Reset offset into search results row index
        clr   @edb.srch.matches     ; Reset matches counter
        clr   @edb.srch.curmatch    ; Reset current match
        clr   @edb.srch.startln     ; 1st line to search
        mov   @edb.lines,@edb.srch.endln
                                    ; Last line to search
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------      
edb.find.init.exit:
        .popregs 2                  ; Pop registers and return to caller        
