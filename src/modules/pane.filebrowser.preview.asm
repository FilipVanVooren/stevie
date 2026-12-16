* FILE......: pane.filebrowser.preview.asm
* Purpose...: File browser. Preview pane chrome in preview mode

***************************************************************
* pane.filebrowser.preview
* Swap the three-column chrome for the preview pane chrome
***************************************************************
* bl   @pane.filebrowser.preview
*--------------------------------------------------------------
* INPUT
* @pv.on = Preview mode flag
*--------------------------------------------------------------
* OUTPUT
* none; in preview mode the preview half of the pane (columns
* 27-80) is cleared and carries a "Preview" header with an
* underline; in the three-column mode this routine does nothing
*--------------------------------------------------------------
* Register usage
* tmp0-tmp1 saved; tmp2-tmp4 clobbered
*--------------------------------------------------------------
* Remarks
* Called by pane.filebrowser (bank 4) after it drew the chrome
* of the three-column layout. The erase covers rows 1 to the
* bottom of the separator lines - the same span the vertical
* lines use - and wipes the second and third column header,
* their underline and the column-51 separator in one pass, so
* no frame ever shows leftover three-column chrome.
********|*****|*********************|**************************
pane.filebrowser.preview:
        .pushregs 2                 ; Push return address and tmp0/tmp1
        ;------------------------------------------------------
        ; Three-column mode: nothing to do
        ;------------------------------------------------------
        mov   @pv.on,tmp0
        jeq   pane.filebrowser.preview.exit
        ;------------------------------------------------------
        ; Erase the preview half of the pane (rows 1 to the
        ; bottom of the separator lines, columns 27-80): SIT
        ; blanks first
        ;------------------------------------------------------
        li    tmp3,vdp.sit.base + 80 + 26
                                    ; Row 1, column 27
        li    tmp4,pane.botrow - cmdb.rows - 1
                                    ; Rows to erase
pane.filebrowser.preview.sit:
        mov   tmp3,tmp0
        li    tmp1,32
        li    tmp2,54
        bl    @xfilv                ; Fill 54 columns
        ai    tmp3,80
        dec   tmp4
        jne   pane.filebrowser.preview.sit
        ;------------------------------------------------------
        ; TAT rows with the file area color
        ;------------------------------------------------------
        li    tmp3,vdp.tat.base + 80 + 26
        li    tmp4,pane.botrow - cmdb.rows - 1
pane.filebrowser.preview.tat:
        mov   tmp3,tmp0
        mov   @tv.color,tmp1
        srl   tmp1,8                ; MSB to LSB (framebuffer color)
        li    tmp2,54
        bl    @xfilv
        ai    tmp3,80
        dec   tmp4
        jne   pane.filebrowser.preview.tat
        ;------------------------------------------------------
        ; "Preview" header and the underline under it
        ;------------------------------------------------------
        bl    @putat
              byte 1,26
              data txt.preview.header
        bl    @hchar                ; Same character as the other
              byte 2,26,1,54        ; underlines
              data EOL
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
pane.filebrowser.preview.exit:
        .popregs 2                  ; Pop registers and return to caller

txt.preview.header  stri 'Preview'
                    even