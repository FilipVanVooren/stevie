* FILE......: rom.vectors.bank2.asm
* Purpose...: Bank 2 vectors for trampoline function

*--------------------------------------------------------------
* ROM 2: Vectors 1-32 (main table, bankx.vectab)
*--------------------------------------------------------------
        aorg  bankx.vectab
vec.1   data  fm.loadfile           ;
vec.2   data  fm.insertfile         ;
vec.3   data  fm.run.ea5            ;
vec.4   data  fm.savefile           ;
vec.5   data  fm.newfile            ;
vec.6   data  fm.directory          ;
vec.7   data  cpu.crash             ;
vec.8   data  cpu.crash             ;
vec.9   data  cpu.crash             ;
vec.10  data  cpu.crash             ;
vec.11  data  fm.clock.read         ;
vec.12  data  fm.delfile            ;
vec.13  data  file.vmem             ;
vec.14  data  fh.file.open          ; Open the file the descriptor points at
vec.15  data  fh.file.read.rec      ; Read one record into RAM
vec.16  data  fh.file.write.rec     ; Write one record from RAM
vec.17  data  fh.file.close         ; Close the file and clear up
vec.18  data  edk.act.cmdb.fav.toggle ; Flag or unflag the picker selection in the favorites
vec.19  data  fm.resume             ; RESUME boot load of the most recent history file
vec.20  data  fm.loadfile.slot      ; Load DV80 into a chosen buffer slot (@parm7; >ffff = auto)
vec.21  data  cpu.crash             ;
vec.22  data  cpu.crash             ;
vec.23  data  cpu.crash             ;
vec.24  data  cpu.crash             ;
vec.25  data  cpu.crash             ;
vec.26  data  cpu.crash             ;
vec.27  data  cpu.crash             ;
vec.28  data  cpu.crash             ;
vec.29  data  cpu.crash             ;
vec.30  data  cpu.crash             ;
vec.31  data  cpu.crash             ;
vec.32  data  cpu.crash             ;

*--------------------------------------------------------------
* ROM identification string for CPU crash
*--------------------------------------------------------------
cpu.crash.showbank.bankstr:
        aorg >7fea
        stri 'ROM#2'
