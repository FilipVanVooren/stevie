# WIP - resident-segment refactor: offload cold code to ROM, page in on demand

Status: IDEA / investigation not started. Opened 2026-12-26 after the
T1 (composed close-confirm hint) work proved resident space is usable
again (§28.8 of WIP-multi-file-buffer.md closed the phantom growth
blocker).

## Why

The relocated resident segment (`ram.resident.asm` -> RAM >2000->3fff,
copied by stevie_b0.asm Step 3 as a fixed 8 KiB block) currently ends
around >3e7e after the 'completed'->'done' string trim freed 34 bytes
(WIP-multi-file-buffer.md §28.7). That leaves roughly 380 bytes to the
`.ifge $, >4000` guard - enough for small helpers (edb.hint.asm fits
comfortably), but the segment is still a single shared budget that every
future feature draws from, and the history of §28.3-28.5 shows how
expensive it is to guess wrong about its limits.

Bank headroom tells the same story from the other side: bank 2 has 4
bytes spare, bank 3 has 906 (the WIP-multi-file-buffer §picker move to
bank 9 freed it - was 42 when this note opened), bank 4 has 88,
bank 8 has 388 after the §32 corridors. Anything that can move out of
the crowded banks OR out of resident RAM relieves real pressure.

## The idea

Split the resident segment by access frequency:

- **Hot code stays resident**: anything on a per-keystroke or
  per-redraw path (key scan hooks, framebuffer edits, dialog redraw
  machinery, the tv.* primitives every bank far-jumps into).
- **Cold code moves to ROM/banks and gets paged in when needed**:
  features invoked rarely but currently paying permanent rent in the
  8 K window. Prime candidate named by the user: the **fg99 run code**
  (the FCMDC path - `def.fg99.fname stri 'FCMDC'` sits at the very tail
  of the resident segment, >3e7e). Running a fetched program is a
  deliberate user action; it does not need to be resident while the
  editor idles.

If cold code lives in a bank (or is fetched from ROM on demand), the
resident window shrinks, the >4000 guard gains margin, and the crowded
banks might even give bytes back if any of their resident-facing stubs
become unreachable-there-and-back-here cheaper paths.

## Open questions (the investigation list)

1. **Inventory**: enumerate everything `ram.resident.asm` copies in
   (code modules vs data.constants/data.strings/data.defaults), with
   sizes from a fresh stevie_b0.lst, and classify hot/cold by call
   site frequency. The classification, not the mechanism, is the bulk
   of the work.
2. **Paging mechanism**: what would "page in" actually mean here?
   Options worth comparing: (a) SAMS-mapped window over a ROM/bank
   image (xsams.page.set machinery already exists); (b) bank-switch the
   caller into a bank containing the code and far-jump (rom.farjump /
   trampoline path, proven but finicky - see §27/§28 bring-up logs);
   (c) true on-demand fetch: cold routine stored compressed/split in
   ROM, copied into a small scratch window at call time. Each has a
   different latency and failure profile; the fg99 case (long-running,
   user-initiated) tolerates (a) or (c) easily.
3. **Call-graph audit for fg99 specifically**: who calls it, from which
   bank, how often (expected: once per Run action), what state it
   expects resident around it (parm words, tv.stack, SAMS shadow).
4. **Interaction with the fixed 8 KiB copy**: stevie_b0.asm Step 3
   copies exactly 512 words regardless of segment end; shrinking the
   segment makes the overshoot garbage larger, not smaller. If the
   refactor lands, revisit whether the copy length should become
   segment-relative (and re-run the §28.5-style boot matrix after).
5. **Risk register**: the §28.3-28.5 saga lesson - any layout change here
   must be validated with interleaved HEAD controls and 3+ boot samples
   before verdicts are recorded (harness contention lies; §28.8).

## Next step when picked up

Produce the inventory (question 1) as a table in this file, pick the
fg99 run code as pilot offload, and prototype mechanism (a) behind a
feature flag before touching anything else. Do not start with the
mechanism; start with the measurement.

## Inventory pass (P3 phase 1, 2026-12-27): questions 1 and 3 answered, mechanism untouched

