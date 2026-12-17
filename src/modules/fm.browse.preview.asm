* FILE......: fm.browse.preview.asm
* Purpose...: File Manager - Preview the selected catalog file

***************************************************************
* fm.browse.preview
* Preview the selected catalog file in the preview pane
***************************************************************
* Called by task.file.preview (TMGR slot 6) through a far jump.
* fm.browse.fname.set arms a request on every selection change
* while the preview mode is on; the key path never touches the
* disk itself.
*--------------------------------------------------------------
* INPUT
* @pv.idx = Catalog index the request was armed for
*--------------------------------------------------------------
* OUTPUT
* none; the preview pane (columns 27-80) shows the first lines
* of the selected file, or a hint
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1 saved; tmp2-tmp4 clobbered - callers must not hold
* live values in them across this call
*--------------------------------------------------------------
* Remarks
* The guards and the deferral live here, because the task stub
* is kept minimal on purpose (bank 0 has only a handful of free
* bytes):
*
* - requests that can no longer be honored are dropped: preview
*   mode off, browser closed, selection moved on;
* - a request is postponed while a key is held or a file
*   operation is running - the same two conditions the deferred
*   favorites and history writes check - so browsing stays
*   snappy and fh.struct is never used from two places;
* - DIS/FIX (type 1) and DIS/VAR (type 2) files are read through
*   the shared protocol (fh.file.open / fh.file.read.rec /
*   fh.file.close, bank 2) and rendered record by record, the
*   bytes exactly as the editor shows them when loading the
*   file; every other file type gets a hint.
*
* The default DIS/VAR 80 PAB template is reached by passing
* @fh.pabtpl.ptr = 0: fh.file.pab falls back to the template in
* bank 2, which is legal because the callee dereferences it
* while bank 2 is mapped (the farjump contract).
********|*****|*********************|**************************
fm.browse.preview:
        .pushregs 2                 ; Push return address and tmp0/tmp1
        ;------------------------------------------------------
        ; Guards: drop requests that can no longer be honored.
        ; The conditional branches stay close; the far targets
        ; (drop/defer, at the bottom) use the long b @ form.
        ;------------------------------------------------------
        mov   @pv.on,tmp0           ; Preview mode still on?
        jne   fm.browse.preview.g1
        b     @fm.browse.preview.drop
fm.browse.preview.g1:
        mov   @cmdb.dialog,tmp0     ; Browser still open?
        ci    tmp0,id.dialog.open
        jhe   fm.browse.preview.g2
        b     @fm.browse.preview.drop
fm.browse.preview.g2:
        ci    tmp0,id.dialog.run
        jle   fm.browse.preview.g3
        b     @fm.browse.preview.drop
fm.browse.preview.g3:
        mov   @pv.idx,tmp0          ; Selection unchanged since
        c     tmp0,@cat.shortcut.idx ; the request was armed?
        jeq   fm.browse.preview.g4
        b     @fm.browse.preview.drop
fm.browse.preview.g4:
        movb  @>8375,tmp0           ; Read actual held key
        srl   tmp0,8
        ci    tmp0,>00ff            ; No key held?
        jeq   fm.browse.preview.g5
        b     @fm.browse.preview.defer
fm.browse.preview.g5:
        mov   @fh.fopmode,tmp0      ; File operation running?
        jeq   fm.browse.preview.take
        b     @fm.browse.preview.defer
                                    ; (fh.struct is shared)
        ;------------------------------------------------------
        ; Take the request and clear the content area
        ;------------------------------------------------------
fm.browse.preview.take:
        clr   @pv.pending
        li    tmp0,3
        mov   tmp0,@pv.row          ; First content row
        bl    @fm.browse.preview.clear
        ;------------------------------------------------------
        ; Filetype of the selected entry: DIS/FIX and DIS/VAR
        ; are 80-column text files, everything else gets a hint
        ;------------------------------------------------------
        mov   @cat.shortcut.idx,tmp0
        movb  @cat.ftlist(tmp0),tmp0
        srl   tmp0,8                ; MSB to LSB
        ci    tmp0,1                ; DIS/FIX (type 1)?
        jeq   fm.browse.preview.fix
        ci    tmp0,2                ; DIS/VAR (type 2)?
        jeq   fm.browse.preview.var
        b     @fm.browse.preview.hint
        ;------------------------------------------------------
        ; Open the file: DIS/FIX and DIS/VAR differ in the
        ; record format byte of the PAB; the default template
        ; declares the same 80-byte record length either way
        ;------------------------------------------------------
fm.browse.preview.fix:
        li    tmp0,io.seq.inp.dis.fix
        b     @fm.browse.preview.open
fm.browse.preview.var:
        li    tmp0,io.seq.inp.dis.var
fm.browse.preview.open:
        mov   tmp0,@fh.filetype     ; Display, sequential, fix/var
        li    tmp0,cat.fullfname
        mov   tmp0,@fh.fname.ptr    ; Device and filename
        clr   @fh.pabtpl.ptr        ; Default template, 80-byte records
        seto  @fh.reclen.pref       ; Records length-prefixed
        li    tmp0,pv.buf
        mov   tmp0,@fh.ram.ptr      ; Record destination
        bl    @fh.file.open         ; \ stub -> bank 2
                                    ; / o  @outparm1, @fh.pabstat
        mov   @outparm1,tmp0
        ci    tmp0,0
        jeq   fm.browse.preview.record
        b     @fm.browse.preview.operr
                                    ; Open failed -> error hint
