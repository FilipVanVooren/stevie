***************************************************************
* FILE......: fm.delfile.guard.asm
* Purpose...: Refuse deleting a file open in a buffer (Q3)
***************************************************************
* Delete guard (decision Q3): refuses to delete a file that is open
* in a buffer - the buffer would keep a copy of a file gone from the
* disk. Looks the descriptor up via _edb.file.find and messages
* "File is open in buffer #N" on a hit; otherwise proceeds through
* the fm.delfile bank-2 stub. Lives in bank 8 because the message
* build needs room.
*
* Extracted verbatim from edb.file.asm on branch
* multifile-buffer-refactor (WIP-multi-file-buffer.md §34): pure
* move, no logic changes; routine banners kept as-is.

***************************************************************
* fm.delfile.guard
* Delete a file - refuse when it is open in a buffer (Q3)
***************************************************************
*  bl  @fm.delfile.guard       (called via rom.farjump: bank 8, slot 13)
*--------------------------------------------------------------
* INPUT
* @parm1 = Pointer to the length-prefixed file descriptor
*          (device + filename), exactly as fm.delfile receives
*          it
*--------------------------------------------------------------
* OUTPUT
* @outparm1 = fm.delfile's result passed through (0 success,
*            >ffff failed); >ffff also when the file is open in
*            a buffer - the refusal is messaged and the delete
*            never runs
*--------------------------------------------------------------
* Remarks
* Decision Q3 (WIP-multi-file-buffer.md §3.6/§9): a file that
* is open in a buffer cannot be deleted - the buffer would keep
* a copy of a file that is gone from the disk. The check is the
* open flow's dedupe lookup (_edb.file.find, case-insensitive),
* and the refusal names the buffer by its slot number (Q10):
* "File is open in buffer #N" on the error line.
*
* The guard lives in bank 8 rather than next to fm.delfile in
* bank 2 (~10 B free) because the lookup is edb.file machinery
* and the message build needs room. The proceed path calls
* fm.delfile through a bank-2 stub; the descriptor rides the
* stack across the lookup because the table helpers clobber
* @parm1 (edb.file.prepare saves it the same way).
*
* Message build: the prefix string is RAM-resident (data.strings
* lives in the resident runtime), the digits are appended by hand
* (slot numbers run 1..edb.table.max, so one or two), and the
* length byte is fixed up last. The slot number rides the stack
* across the prefix copy (xpym2m clobbers tmp0-tmp2); the message
* spans rambuf[0..26] at most.
********|*****|*********************|**************************
fm.delfile.guard:
        .pushregs 2
        ;------------------------------------------------------
        ; Open in a buffer? The table helpers clobber @parm1
        ; (xsams.page.set under _edb.table.enter/exit), so the
        ; descriptor rides the stack across the lookup -
        ; edb.file.prepare saves it the same way.
        ;------------------------------------------------------
        dect    stack
        mov     @parm1,*stack               ; [descriptor]
        bl      @_edb.file.find             ; @outparm1 = slot / >ffff
        mov     @outparm1,tmp0
        ci      tmp0,>ffff
        jeq     fm.delfile.guard.proceed    ; Not open -> delete
        ;------------------------------------------------------
        ; Refuse: "File is open in buffer #N" (N = slot + 1, Q10).
        ; The descriptor is not needed here - drop the slot so
        ; both exits leave the stack balanced.
        ;------------------------------------------------------
        ai      stack,2                     ; Discard [descriptor]
        inc     tmp0                        ; Slot number, 1-based
        dect    stack
        mov     tmp0,*stack                 ; [N] - xpym2m clobbers tmp0-tmp2
        li      tmp0,txt.err.openbuf        ; Prefix (RAM-resident)
        li      tmp1,rambuf                 ; Copy destination
        li      tmp2,25                     ; [len] + 24 chars
        bl      @xpym2m                     ; Copy the prefix
        mov     *stack,tmp0                 ; N
        ai      stack,2                     ; Pop [N]
        ;---- Append the digit(s) at rambuf+25 ----
        ; Characters are MSB-aligned and movb stores the high byte, so the
        ; digit is built as '0' + (N << 8). A leaves its sum in the second
        ; operand (edb.line.pack.fb's align16 relies on that).
        li      tmp1,rambuf+25
        ci      tmp0,>000a
        jhe     fm.delfile.guard.two
        sla     tmp0,8                  ; N into the high byte
        li      tmp2,>3000              ; '0'
        a       tmp0,tmp2               ; tmp2 <- '0' + N
        movb    tmp2,*tmp1
        li      tmp2,>1900              ; Length byte = chars (25 = prefix 24 +
                                        ; digit). error.display reads the prefix
                                        ; as the character count and copies len+1
                                        ; bytes total (the length byte + the
                                        ; chars, WIP §22.3/§26 history); storing
                                        ; chars+1 here over-copied one byte past
                                        ; the digit and rendered it as a trailing
                                        ; garbage glyph - the sibling defect #160
                                        ; fixed producer-side in edk.act.save.all
                                        ; (commit 7428a825).
        li      tmp0,rambuf
        movb    tmp2,*tmp0
        jmp     fm.delfile.guard.messaged
fm.delfile.guard.two:
        li      tmp2,>3100              ; '1'
        movb    tmp2,*tmp1
        inc     tmp1
        ai      tmp0,-10                ; Unit digit 0
        sla     tmp0,8
        li      tmp2,>3000              ; '0'
        a       tmp0,tmp2               ; tmp2 <- '0' + unit
        movb    tmp2,*tmp1
        li      tmp2,>1A00              ; Length byte = chars (26 = prefix 24 +
                                        ; two digits); see the one-digit case for
                                        ; the chars-not-chars+1 convention (#160)
        li      tmp0,rambuf
        movb    tmp2,*tmp0
fm.delfile.guard.messaged:
        li      tmp1,rambuf
        mov     tmp1,@parm1
        bl      @error.display              ; bank-4 stub: to the error line
        li      tmp0,>ffff
        mov     tmp0,@outparm1              ; Refused = delete failed
        jmp     fm.delfile.guard.exit
fm.delfile.guard.proceed:
        mov     *stack+,@parm1              ; Restore the descriptor
        bl      @fm.delfile                 ; bank-2 stub: parm1 passes through
fm.delfile.guard.exit:
        .popregs 2
