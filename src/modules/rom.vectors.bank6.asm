* FILE......: rom.vectors.bank6.asm
* Purpose...: Bank 6 vectors for trampoline function

*--------------------------------------------------------------
* ROM 6: Vectors 1-32 (main table, bankx.vectab)
*--------------------------------------------------------------
        aorg  bankx.vectab
vec.1   data  vdp.dump.patterns     ; Dump character patterns to VDP
vec.2   data  vdp.dump.font         ; Dump font to VDP
vec.3   data  vdp.colors.line       ; Set colors for specified line
vec.4   data  vdp.cursor.tat.fb     ; Set cursor shape (framebuffer)
vec.5   data  vdp.cursor.tat        ; Set cursor shape (cmdb)
vec.6   data  vdp.cursor.tat.cmdb.hide ; Hide CMDB cursor
vec.7   data  tv.set.font           ; Set font
vec.8   data  edk.act.filebrowser.prevcol ; Previous column in the catalog
vec.9   data  edk.act.filebrowser.nextcol ; Next column in the catalog
vec.10  data  edk.act.filebrowser.prevpage ; Previous page in the catalog
vec.11  data  edk.act.filebrowser.nextpage ; Next page in the catalog
vec.12  data  cfg.fav.toggle        ; Flag or unflag a file or directory in the favorites
vec.13  data  cfg.fav.drop          ; Drop the entry selected in the favorites picker
vec.14  data  cfg.fav.init          ; Install the default favorites filename
vec.15  data  cfg.fav.load          ; Read the favorites file into RAM
vec.16  data  cfg.fav.save          ; Write the favorites list to its file
vec.17  data  cpu.crash             ; pane.cursor.blink moved to bank 9 vec.14 (#160 sync bank-6 overflow; TRAP-padding kept for ladder stability)
vec.18  data  cpu.crash             ; pane.cursor.hide moved to bank 9 vec.15 (with pane.cursor.blink)
vec.19  data  cmdb.dialog.close     ; Close dialog (moved from bank 1 for headroom)
vec.20  data  fm.browse.preview     ; Preview the selected catalog file
vec.21  data  edk.act.filebrowser.preview ; Toggle file preview mode
vec.22  data  pane.filebrowser.preview ; Preview pane chrome
vec.23  data  sams.idx.shift.up     ; Multi-pass index shift up (insert), bank 6
vec.24  data  sams.idx.shift.down   ; Multi-pass index shift down (delete), bank 6
vec.25  data  sams.idx.clear        ; Clear index pages (boot-full / lazy), bank 6
vec.26  data  sams.pool.alloc       ; Allocate SAMS pool pages (first fit over the free bitmap), bank 6
vec.27  data  sams.pool.free        ; Return SAMS pool pages to the free bitmap, bank 6
vec.28  data  sams.pool.freecnt     ; Free SAMS pool page count, bank 6
vec.29  data  sams.pool.extend      ; Grow a run by one page if the page above is free, bank 6
vec.30  data  sams.pool.allocix     ; Allocate one SAMS page from the pool top (index runs), bank 6
vec.31  data  cpu.crash             ;
vec.32  data  sams.pool.allocg      ; Allocate N pages with a free page below the run (guarded relocation block, WIP §23), bank 6
*--------------------------------------------------------------
* ROM 6: Vectors 33-52 (extension island, bankx.exttab)
*           Referenced from other banks as bankx.exttab+offset
*--------------------------------------------------------------
        aorg  bankx.exttab
extvec.33 data  fb.dumpdirty        ; Partial VDP dump: copy the flagged frame buffer rows
extvec.34 data  fb.markrow          ; Mark frame buffer row dirty for the partial VDP dump
extvec.35 data  edb.line.merge      ; Prefix-merge pack of a scrolled frame-buffer row (WIP-hscroll P1-a; slots 33/34 belong to dirtyrow-redraw)
extvec.36 data  error.display       ; Message-pane entry: error pane (white on dark red, as always) - moved from ceiling-bound bank 4 via bank 9; bank 6 homes vdp.colors.line, so the renderer's colour pass stays local inside the TMGR key hook
extvec.37 data  info.display        ; Message-pane entry: info pane (dialog title-bar colour @tv.cmdb.hcolor + padded header; owner directive 2026-12-31) - the FCTN+M save-all result routes here
extvec.38 data  pane.errline.show   ; Show message pane (header row + message rows) - moved with error.display
extvec.39 data  pane.errline.hide   ; Hide message pane - moved with error.display
extvec.40 data  pane.errline.drawcolor ; Draw message-pane colours - moved with error.display (pane.colorscheme.load recolours a visible pane through its bank-4 stub)
extvec.41 data  cpu.crash           ;
extvec.42 data  cpu.crash           ;
extvec.43 data  cpu.crash           ;
extvec.44 data  cpu.crash           ;
extvec.45 data  cpu.crash           ;
extvec.46 data  cpu.crash           ;
extvec.47 data  cpu.crash           ;
extvec.48 data  cpu.crash           ;
extvec.49 data  cpu.crash           ;
extvec.50 data  cpu.crash           ;
extvec.51 data  cpu.crash           ;
extvec.52 data  cpu.crash           ;

*--------------------------------------------------------------
* ROM identification string for CPU crash
*--------------------------------------------------------------
cpu.crash.showbank.bankstr:
        aorg >7fea
        stri 'ROM#6'