Base: origin/dev ecf94207, fresh single-mode build (3080) of stevie_b0.lst
in worktree wip-residentinv/stevie. Branch resident-inventory, docs-only.
ANNOTATION - known-pending layout shifts NOT in this snapshot: Lane C's
bank-2 browse-quartet relocation and Lane B's bank-6 island/ceiling moves
are pushing but not merged; neither touches the resident copy list, but any
future re-measure should restate whether they changed bank-side stub targets
that far-jump INTO resident entries.

### Method (measurement-first, per this doc's own rule)

Sizes are RUNTIME RAM addresses taken from the b0 listing's symbol table
(fresh stevie_b0.lst), label-anchored per module: each module's extent runs
from its first defined label's address to the next module's first label.
Cross-checks that pin the method: (a) the highest anchored label is >3E7E,
exactly the segment tail this doc already quoted; (b) extents agree with the
source-order emission chain of the same modules; (c) the chained total plus
the unanchored data tail accounts for the occupied window below. Caveat kept
honest: the listing's object-code address column shows a DIFFERENT address
domain than the symbol table for these modules (emission vs relocated RAM
view); deltas are unaffected because the resident block emits contiguously,
but a future tool wanting per-module bytes directly should settle that column
semantics first rather than trust either view blindly.

The copy block itself is verified straight from stevie_b0.asm Step 3: fixed
`li r2,512` x 16-byte iterations = 8 KiB copied from `reloc.resident` to RAM
>2000 regardless of where the segment actually ends (question 4 stands:
shrinking the segment enlarges the overshoot garbage, it does not shrink the
copy; the comment's stale "320 * 16" arithmetic next to `li r2,512` is worth
fixing whenever a src commit next touches this file).

### The table (runtime ranges; class H=hot per-keystroke/per-redraw, I=init-only, M=medium/deferred, C=cold offload candidate, D=data)

| module            | RAM range     | bytes | class | why |
|-------------------|---------------|-------|-------|-----|
| runlib (spectra2) | >2000..>30E9  | 4074  | mixed | residue before first Stevie label; contains BOTH hot kernel paths (rkscan keyscan etc.) and cold support - cannot offload whole, sub-split is its own project |
| rom.farjump       | >30EA..>3190  |  176  | H     | every cross-bank call funnels through it; 83 call-site refs |
| fb                | >319A         |   92  | H/I   | framebuffer init + core edits, per keystroke/redraw |
| fb.row2line       | >31F6         |   30  | H     | row->line math on every cursor move/redraw |
| fb.calc.pointer   | >3214         |   42  | H     | frame-buffer pointer math, 30 call sites |
| fb.calc.scrrows   | >323E         |   48  | H     | screen-row geometry per redraw/mode path |
| idx               | >326E         |  138  | I     | index manager init (boot only) |
| edb               | >32F8         |   88  | I     | editor struct init (boot only) |
| cmdb              | >3350         |   94  | M     | command-line buffer live only while CMDB open |
| errpane           | >33AE         |   48  | C     | error display; rare trigger, tiny |
| tv                | >33DE         |  120  | I     | main config init (boot only) |
| tv.quit           | >3456         |   14  | I     | exit path, once |
| tv.uint16.pack    | >3464         |  150  | M     | number formatting for dialogs/status |
| tv.uint16.unpack  | >34FA         |   52  | M     | inverse of above |
| tv.pad.string     | >352E         |  118  | M     | field padding for draws |
| idx.update        | >35A4         |   84  | H     | index entry update on every edit |
| idx.pointer       | >35F8         |   76  | H     | line pointer lookup per redraw/cursor op |
| idx.delete        | >3644         |  112  | H     | index delete-slot walk on edits |
| idx.insert        | >36B4         |  144  | H     | index insert-slot walk on edits |
| edb.line.mappage  | >3744         |   76  | H     | SAMS page map per line access |
| edb.line.getlength| >3790         |   70  | H     | line length reads |
| edb.line.getlength2| >37D6        |   40  | H     | current-row length, 11 call sites |
| edb.hipage.alloc  | >37FE         |   82  | H     | growth check/increase during typing |
| pane.topline.clearmsg| >3850      |   32  | H     | status/message line upkeep |
| cart.fg99.run     | >3870         |   32  | C     | ONE call site per Run action, one-way trip (see audit) |
| task.vdp.cursor   | >3890         |   20  | H     | blink/cursor shape, redraw-adjacent |
| task.oneshot      | >38A4         |   18  | M     | deferred one-shot dispatcher |
| task.fav.save     | >38B6         |   54  | M     | deferred favorites write |
| task.hist.save    | >38EC         |   54  | M     | deferred history write |
| task.file.preview | >3922         |   26  | M     | deferred catalog preview |
| data.constants    | >393C..>396E  |   52  | D     | mostly equates (zero runtime cost) + small tables |
| data.strings      | >3970..>3E2A  | 1212  | D/M   | UI strings; read when dialogs/draws render them |
| data.defaults     | >3E2C..>3E7E+ |  ~84+ | D     | config defaults AND the VDP mode tables (tibasic.32x24 et al.) - see fg99 coupling below |

