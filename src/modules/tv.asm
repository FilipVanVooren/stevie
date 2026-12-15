* FILE......: tv.asm
* Purpose...: Initialize editor

***************************************************************
* tv.init
* Initialize editor settings
***************************************************************
* bl @tv.init
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0,tmp1,tmp2
*--------------------------------------------------------------
* Notes
***************************************************************
tv.init:
        .pushregs 2                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Initialize
        ;------------------------------------------------------
        li    tmp0,1                ; \ Set default color scheme
        mov   tmp0,@tv.colorscheme  ; /

        clr   @tv.task.oneshot      ; Reset pointer to oneshot task
        soc   @wbit10,config        ; Assume ALPHA LOCK is down

        li    tmp0,fj.bottom
        mov   tmp0,@tv.fj.stackpnt  ; Set pointer to farjump return stack

        clr   @tv.specmsg.ptr       ; No special message        
        ;------------------------------------------------------
        ; Set defaults
        ;------------------------------------------------------
        bl    @cpym2m
              data def.printer.fname,tv.printer.fname,7

        bl    @cpym2m
              data def.clip.fname.a,tv.clip.fname,10

        bl    @cpym2m
              data def.device,tv.devpath,6

        clr   @edb.autoinsert       ; Set AutoInsert off by default
        clr   @tv.show.linelen      ; Show line length off by default
        clr   @tv.skip.browser      ; Reset "skip filebrowser" flag
        clr   @edb.autolock         ; Lock a file after loading off by default.
                                    ; The AUTOLOCK option of the settings file
                                    ; can turn it on. Only here may this default
                                    ; be set: tv.reset runs inside fm.loadfile
                                    ; and would undo a setting read from file.

        li    tmp0,>ffff            ; Track the file history on by default.
        mov   tmp0,@cfg.hist.enabled ; The HISTORY option of the settings file
                                    ; can switch it off again.

        clr   @cfg.hist.resume      ; Resume the most recent file off by
                                    ; default: it changes what the editor
                                    ; shows at startup. The RESUME option of
                                    ; the settings file can turn it on.

        li    tmp0,13               ; \
        mov   tmp0,@tv.lineterm     ; | MSB = 00 Line termination mode off
                                    ; / LSB = 13 Carriage return
        ;-------------------------------------------------------
        ; Exit
        ;-------------------------------------------------------
tv.init.exit:
        .popregs 2                  ; Pop registers and return to caller
