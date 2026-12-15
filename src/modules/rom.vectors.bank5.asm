* FILE......: rom.vectors.bank5.asm
* Purpose...: Bank 5 vectors for trampoline function

*--------------------------------------------------------------
* ROM 5: Vectors 1-32 (main table, bankx.vectab)
*--------------------------------------------------------------
        aorg  bankx.vectab
vec.1   data  edb.clear.sams        ;
vec.2   data  edb.block.mark        ;
vec.3   data  edb.block.mark.m1     ;
vec.4   data  edb.block.mark.m2     ;
vec.5   data  edb.block.clip        ;
vec.6   data  edb.block.reset       ;
vec.7   data  edb.block.delete      ;
vec.8   data  edb.block.copy        ;
vec.9   data  edb.line.del          ;
vec.10  data  edb.block.match       ;
vec.11  data  edb.lock              ;
vec.12  data  edb.unlock            ;
vec.13  data  edb.find.init         ;
vec.14  data  edb.find.search       ;
vec.15  data  pane.clock.time       ;
vec.16  data  fm.clock.off          ;
vec.17  data  tv.flash.screen       ;
vec.18  data  cfg.load              ; Load options from settings file
vec.19  data  edk.act.cmdb.cfg.save ; Save options to settings file
vec.20  data  cfg.hist.add          ; Record a loaded or saved file in the history
vec.21  data  cfg.hist.drop         ; Drop the entry selected in the history picker
vec.22  data  edb.find.scan         ; Scan the editor buffer for the search string
vec.23  data  cfg.line.read         ; Read a line of the settings or favorites file
vec.24  data  cfg.line.clear        ; Reset the work line of the settings file
vec.25  data  cpu.crash             ;
vec.26  data  cfg.file.open         ; Open the settings or favorites file
vec.27  data  cfg.file.close        ; Close the settings or favorites file
vec.28  data  cfg.save.record       ; Write the work line as a record
vec.29  data  cfg.hist.save         ; Write the history list to its file
vec.30  data  cpu.crash             ;
vec.31  data  cpu.crash             ;
vec.32  data  cpu.crash             ;

*--------------------------------------------------------------
* ROM identification string for CPU crash
*--------------------------------------------------------------
cpu.crash.showbank.bankstr:
        aorg >7fea
        stri 'ROM#5'