fm.browse.preview.record:
        ; Pane full? Stop reading and close the file
        mov   @pv.row,tmp0
        mov   @cat.norowscol,tmp1
        inc   tmp1
        inc   tmp1                  ; Last content row
        c     tmp0,tmp1
        jle   fm.browse.preview.rec
        b     @fm.browse.preview.close
fm.browse.preview.rec:
        ;------------------------------------------------------
        ; Read one record
        ;------------------------------------------------------
        bl    @fh.file.read.rec     ; \ stub -> bank 2
                                    ; / o  @outparm1, @fh.reclen
        mov   @outparm1,tmp0
        ci    tmp0,0
        jeq   fm.browse.preview.len
        b     @fm.browse.preview.close
                                    ; EOF or I/O error: keep what
                                    ; was rendered, close and stop
fm.browse.preview.len:
        ;------------------------------------------------------
        ; Render the record: clip it to the pane width; an empty
        ; record reads as a blank row
        ;------------------------------------------------------
        mov   @fh.reclen,tmp0
        jeq   fm.browse.preview.blank
        ci    tmp0,54
        jle   fm.browse.preview.render
        li    tmp0,>3600            ; 54 columns
        movb  tmp0,@pv.buf+1        ; Clip the length byte
fm.browse.preview.render:
        mov   @pv.row,tmp0
        sla   tmp0,8
        ori   tmp0,26               ; Column 27 (X=26, zero based)
        mov   tmp0,@wyx
        li    tmp1,pv.buf+1         ; Length byte and data
        bl    @xutst0               ; Display the record
                                    ; \ i  tmp1 = Pointer to string
                                    ; / i  @wyx = Cursor position
        inc   @pv.row
        b     @fm.browse.preview.record
fm.browse.preview.blank:
        inc   @pv.row               ; Empty record: blank row
        b     @fm.browse.preview.record
        ;------------------------------------------------------
        ; Open failed: error hint
        ;------------------------------------------------------
fm.browse.preview.operr:
        bl    @fh.file.close        ; Clear the operation state
        bl    @putat
              byte 3,26
              data txt.preview.err
        b     @fm.browse.preview.exit
        ;------------------------------------------------------
        ; Hint: file type without a preview
        ;------------------------------------------------------
fm.browse.preview.hint:
        bl    @putat
              byte 3,26
              data txt.preview.nopreview
        b     @fm.browse.preview.exit
        ;------------------------------------------------------
        ; Close the file on every exit from the read path
        ;------------------------------------------------------
fm.browse.preview.close:
        bl    @fh.file.close
        b     @fm.browse.preview.exit
        ;------------------------------------------------------
        ; Postpone: re-arm slot 6 and keep the request
        ;------------------------------------------------------
fm.browse.preview.defer:
        bl    @rsslot               ; \ Reset loop counter slot 6
              data 6                ; /
        b     @fm.browse.preview.exit
        ;------------------------------------------------------
        ; Drop a stale request
        ;------------------------------------------------------
fm.browse.preview.drop:
        clr   @pv.pending
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
fm.browse.preview.exit:
        .popregs 2                  ; Pop registers and return to caller

***************************************************************
* fm.browse.preview.clear
* Erase the preview content area
***************************************************************
*  bl   @fm.browse.preview.clear
*--------------------------------------------------------------
*  INPUT
*  @pv.row = First content row
*--------------------------------------------------------------
*  Register usage
*  tmp0-tmp4 clobbered; the file list area is not touched
***************************************************************
fm.browse.preview.clear:
        .pushregs 3                 ; Push return address and tmp0-tmp2
        ;------------------------------------------------------
        ; SIT address of the first content row, column 27
        ;------------------------------------------------------
        mov   @pv.row,tmp0
        li    tmp1,80
        mpy   tmp0,tmp1             ; tmp2 = row * 80
        li    tmp3,vdp.sit.base + 26
        a     tmp2,tmp3             ; SIT row start
        ;------------------------------------------------------
        ; Fill the SIT rows with blanks
        ;------------------------------------------------------
        mov   @cat.norowscol,tmp4   ; Content rows
fm.browse.preview.clear.sit:
        mov   tmp3,tmp0
        li    tmp1,32
        li    tmp2,54
        bl    @xfilv                ; Fill 54 columns
        ai    tmp3,80
        dec   tmp4
        jne   fm.browse.preview.clear.sit
        ;------------------------------------------------------
        ; TAT address of the first content row
        ;------------------------------------------------------
        mov   @pv.row,tmp0
        li    tmp1,80
        mpy   tmp0,tmp1
        li    tmp3,vdp.tat.base + 26
        a     tmp2,tmp3
        mov   @cat.norowscol,tmp4
        ;------------------------------------------------------
        ; Fill the TAT rows with the file area color
        ;------------------------------------------------------
fm.browse.preview.clear.tat:
        mov   tmp3,tmp0
        mov   @tv.color,tmp1
        srl   tmp1,8                ; MSB to LSB (framebuffer color)
        li    tmp2,54
        bl    @xfilv
        ai    tmp3,80
        dec   tmp4
        jne   fm.browse.preview.clear.tat
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
fm.browse.preview.clear.exit:
        .popregs 3                  ; Pop registers and return to caller

txt.preview.nopreview  stri 'No preview available.'
                   even
txt.preview.err        stri 'File error - no preview.'
                   even