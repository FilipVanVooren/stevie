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
vec.17  data  pane.cursor.blink     ; Blink cursor (moved from bank 1 for headroom)
vec.18  data  pane.cursor.hide      ; Hide cursor (moved from bank 1 for headroom)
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
vec.31  data  edb.file.slottag      ; Top status line slot tag "#N", column-0 field (M2.1, Q10), bank 6
vec.32  data  sams.pool.allocg      ; Allocate N pages with a free page below the run (guarded relocation block, WIP §23), bank 6

*--------------------------------------------------------------
* ROM identification string for CPU crash
*--------------------------------------------------------------
cpu.crash.showbank.bankstr:
        aorg >7fea
        stri 'ROM#6'
