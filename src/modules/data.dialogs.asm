* FILE......: data.dialogs.asm
* Purpose...: Strings used in dialogs

***************************************************************
*                       Strings
***************************************************************
txt.stevie:
        .ifeq vdpmode, 2480         ; F18a/PICO9918 24x80
            text '  Stevie 2.4.7    '
            even
        .endif

        .ifeq vdpmode, 3080         ; F18a/PICO9918 30x80
            text '  Stevie 2.4.7    '
            even
        .endif

        .ifeq vdpmode, 6080         ; PICO9918 60x80
            text '  Stevie 2.4.7    '  
            even
        .endif


;--------------------------------------------------------------
; Default key strings used in multiple dialogs
;--------------------------------------------------------------
txt.keys.default1  stri 'F9 Back  F3 Clear  ^0 TIPI  ^1-9 DSK1-9  ^A-C SCS1-3  ^I-G IDE1-3  '
col.keys.default1  byte 0,2,9,2,19,2,28,4,41,4,54,4,>ff
                   even

;--------------------------------------------------------------
; Shared strings used in multiple dialogs
;--------------------------------------------------------------
txt.hint.path      stri 'Path:'
                   even

txt.hint.sams      stri 'SAMS: ... free'
                   even

txt.hint.lineterm  stri 'Line termination character (ASCII) = ....'
                   even

txt.hint.filepicker:
                   stri 'FE/X up/down  ^E/X prev/next page  ^S/D column  ^V preview  SPACE UpDir'
                   even

;--------------------------------------------------------------
; Dialog "Open file"
;--------------------------------------------------------------
txt.head.open      byte 13,4,1
                   text ' Open file '
txt.hint.open      equ  txt.hint.filepicker
; Slot-panel lane: the Open dialog advertises the FCTN B chord that raises
; the "Load into buffer" slot panel (edk.act.cmdb.load.pick, bound only
; under id.dialog.open in data.keymap.actions - 40 chars, inside the 76-char
; hint2 budget from X=2).
txt.hint.open2     stri 'Enter filename, or FCTN B choose buffer.'
                   even
; The pre-slot-panel catalog wording. Append/Insert keep it: the FCTN B
; chord is NOT bound under those dialog IDs, so advertising it there would
; be dishonest. (dialog.fav.to.open re-points at id.dialog.open first, so
; it legitimately rides txt.hint.open2 above.)
txt.hint.catalog   stri 'Enter filename or pick file from catalog.'
                   even
; The keys of txt.keys.default1 plus ^K, which flags the selected
; file or directory in the favorites list. Not F1 - that is the
; delete-character key of the filename field.
txt.keys.open      stri 'F9 Back  F3 Clear  ^K Fav  ^0 TIPI  ^1-9 DSK1-9  ^A-C SCS1-3  ^I-G IDE1-3  '
col.keys.open      byte 0,2,9,2,19,2,27,2,36,4,49,4,62,4,>ff
                   even

;--------------------------------------------------------------
; Dialog "Save file"
;--------------------------------------------------------------
txt.head.save      byte 13,4,1
                   text ' Save file '
txt.head.save2     byte 22,4,1
                   text ' Save block to file '
txt.hint.save      stri 'Enter filename.'
txt.keys.save1     stri 'F9 Back  F3 Clear  F6 Line term=off  FH Home  FL EOL'
col.keys.save1     byte 0,2,9,2,19,2,37,2,46,2,>ff
                   even          

txt.keys.save2     stri 'F9 Back  F3 Clear  *F6 Line term=on  FH Home  FL EOL'
col.keys.save2     byte 0,2,9,2,19,3,37,2,46,2,>ff
                   even

;--------------------------------------------------------------
; Dialog "Append file"
;--------------------------------------------------------------
txt.head.append    byte 15,4,1
                   text ' Append file '
txt.hint.append    equ txt.hint.filepicker                   
txt.hint.append2   equ txt.hint.catalog
txt.keys.append    equ txt.keys.default1
col.keys.append    equ col.keys.default1
                   even