Occupied window: >2000..~>3E8x, i.e. roughly 7.8 KiB of the fixed 8 KiB;
free slack to the >4000 guard is about 350-380 bytes - the premise this doc
opened with CONFIRMS against the fresh listing (an earlier source-address
reading briefly suggested otherwise; the symbol-table view above is the
trustworthy one).

Classification caveat: classes are static-judgment from call-site topology
and role knowledge, not measured runtime frequency. A counted-call sweep was
run first and rejected as misleading (entry labels reached through vectors
or internal cross-calls count as zero external callers, e.g. task.* dispatch
via task.oneshot). If the pilot ever needs hard numbers, instrument tick
counters behind a debug build rather than trusting grep counts.

### fg99 call-graph audit (question 3)

Trigger chain: FCTN-F (key.uc.f -> id.dialog.cart.type) or ENTER inside
dialog.cart.fg99 opens the FinalGROM dialog (bank-3 stub, vector slot 39);
the dialog's run action enters cart.fg99.mgr in BANK 7 (vector slot 8,
inline-exit variant); mgr does the single `bl @cart.fg99.run` into resident
(code above expects exactly one caller and behaves accordingly: frequency is
once per deliberate user action, never idle).

State it expects resident around the call:
- INPUT word @tv.fg99.img.ptr (tv.struct+56) - pointer to the chosen image
  entry; the tv struct is resident by definition.
- Execution location: the module header states it "is expected to run from
  RAM and not from cartridge space" - any paging scheme must land the code
  in RAM (option (a)/(c) of question 2 satisfy this naturally; option (b)
  executing in place from a bank would violate the stated expectation).
- Helpers pulled at run time: f18rst, vidtab, scroff (spectra2/runlib
  resident block) and the video table `data tibasic.32x24`, which lives in
  RESIDENT data.defaults (>3E2C.. region). An offload that pages only
  cart.fg99.run's 32 bytes leaves the table dependency resident anyway; the
  honest cold-set for fg99 is therefore {cart.fg99.run} plus a decision about
  whether tibasic.32x24 stays (it is also used by the TI-basic-compat paths,
  so likely stays).
- One-way trip: the resume-safety magic ('DEAD994ABEEF' clear) means Stevie
  does not expect to continue after a successful run - there is no
  "return path to protect", which removes the usual trampoline-state worry
  from a pilot offload.

Pilot-readiness verdict (information only, decision belongs to the owner):
cart.fg99.run is the cleanest cold unit found - single caller, bank-resident
trigger chain already outside resident, one-way semantics, no steady-state
state - but it is only 32 bytes of code. The real rent in this window is
runlib's 4074-byte mixed block, and splitting THAT is a larger project with
hot residents inside it. Expectation setting: offloading fg99 buys headroom
and proves the mechanism cheaply; it does not by itself relieve the budget.

### What this pass deliberately did not do

No mechanism comparison, no prototypes, no code (hard boundary honored);
question 2's option matrix stays open for the owner; question 4 and 5 stand
as written. Next step remains: owner picks the pilot and the mechanism, then
implementation starts from a fresh measurement on whatever dev tip carries
Lanes B/C.
