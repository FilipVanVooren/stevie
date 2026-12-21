* FILE......: tv.uint16.unpack.asm
* Purpose...: Unpack 16bit unsigned integer to string

***************************************************************
* tv.uint16.unpack
* Unpack 16bit unsigned integer to string
***************************************************************
* bl @tv.uint16.unpack
*--------------------------------------------------------------
* INPUT
* @parm1 = 16bit unsigned integer
*--------------------------------------------------------------
* OUTPUT
* @uint16.unpacked = Length-prefixed string with unpacked uint16
*                    (6 bytes max)
*--------------------------------------------------------------
* Register usage
* tmp0
***************************************************************
tv.uint16.unpack:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Initialize
        ;------------------------------------------------------
        ; CONFIG bit 0 is mknum's "display the number at the
        ; current YX" flag - and it leaks: spectra2's xpym2m
        ; odd-address path (cpyodd) sets it as a word-copy flag
        ; and never clears it, so any odd xpym2m before this
        ; call would make mknum paint the digits over whatever
        ; row @wyx happens to point at (the buffer-list dialog
        ; hit exactly that - every row suffix copy is an odd
        ; xpym2m, and the next row's unpack painted the count
        ; onto the previous row). unpack is convert-only - the
        ; callers display @uint16.unpacked themselves - so the
        ; flag is cleared here, once, for every caller.
        andi  config,>7fff
        bl    @mknum                ; Convert unsigned number to string
              data parm1            ; \ i p0  = Pointer to 16bit unsigned number
              data rambuf           ; | i p1  = Pointer to 5 byte string buffer
              byte 48               ; | i p2H = Offset for ASCII digit 0
              byte 32               ; / i p2L = Char for replacing leading 0's

        li    tmp0,uint16.unpacked
        clr   *tmp0+                ; Clear string 01
        clr   *tmp0+                ; Clear string 23
        clr   *tmp0+                ; Clear string 34

        bl    @trimnum              ; Trim unsigned number string
              data rambuf           ; \ i p0  = Pointer to 5 byte string buffer
              data uint16.unpacked  ; | i p1  = Pointer to output buffer
              data 32               ; / i p2  = Padding char to match against
        ;-------------------------------------------------------
        ; Exit
        ;-------------------------------------------------------
tv.uint16.unpack.exit:
        .popregs 0                  ; Pop registers and return to caller
