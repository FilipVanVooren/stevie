* FILE......: edk.cmdb.replace.asm
* Purpose...: Actions in dialog "Replace"

***************************************************************
* edk.act.cmdb.replace.enter
* ENTER in dialog "Replace". Step 1 keeps the text to replace and
* asks for the replacement text. Step 2 keeps the replacement text,
* scans, and arms the prompt that walks the matches.
***************************************************************
* b   @edk.act.cmdb.replace.enter
*--------------------------------------------------------------
* INPUT
* @cmdb.dialog = id.dialog.replace or id.dialog.replace.with
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* tmp0
********|*****|*********************|**************************
edk.act.cmdb.replace.enter:
        .pushregs 0                 ; Push return address and registers on stack
        ;-------------------------------------------------------
        ; Step 1 - text to replace
        ;-------------------------------------------------------
        mov   @cmdb.dialog,tmp0     ; Which step is the dialog in?
        ci    tmp0,id.dialog.replace
        jeq   edk.act.cmdb.replace.find
        ;-------------------------------------------------------
        ; Step 2 - replacement text. An empty replacement deletes
        ; every match, so there is no check on the input length.
        ;-------------------------------------------------------
        bl    @cpym2m
              data cmdb.cmdall,edb.rpl.str,80
                                    ; Save replacement string

        movb  @cmdb.cmdlen,tmp0     ; \ Get length of replacement string
        srl   tmp0,8                ; | MSB to LSB
        mov   tmp0,@edb.rpl.strlen  ; / Save replacement string length
        ;-------------------------------------------------------
        ; The scan takes the search string from the command
        ; buffer, so put it back before scanning.
        ;-------------------------------------------------------
        bl    @cpym2m
              data edb.srch.str,cmdb.cmdall,80
                                    ; Restore text to replace
        ;-------------------------------------------------------
        ; Arm the prompt that walks the matches, then hide the
        ; command buffer. The prompt has no panel of its own - the
        ; matches have to stay on screen - so it keeps a dialog ID
        ; to scope its keys (see keymap_actions.editor) and shows
        ; its key list in the bottom status line (pane.botline).
        ; Hiding before the scan lets edb.find.replace.dump use the
        ; whole screen, and leaves the cursor on the first match.
        ;-------------------------------------------------------
        li    tmp0,id.dialog.replace.confirm
        mov   tmp0,@cmdb.dialog     ; Arm the prompt keys

        bl    @pane.cmdb.hide       ; Full screen for the matches
        seto  @fb.status.dirty      ; Show the prompt in the bottom line
        ;-------------------------------------------------------
        ; Scan for matches and position on the first one
        ;-------------------------------------------------------
        bl    @edb.find.replace.start

        mov   @outparm1,tmp0        ; Anything to replace?
        jeq   edk.act.cmdb.replace.nohits
                                    ; No, disarm and back to the editor

        jmp   edk.act.cmdb.replace.enter.exit
        ;-------------------------------------------------------
        ; Step 1 - keep the text to replace and continue
        ;-------------------------------------------------------
edk.act.cmdb.replace.find:
        bl    @cmdb.cmd.getlength   ; Get length of input
        mov   @outparm1,tmp0        ; Empty input?
        jeq   edk.act.cmdb.replace.enter.exit
                                    ; Yes, stay in the dialog

        bl    @cpym2m
              data cmdb.cmdall,edb.srch.str,80
                                    ; Save text to replace

        movb  @cmdb.cmdlen,tmp0     ; \ Get length of text to replace
        srl   tmp0,8                ; | MSB to LSB
        mov   tmp0,@edb.srch.strlen ; / Save search string length

        bl    @dialog.replace.with  ; Ask for the replacement text
        jmp   edk.act.cmdb.replace.enter.exit
        ;-------------------------------------------------------
        ; Nothing found to replace
        ;-------------------------------------------------------
edk.act.cmdb.replace.nohits:
        bl    @cmdb.dialog.close    ; Back to the editor
        ;-------------------------------------------------------
        ; Exit. R11 points to the keyboard hook, so returning from
        ; the action resumes scanning the keyboard.
        ;-------------------------------------------------------
edk.act.cmdb.replace.enter.exit:
        .popregs 0                  ; Pop registers and return to caller

***************************************************************
* edk.act.cmdb.replace.one
* SPACE - replace the current match and goto the next one
***************************************************************
* b   @edk.act.cmdb.replace.one
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* none
********|*****|*********************|**************************
edk.act.cmdb.replace.one:
        .pushregs 0                 ; Push return address and registers on stack
        abs   @edb.srch.matches     ; Any match left? <FCTN-4> resets them
        jeq   edk.act.cmdb.replace.one.disarm
        ;-------------------------------------------------------
        bl    @edb.find.replace.one ; Replace current match, next match
        jmp   edk.act.cmdb.replace.one.exit
        ;-------------------------------------------------------
        ; Nothing left to replace, so give the keys back to the editor
        ;-------------------------------------------------------
edk.act.cmdb.replace.one.disarm:
        bl    @cmdb.dialog.close    ; Disarm the prompt
edk.act.cmdb.replace.one.exit:
        .popregs 0                  ; Pop registers and back to editor main

***************************************************************
* edk.act.cmdb.replace.skip
* 'N' - goto the next match without replacing the current one
***************************************************************
* b   @edk.act.cmdb.replace.skip
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* none
********|*****|*********************|**************************
edk.act.cmdb.replace.skip:
        .pushregs 0                 ; Push return address and registers on stack
        abs   @edb.srch.matches     ; Any match left? <FCTN-4> resets them
        jeq   edk.act.cmdb.replace.skip.disarm
        ;-------------------------------------------------------
        bl    @edb.find.replace.skip; Walk on to the next match
        jmp   edk.act.cmdb.replace.skip.exit
        ;-------------------------------------------------------
        ; Nothing left to walk, so give the keys back to the editor
        ;-------------------------------------------------------
edk.act.cmdb.replace.skip.disarm:
        bl    @cmdb.dialog.close    ; Disarm the prompt
edk.act.cmdb.replace.skip.exit:
        .popregs 0                  ; Pop registers and back to editor main

***************************************************************
* edk.act.cmdb.replace.all
* 'A' - replace the current match and all matches that follow it
***************************************************************
* b   @edk.act.cmdb.replace.all
*--------------------------------------------------------------
* INPUT
* none
*--------------------------------------------------------------
* OUTPUT
* none
*--------------------------------------------------------------
* Register usage
* none
********|*****|*********************|**************************
edk.act.cmdb.replace.all:
        .pushregs 0                 ; Push return address and registers on stack
        ;-------------------------------------------------------
        ; Disarm the prompt first, so the busy indicator and the
        ; result report own the status lines.
        ;-------------------------------------------------------
        bl    @cmdb.dialog.close    ; Back to the editor

        bl    @edb.find.replace.all ; Replace the remaining matches
        .popregs 0                  ; Pop registers and back to editor main
