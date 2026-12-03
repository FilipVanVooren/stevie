* FILE......: edk.cmdb.cfg.save.asm
* Purpose...: Action "Save options to settings file"

*---------------------------------------------------------------
* Save all Stevie options to the settings file on DSK1
*---------------------------------------------------------------
* Registered as action in keymap_actions.cmdb (dialog "Options")
*--------------------------------------------------------------
* Register usage
* tmp0
********|*****|*********************|**************************
edk.act.cmdb.cfg.save:
        .pushregs 0                 ; Push return address and registers on stack
        ;------------------------------------------------------
        ; Write the settings file
        ;------------------------------------------------------
        bl    @cfg.save             ; Save options to DSK1.STEVCFG
                                    ; \ o  @outparm1 = Result of the operation

        mov   @outparm1,tmp0        ; Get result of the save operation
        ci    tmp0,0                ; Are the settings saved?
        jne   edk.act.cmdb.cfg.save.error
                                    ; Yes, an I/O error occured
        ;------------------------------------------------------
        ; Show message "Settings saved"
        ;------------------------------------------------------
        bl    @hchar
              byte 0,50,32,20       ; Erase any previous message
              data EOL

        bl    @putat
              byte 0,52
              data txt.cfg.saved    ; Settings saved
        jmp   edk.act.cmdb.cfg.save.close
        ;------------------------------------------------------
        ; Show error line and status code of the DSR
        ;------------------------------------------------------
edk.act.cmdb.cfg.save.error:
        bl    @cpym2m
              data txt.cfg.failed   ; \ i  p0 = Source error message
              data tv.error.msg     ; | i  p1 = Destination buffer
              data 40               ; / i  p2 = Number of bytes to copy

        bl    @pane.errline.show    ; Show error line
                                    ; \ i  @tv.error.msg = Error message

        bl    @putnum               ; Convert unsigned number to string
              byte pane.botrow-1,32 ; \ i  p0 = Cursor YX position
              data fh.pabstat       ; | i  p1 = Pointer to status code
              data rambuf           ; | i  p2 = Pointer to work buffer (5)
              byte 48               ; | i  p3H= ASCII offset
              byte 32               ; / i  p3L= Fill character
        ;------------------------------------------------------
        ; Close the "Options" dialog
        ;------------------------------------------------------
edk.act.cmdb.cfg.save.close:
        bl    @cmdb.dialog.close    ; Close dialog
        ;-------------------------------------------------------
        ; Setup one shot task for removing overlay message
        ;-------------------------------------------------------
        li    tmp0,pane.topline.oneshot.clearmsg
        mov   tmp0,@tv.task.oneshot

        bl    @rsslot               ; \ Reset loop counter slot 3
              data 3                ; / for getting consistent delay
        ;------------------------------------------------------
        ; Exit
        ;------------------------------------------------------
edk.act.cmdb.cfg.save.exit:
        .popregs 0                  ; Pop registers and return to caller

txt.cfg.saved      stri 'Settings saved'
                   even
txt.cfg.failed     stri 'Failed saving DSK1.STEVCFG'
                   even