;--------------------------------------------------------------
; Open-into-buffer prompt (WIP stage-2b): raised by the bank-8
; machinery after a catalog pick. The strings live HERE because
; pane.cmdb.draw dereferences the pan* pointers from its own
; bank context - only the SAMS dialog pages (this dataset, copied
; to pages #2/#3 at boot by rom.dialogs2ram) are reachable from
; every bank. Bank 8 cannot include this file (residency rules:
; no further copies); dialog.loadbuf.fields in bank 9 wires them.
;
; Nav-lane wording revision (stacked on #179; owner directive "cursor
; keys to move up down and enter to pick slot or use the jump shortcut
; 1-9 and 0"): the hint names all three interaction legs - the FE/X
; cursor chords (the house spelling, txt.hint.bufs' lead-in), the ENTER
; pick, and the typed digit shortcuts. Default-select lane correction:
; the nav-era '(#1 auto if none)' clause described the RETIRED sentinel
; behavior (fresh prompts opened UNSELECTED and bare ENTER routed
; auto-#1). Under the default-select ruling a fresh raise ALWAYS
; pre-highlights - the FIRST FREE slot, or #1 when the table is full -
; so the parenthetical now discloses THAT truth ('free auto else #1')
; instead of a statement that is factually false. Byte accounting:
; 69 -> 66 (shrink-only by design); the live dataset copy sits in
; bank e's image and the b3/b9 copies are aorg >b000 label-only
; relocations, so shrinking never risks a headroom guard. The
; fail_full variant keeps NO 'auto' in its wording - loadbuf-targeting
; uses that absence as the normal-vs-error-stay discriminator.
; Hint-honesty law: every clause matches implemented behavior
; (edy_loadbuf_no_digits follows the highlight;
; dialog.loadbuf.defaultsel computes the pre-selection).
;--------------------------------------------------------------
txt.head.loadbuf     byte 20,4,1
                     text ' Load into buffer '
txt.hint.loadbuf     stri 'FE/X select  ENTER pick (free auto else #1)  1-9,0=slot  F9 cancel'
                     even
txt.hint.loadbuf2    stri 'Buffer in use - ENTER replace F9 cancel'
                     even
; Full-table error-stay hint (owner decision, option A): shown when the
; bare-ENTER auto target cannot allocate because every buffer is in use;
; the prompt survives and steers toward an explicit slot pick or F9.
; Nav-lane revision: FE/X navigation reaches the same D2 confirm-replace
; path the digits feed, so the steer names both. WORDING STILL FLAGGED
; FOR OWNER REVIEW. Wired by dialog.loadbuf.fields' >fffe mode.
txt.hint.loadbuf3    stri 'No free buffers - FE/X or digit picks a slot to replace'
                     even
; Legend mirroring the File Buffers composition ('ENTER Switch  FE/X
; Select  ...'): key tokens ENTER / FE/X / F9, marked below by their
; (start-column, length) pairs - the col.keys.hist derivation rule.
txt.keys.loadbuf     stri 'ENTER Pick  FE/X Select  F9 Cancel'
                     even
; Token spans in 'ENTER Pick  FE/X Select  F9 Cancel':
;   ENTER @0 len 5 | FE/X @12 len 4 | F9 @25 len 2
col.keys.loadbuf     byte 0,5,12,4,25,2,>ff
                     even

;--------------------------------------------------------------
; Dialog "Insert file"
;--------------------------------------------------------------
txt.head.insert    byte 23,4,1
                   text ' Insert file at line '
txt.hint.insert    equ txt.hint.filepicker
txt.hint.insert2   equ txt.hint.catalog
txt.keys.insert    equ txt.keys.default1
col.keys.insert    equ col.keys.default1
                   even

;--------------------------------------------------------------
; Dialog "Delete file"
;--------------------------------------------------------------
txt.head.delete    byte 15,4,1
                   text ' Delete file '
txt.hint.delete    equ txt.hint.filepicker
txt.hint.delete2   equ txt.hint.open2
txt.keys.delete    equ txt.keys.default1
col.keys.delete    equ col.keys.default1
                   even

;--------------------------------------------------------------
; Dialog "Print file"
;--------------------------------------------------------------
txt.head.print     byte 14,4,1
                   text ' Print file '
txt.head.print2    byte 15,4,1
                   text ' Print block '
txt.hint.print     stri 'Enter printer device name (PIO, PI.PIO, ...)'
txt.keys.print1    equ  txt.keys.save1
col.keys.print1    equ  col.keys.save1
txt.keys.print2    equ  txt.keys.save2
col.keys.print2    equ  col.keys.save2
                   even

;--------------------------------------------------------------
; Dialog "Run program image (EA5)"
;--------------------------------------------------------------
txt.head.run       byte 27,4,1
                   text ' Run program image (EA5) '
txt.info.run       stri 'Feature not yet available.'
txt.hint.run       equ  txt.hint.filepicker
txt.hint.run2      stri 'Enter filename or pick file from catalog.'
txt.keys.run       equ txt.keys.default1
col.keys.run       equ col.keys.default1
                   even

;--------------------------------------------------------------
; Dialog "Catalog"
;--------------------------------------------------------------
txt.head.dir       byte 11,4,1
                   text ' Catalog '
txt.hint.dir       equ  txt.hint.filepicker
txt.hint.dir2      stri 'Enter device name and path. Last character must be "."'
txt.keys.dir       equ txt.keys.default1
col.keys.dir       equ col.keys.default1
                   even

;--------------------------------------------------------------
; Dialog "Copy clipboard"
;--------------------------------------------------------------
txt.head.clipboard  byte 26,4,1
                    text ' Copy clipboard to line '
txt.info.clipboard  stri 'Clipboard [1-3]?'
txt.hint.clipboard  stri 'Press 1 to 3 to copy clipboard file, F7 to configure.'
txt.keys.clipboard  stri 'F9 Back  F7 Configure'
col.keys.clipboard  byte 0,2,9,2,>ff
                    even

;--------------------------------------------------------------
; Dialog "Goto line"
;--------------------------------------------------------------
txt.head.goto      byte 13,4,1
                   text ' Goto line '
txt.hint.goto      stri 'Type destination line number (or 0 for EOF) and press ENTER.'
txt.keys.goto      stri 'F9 Back  F3 Clear  ENTER Goto line'
col.keys.goto      byte 0,2,9,2,19,5,>ff
                   even

;--------------------------------------------------------------
; Dialog "Unsaved changes"
;--------------------------------------------------------------
txt.head.unsaved   byte 19,4,1
                   text ' Unsaved changes '
txt.info.unsaved   stri 'Warning! Unsaved changes in file.'
txt.hint.unsaved   stri 'Press F6 or SPACE to proceed. Press ENTER to save file.'
txt.keys.unsaved   stri 'F9 Back  F6/SPACE Proceed  ENTER Save all'
col.keys.unsaved   byte 0,2,9,8,27,5,>ff
                   even
; Key-explainer for the second hint line (user directive 2026-12-28): names
; what each bound key actually does in this dialog - F6/SPACE discards the
; changes and re-runs the interrupted action, ENTER routes through the save
; dialog, F9 returns to the editor. Wording derived from verified behaviour.
txt.hint2.unsav    stri 'F6/SPACE Continue without saving  ENTER Save  F9 Back'
                   even
; Verb suffixes for the dynamic pending-changes prompt (WIP §38 Variant B):
; the composer enumerates dirty slots; these sentences belong to the dialog
; that renders the prompt, chosen by dirty count. Singular/plural pair kept
; beside each other so agreement stays visible at a glance.
; Residency ruling (adversarial review, 2026-12-28): these two stria are an
; INTENTIONAL duplication of txt.dirty.has/.have in edb.file.dirty.asm - the
; dialog reads them from the bank-3 SAMS window while the composer's own
; workspace holds its copies for bank-8 callers; do not dedupe across banks.
txt.unsaved.has    stri ' has unsaved changes'
txt.unsaved.have   stri ' have unsaved changes'
                   even
; Raw-character mirrors of the two verb suffixes above (user fix round
; 2026-12-29, Item A): NO length prefix, so a copy site can never land
; on the len byte by accident. Correction (review round 2, W2): what the
; fix removed is the LENGTH-PREFIX / LABEL-ALIGNMENT dependency class -
; NOT any page-window dependency. These emit INSIDE the same >b000
; dialog window as the adjacent stria (as does tpl.quit.wrapper below),
; so callers MUST hold the dialog pages mapped while copying them
; (see dialog.unsaved.asm:53 on/off and the explicit re-assert in
; dialog.bufs.asm's quit branch). Byte lists are the verbatim characters:
; ' has unsaved changes' (20) and ' have unsaved changes' (21). Keep in
; sync with the txt.dirty.has/.have STRIA at the tail of
; edb.file.dirty.asm (the composer's own bank-8 copies).
tpl.unsaved.has    byte >20,>68,>61,>73,>20,>75,>6e,>73,>61,>76,>65,>64,>20,>63,>68,>61,>6e,>67,>65,>73
tpl.unsaved.have   byte >20,>68,>61,>76,>65,>20,>75,>6e,>73,>61,>76,>65,>64,>20,>63,>68,>61,>6e,>67,>65,>73
                   even

;--------------------------------------------------------------
; Dialog "Help"
;--------------------------------------------------------------
txt.head.about     byte 8,4,1
                   text ' Help '
txt.info.about     stri ''
txt.hint.about2    stri 'Report bugs and feature requests at:'
txt.hint.about     stri 'https://github.com/FilipVanVooren/stevie'
txt.keys.about     stri 'F9 Back   ENTER Close   SPACE Next Page'
col.keys.about     byte 0,2,10,5,24,5,>ff

txt.about.build    byte 69
                   text 'Build: '
                   copy "buildstr.asm"
                   text ' - Stevie 2.4.7 - (c)2018-2026 Filip Van Vooren '
                   even

;--------------------------------------------------------------
; Dialog "Main Menu"
;--------------------------------------------------------------
txt.head.menu      byte 13,4,1
                   text ' Main Menu '
txt.info.menu      stri 'File   Basic   Cart   Shortcuts   Options   Help   Lock   Quit'
pos.info.menu      byte 0,7,15,22,34,44,51,58,>ff
                   even
txt.info.menulock  stri 'File   Basic   Cart   Shortcuts   Options   Help   Unlock   Quit'
pos.info.menulock  byte 0,7,15,22,34,44,51,60,>ff
                   even
txt.hint.menu      stri ''
txt.keys.menu      stri 'F9 Close menu  ^K File Buffers'
col.keys.menu      byte 0,2,15,2,>ff
                   even
txt.keys.menu2     equ  txt.keys.menu
col.keys.menu2     equ  col.keys.menu
                   even

;--------------------------------------------------------------
; Dialog "File"
;--------------------------------------------------------------
txt.head.file      byte 8,4,1
                   text ' File '
; 'Recent/Favorites' (owner directive after the "Recent files" rename):
; the row carries TWO marked triggers - E routes to the recent-files
; picker (data.keymap.actions.asm uc.e -> dialog.hist) and F opens the
; favorites list (uc.f); both letters are bound per the keymap, so both
; show a marker. H stays bound to the same picker as a legacy trigger,
; unmarked (discoverability rides the manual and ^Y). Offsets: everything
; up to the last entry is unchanged; 'Recent' starts at 52, so E sits at
; 52+1=53, and 'Favorites' starts at
; 59, so F sits at 59 - its word's first char. Length 68 <= the 76-char
; pad budget from X=2, eight columns of slack before the right bar
; (locked variant: 59 <= 76, 'Recent'@43 -> E@44, 'Favorites'@50 -> F@50).
txt.info.file      stri 'New  Open  Save  Insert/Append  Delete  Print  Run  Recent/Favorites'
pos.info.file      byte 0,5,11,17,24,32,40,47,53,59,>ff
                   even
txt.info.filelock  stri 'New   Open   Save   Delete   Print   Run   Recent/Favorites'
pos.info.filelock  byte 0,6,13,20,29,37,44,50,>ff
                   even
txt.keys.file      stri 'F9 Back  SPACE Close menu'
col.keys.file      byte 0,2,9,5,>ff
                   even

;--------------------------------------------------------------
; Dialog "Recent files" (renamed from "File history" - user
; directive; identifiers/history-file machinery keep the old names)
;--------------------------------------------------------------
txt.head.hist      byte 16,4,1
                   text ' Recent files '
txt.hint.hist      stri 'FE/X select file  ENTER open  F1 delete'
txt.keys.hist      stri 'F9 Menu  ENTER Open  FE/X Select  F1 Delete'
col.keys.hist      byte 0,2,9,5,21,4,34,2,>ff
                   even
txt.hist.columns   stri ' Device and filename (most recent first)'
txt.hist.empty     stri ' Nothing recorded yet - load or save a file first'
txt.hist.none      byte 0                    ; Empty string, clears the command line
                   even

;--------------------------------------------------------------
; Dialog "File Buffers" - the buffer-list switcher (M2.2)
;--------------------------------------------------------------
txt.head.bufs      byte 16,4,1
                   text ' File Buffers '
txt.hint.bufs      stri 'FE/X select buffer  ENTER switch  1-0 jump  F6 close'
txt.keys.bufs      stri 'ENTER Switch  FE/X Select  1-0 Jump  F6 Close  F9 Back'
col.keys.bufs      byte 0,5,14,4,27,3,37,2,40,5,47,2,>ff
                   even
; Owner directive: the select-and-ENTER hint sentence. It rides the
; pane's second hint row (@cmdb.panhint2, drawn above txt.hint.bufs at
; botrow-3/botrow-4 - a row that renders blank otherwise), so the legend
; hint and the list geometry keep their places. Dialog-page string like
; its neighbours: read by pane.cmdb.draw while the dialog pages are mapped.
txt.hint.bufs2     stri 'Select a buffer and press ENTER.'
                   even
; The close-confirm hint (M2.4b), swapped into @cmdb.panhint while a
; dirty slot awaits the discard/cancel confirm. A dialog-page string
; on purpose: it is read by pane.cmdb.draw while the dialog pages are
; mapped (the same window the header/rule read), and the resident
; string segment (data.strings.asm) has no bank-0 headroom left.
txt.bufs.confirm   stri 'Unsaved changes - F6 discard, F9 cancel'
                   even
;--------------------------------------------------------------
; Dialog "Unsaved changes" - the quit confirm (WIP §17.5). The header
; names the dialog; the house-composed rows name the actions: the key
; list rides the BOTTOM STATUS LINE (@cmdb.pankeys + col.keys.quit
; markers, drawn at X=0 by pane.cmdb.draw) exactly like the buffer
; list and the id-101 unsaved dialog, and the explainer sentence takes
; the single hint row (@cmdb.panhint, botrow-2). The header is the
; shared txt.head.unsaved (defined above - dialog.unsaved uses it
; too), so there is no second definition here.
;--------------------------------------------------------------
; Quit-dialog polish round (owner test of the merged build): the owner
; asked for "the shortcuts ... in the bottom row, where the normal
; shortcuts are" - the string VERBATIM moved out of the retired
; txt.quit.shortcuts label into the house keys-row slot. SPACE stays
; dropped from the discard binding (deliberate FCTN/6 chord only;
; edk.act.quit.key swallows a stray SPACE).
; Marker columns (owner sign-off optional - house-pattern choice):
; pane.botline.keycolor pairs are (X column, repeat) ABSOLUTE bottom-
; row columns because the keys draw at X=0 - same convention as
; col.keys.bufs/col.keys.unsaved. Offsets within the 42-char string:
; 'F9'@0..1, 'F6'@9..10, 'ENTER'@28..32 (key tokens only, mirroring
; col.keys.unsaved which marks F9/F6-space/ENTER and no verbs).
txt.keys.quit      stri 'F9 Back  F6 Discard & Quit  ENTER Save all'
col.keys.quit      byte 0,2,9,2,28,5,>ff
                   even
; Explainer sentence (hint row, @cmdb.panhint, botrow-2): what each
; key achieves, for deliberation. Budget: the hint lines pad at 76
; chars from X=2 - the user-spec draft ('... F6 to discards all file
; changes and quit', ~79 chars) does not fit; grammar fixed and 'file'
; dropped from 'file changes' to stay inside the budget while keeping
; meaning and key names (74 chars).
txt.quit.explain   stri 'Press ENTER to save all modified files. F6 discards all changes and quits.'
; Retry-raise explainer (quit-dialog UX round): swapped into the SAME
; hint row when edk.act.quit.enter re-raises after save-all could not save
; everything (@dialog.quitmode = dialog.quitretry). The leftovers are by
; definition the slots saveall SKIPS - nameless New files and special
; files, whose name/device is unknowable for an automatic save - so the
; row says what they are and points at the two ways out: F9 back to save
; them manually, F6 to discard everything and quit. 74 chars, inside the
; 76-char hint budget.
txt.quit.explain.manual stri 'Nameless files cannot be saved - F9 to save manually, F6 to discard all'
; Raw wrapper mirror for the quit prompt sentence (Item B1): bank-3
; local, NO length prefix, so dialog.bufs copies 24 exact bytes with
; xpym2m and never touches a stria label-alignment assumption.
; EVEN alignment is load-bearing: dialog.bufs' quit branch pair-copies
; this template with word loads (mov *tmp0,tmp3), and an ODD source
; address makes that read come back one byte shifted (the same hazard
; class xpym2m's cpyodd path exists for): the rendered sentence then
; carried the byte before the template ('l' off the neighbouring keys
; text) and lost the wrapper's trailing space - 'lUnsaved changes in
; slot#1' instead of 'Unsaved changes in slot #1'. Do not rely on the
; neighbours' lengths to keep this even - pin it. The directive MUST be
; INDENTED: xas99 silently ignores an unindented pseudo-op (verified on
; 3.6.5 - a column-0 'even' emits no padding), which once made this pin
; a no-op and left the alignment to accident.
                   even
tpl.quit.wrapper   byte >55,>6e,>73,>61,>76,>65,>64,>20,>63,>68
                   byte >61,>6e,>67,>65,>73,>20,>69,>6e,>20,>73
                   byte >6c,>6f,>74,>20
                   even

;--------------------------------------------------------------
; Dialog "File Buffers"
;--------------------------------------------------------------
txt.bufs.colhead1  stri '#   Filename'
txt.bufs.colhead2  stri '* ', >1d, '     Lines'

;--------------------------------------------------------------
; Dialog "Favorites"
;--------------------------------------------------------------
txt.head.fav       byte 13,4,1
                   text ' Favorites '
txt.hint.fav       stri 'FE/X select file  ENTER open  F1 remove'
txt.keys.fav       stri 'F9 Menu  ENTER Open  FE/X Select  F1 Remove'
col.keys.fav       byte 0,2,9,5,21,4,34,2,>ff
                   even
txt.fav.columns    stri ' Device and filename'
txt.fav.empty      stri ' No favorites yet - flag one with ^K in the Open dialog'
txt.fav.none       byte 0                    ; Empty string, clears the command line
                   even

;--------------------------------------------------------------
; Dialog "Cart"
;--------------------------------------------------------------
txt.head.cart.type  byte 8,4,1
                    text ' Cart '
txt.info.cart.type  stri 'FinalGROM 99'
pos.info.cart.type  byte 0,>ff
txt.hint.cart.type2 stri 'Select currently inserted cartridge.'
txt.hint.cart.type  stri ''
txt.keys.cart.type  stri 'F9 Back  SPACE Close menu'
col.keys.cart.type  byte 0,2,9,5,>ff
                    even

;--------------------------------------------------------------
; Dialog "FinalGROM 99"
;--------------------------------------------------------------
txt.head.cart.fg99   byte 16,4,1
                     text ' FinalGROM 99 '
txt.hint.cart.fg99   stri 'Enter filename without .bin extension (max. 8 char).'
txt.hint.cart.fg992  stri 'Load cartridge from SD card. Image must be in same directory as Stevie.'
txt.keys.cart.fg99   stri 'F9 Back  F3 Clear  FH Home  FL EOL'
col.keys.cart.fg99   byte 0,2,9,2,19,2,28,2,>ff
                     even

;--------------------------------------------------------------
; Dialog "Basic"
;--------------------------------------------------------------
txt.head.basic     byte 9,4,1
                   text ' Basic '
txt.info.basic     stri 'Session:  TI Basic #1   TI Basic #2   TI Basic #3'
pos.info.basic     byte 20,34,48,>ff
txt.hint.basic2    stri 'To return type END (F9) in TI Basic'
txt.hint.basic     stri 'Press SPACE to unpack program from TI Basic session #? to line      '
txt.keys.basic     stri 'F9 Back  F5 AutoUnpack  SPACE Unpack program'
col.keys.basic     byte 0,2,9,2,24,5,>ff
                   even

txt.keys.basic2    stri 'F9 Back  *F5 AutoUnpack'
col.keys.basic2    byte 0,2,1,2,>ff
                   even

txt.keys.basic3    stri 'F9 Back'
col.keys.basic3    byte 0,2,>ff
                   even

;--------------------------------------------------------------
; Dialog "Options"
;--------------------------------------------------------------
txt.head.config    byte 11,4,1
                   text ' Options '
txt.info.config    stri 'Auto-Insert   Clipboard   Clock   Font   Line-Length   Save settings'
pos.info.config    byte 0,14,28,34,41,55,>ff
                   even
txt.info.conflock  stri 'Clipboard   Clock   Font   Line-Length   Save settings'
pos.info.conflock  byte 0,14,20,27,41,>ff
                   even
txt.keys.config    stri 'F9 Back  SPACE Close menu'
col.keys.config    byte 0,2,9,5,>ff
                   even

;--------------------------------------------------------------
; Dialog "Configure clipboard"
;--------------------------------------------------------------
txt.head.clipdev   byte 23,4,1
                   text ' Configure clipboard '
txt.hint.clipdev   stri 'Give device, path and filename prefix of clipboard file.'
txt.keys.clipdev   stri 'F9 Back  F3 Clear'
col.keys.clipdev   byte 0,2,9,2,>ff
                   even

;--------------------------------------------------------------
; Dialog "Configure font"
;--------------------------------------------------------------
txt.head.font      byte 18,4,1
                   text ' Configure font '
txt.info.font      stri 'Font:  1   2'
pos.info.font      byte 7,11,>ff
                   even

txt.hint.font      stri 'Pick desired font 1-2.'
txt.keys.font      stri 'F9 Back  SPACE Close menu'
col.keys.font      byte 0,2,9,5,>ff
                   even

;--------------------------------------------------------------
; Dialog "Shortcuts"
;--------------------------------------------------------------
txt.head.shortcuts byte 13,4,1
                   text ' Shortcuts '
txt.info.shortcuts stri 'Colors   Find/Replace   Goto   Ruler   Gutter   M1   M2'
                   even
                   ; "Find/Replace" carries two markers (F and R) like
                   ; "Insert/Append" in the File menu; ruler is marked on its
                   ; 'U' because 'R' opens Replace, and line numbers on the
                   ; 'T' of "Gutter" - 'G' and 'U' already open Goto and
                   ; Ruler. Last markers are the digits of M1/M2.
pos.info.shortcuts byte 0,9,14,24,32,41,49,54,>ff
                   even
txt.hint.shortcuts stri ' '
                   even
txt.keys.shortcuts stri 'F9 Back  SPACE Close menu'
col.keys.shortcuts byte 0,2,9,5,>ff
                   even

;--------------------------------------------------------------
; Dialog "Find"
;--------------------------------------------------------------
txt.head.find      byte 8,4,1
                   text ' Find '
txt.hint.find      stri ''
                   even                   
txt.hint.find2     stri 'Enter search string.'
                   even
txt.hint.find2.ci  stri 'Enter search string.  Ignoring case'
                   even
txt.keys.find      stri 'F9 Back  F3 Clear  FH Home  FL EOL  ^C Case'
col.keys.find      byte 0,2,9,2,19,2,28,2,36,2,>ff
                   even

;--------------------------------------------------------------
; Dialog "Replace"
;--------------------------------------------------------------
txt.head.replace   byte 11,4,1
                   text ' Replace '
txt.hint.replace   stri 'Enter text to replace.'
                   even
txt.hint.replace.ci stri 'Enter text to replace.  Ignoring case'
                   even
txt.hint.replace.with stri 'Enter replacement text. Empty deletes the match.'
                   even
txt.hint.replace.with.ci stri 'Enter replacement text. Empty deletes the match.  Ignoring case'
                   even
txt.keys.replace   equ txt.keys.find    ; Same keys as "Find"
col.keys.replace   equ col.keys.find
                   even