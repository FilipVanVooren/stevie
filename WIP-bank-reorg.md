# WIP — bank reorganization plan: cmdb keyboard actions → bank C, bank A reserved for framebuffer

Branch `chore-bank-reorg-plan`, from `origin/dev` @ `9c4c1f74` (rebased
mid-lane onto `40c7c891` when #185 landed — test-file-only delta; every
census measurement below stays anchored at `9c4c1f74`).
Status: **PLANNING/SPIKE — design doc only; zero source/test/build edits.**
Awaiting OWNER RATIFICATION (§6 S0 checkpoint) before any implementation stage begins.
This lane commits exactly one file: this document. All census numbers below are
measured against fresh builds of `9c4c1f74` in the planning worktree
(`wip-bankreorg/stevie`, three-mode build + per-mode headroom captures, logs in
the lane's uncommitted `scratch/`); methodology and coverage statement in §9.

------------------------------------------------------------------------

## 0. Mission, owner directive, scope

Owner directive (verbatim, Jan 1):

> "Proposal: bank 1 holds the keyboard actions for the framebuffer and the
> command buffer. I propose to move all command buffer actions to bank C.
> Bank C will serve as an 'extended' bank for CMDB keyboard actions. Bank A
> will be reserved as 'extended' bank for the framebuffer. Plan this very
> well, and see if we have sufficient headroom to perhaps also consolidate
> some of the other edk* actions scattered accross other banks. Both A and B
> are empty at the moment. Logically placing stuff in banks makes it more
> well organized instead of just being scattered accross banks. We leave
> banks B and D empty for now, but they will be used to extend banks A and C
> accordingly. So at a later point in time event the framebuffer actions could
> be moved out of bank 1. But that is not decided yet."

Verified premises of the directive, checked against the tree before anything
else:

- "Both A and B are empty at the moment" — TRUE. `src/stevie_ba.asm`,
  `stevie_bb.asm`, `stevie_bc.asm`, `stevie_bd.asm` carry no module copies at
  all: step-1 `runlib.asm`/`ram.resident.asm` (zero image cost, see §4.2),
  placeholder stub includes (`src/stevie_ba.asm:71-72` et al.), a commented-out
  `data.bank<X>.asm` slot (`src/stevie_ba.asm:76`), crash screen, VDP-mode
  table, vector table. Measured spare: 7998 B each, identical in all three VDP
  modes (§1.1.1 table). Banks C and D are equally empty — the directive treats
  C as the first real occupant.
- "bank 1 holds the keyboard actions for the framebuffer and the command
  buffer" — ~80% TRUE, with one material exception documented in §1.1.3: part
  of the framebuffer action family (delete/word-motion/buffer-jump handlers)
  already lives in bank 8, reached from bank 1 through registered stubs.
- Headroom claims in the dispatch brief ("banks a/b/c/d EACH hold 7998 B
  spare; b1 is LOW/TIGHT") — CONFIRMED by fresh three-mode build (§1.1.1);
  the true worst-case floor for bank 1 is even tighter than the day-number
  (26 B in mode 3080, §1.1.1).

Scope boundaries honoured by this lane: read-only recon plus this document.
No source, test, build or registry file was edited. Untracked scratch probes
live under `scratch/` in the planning worktree only.

------------------------------------------------------------------------

## 1. Census — today's keyboard-action territory

### 1.1 Physical map of the keyboard-action region

**1.1.1 Headroom ground truth (fresh measurement, not remembered numbers)**

Full rebuild of `9c4c1f74`, all three modes that exist (2480/3080/6080;
mode 4880 dropped by owner directive), gates clean (zero raw-signature hits in
all three logs; composites exactly 131072 B each; `gen_vectors.py check`
passes). Per-bank end addresses / spare bytes before the `.ifge` guard:

| bank | 2480        | 3080        | 6080        | guard    |
|------|-------------|-------------|-------------|----------|
| 1    | >7F68 / 32  | >7F6E / **26** | >7F66 / 34 | >7f88 |
| 2    | >7F82 / **6**  | >7F82 / 6   | >7F82 / 6   | >7f88 |
| 3    | >7EEC / 116 | >7EEC / 116 | >7F1A / **70** | >7f60 (island) |
| 4    | >7DE6 / 378 | >7DE6 / 378 | >7DEA / 374 | >7f60 (island) |
| 5    | >7E7E / 266 | >7E7E / 266 | >7E7E / 266 | >7f88 |
| 6    | >7F3A / **38** | >7F3A / 38 | >7F3A / 38 | >7f60 (island) |
| 7    | >7EFE / 138 | >7EFE / 138 | >7EFE / 138 | >7f88 |
| 8    | >7F42 / **70** | >7F42 / 70 | >7F42 / 70 | >7f88 |
| 9    | >747E / 2826 | >747E / 2826 | >747E / 2826 | >7f88 |
| a    | >604A / 7998 | >604A / 7998 | >604A / 7998 | >7f88 |
| b    | >604A / 7998 | >604A / 7998 | >604A / 7998 | >7f88 |
| c    | >604A / 7998 | >604A / 7998 | >604A / 7998 | >7f88 |
| d    | >604A / 7998 | >604A / 7998 | >604A / 7998 | >7f88 |
| e    | >7238 / 3408 | >7238 / 3408 | >7238 / 3408 | >7f88 |
| f    | >6B38 / 5200 | >6920 / 5736 | >68F8 / 5776 | >7f88 |

Two facts the planning must respect:

- Bank 1's worst case across modes is **26 B (mode 3080)** — tighter than the
  34 B day-number (which matches 6080). Every queued b1 consumer was right to
  queue.
- Banks 2 (6 B), 6 (38 B) and 8 (70 B) are the other pressure points; they
  matter for the consolidation calculus in §3.4.

**1.1.2 Bank 1 — what physically lives there**

Attribution method: copy directives in `src/stevie_b1.asm` (step-2 section,
lines ~80-160) crossed with per-file byte spans parsed from the fresh
`build/list/stevie_b1.lst` (mode 6080; span = distance to the next top-level
copy unit's first emitted address — an upper bound that includes inter-unit
padding; disclosed as approximate in §9). Keyboard-action content:

| block | modules | measured size | fate under owner plan |
|---|---|---|---|
| scan/process core | `edk.key.hook.asm` (~44 B), `edk.key.process.asm` (~330 B) | ~374 B | STAYS (dispatcher engine; owner: bank 1 "holds" the actions) |
| framebuffer actions | 17 × `edk.fb.*` (mov.leftright 140, mov.hscroll 106, mov.paging 128, mov.topbot 60, goto 118, ins 56, mod 160, ruler 62, linenum 42, misc 82, file.load 94, block 276, tabs 26, clip 50, mov.match 26, find.reset 20, char 88) | ~1534 B | STAYS now; bank A is the declared FUTURE home (§3.2) |
| command-buffer actions | 26 × `edk.cmdb.*` (mov 104, mod 142, misc 22, cfg.clip 38, file.new 40, file.load 176, file.insert 162, file.append 142, file.clip 62, file.save 126, file.print 126, file.delete 98, file.dir 226, file.run 98, pick.prev 38, pick.next 38, updir 38, dialog 102, autoinsert 32, linelen 22, goto 78, font 20, clock 26, find.search 20, lock 28, unlock 28) | ~2032 B | **MOVE to bank C** (§3.1, §6 S2) |
| binding tables | `data.keymap.actions.asm` (~1014 B: 236 keyed entries + 17 repeat pairs + EOL sentinel) | ~1014 B | STAYS in bank 1 — hard constraint, §3.3 |
| editor core + tasks | `main.asm` (~264), `mem.sams.setup` (~34), `fb.hscroll` (~64), `edb.line.pack/unpack.fb` (~430), `task.vdp.panes` (~12), `task.clock` (~18), `tv.clock.start` (~48), `pane.vdpdump` (~200) | ~1070 B | STAYS |
| generated cross-bank layer | `rom.stubs.bank1.asm` (~1846 B), `rom.stubs.bankx.asm` (~52 B) | ~1898 B | grows by the mover-stub set (§3.1 math) |

Step-1 copies (`runlib.asm` ~4328 B at >2000, `ram.resident.asm` at >30ea)
cost zero image bytes — `save >6000,>8000` emits only the >6000..>7FFF window
(bank-refactor skill, data-residency note; every bank bin is exactly 8192 B).

**1.1.3 The framebuffer-family exception already on the books**

The fb action family is NOT wholly in bank 1 today. Three modules sit in
bank 8 and are reached from bank 1 (including from the keymap) through
registered stubs:

- `edk.fb.del.asm` (~416 B, bank 8) — defines `edk.act.del_char/del_eol/del_line`
  (grep: `src/modules/edk.fb.del.asm:7,159,220`); bank-1 stub records exist at
  `src/modules/rom.stubs.bank1.asm:162-202`; registry slots bank8 vec.14-16.
- `edk.fb.mov.word.asm` (~220 B, bank 8) — `edk.act.pword/nword`
  (`src/modules/edk.fb.mov.word.asm:7,92`); bank8 vec.17-18.
- `edk.act.buf.jump.asm` (~246 B, bank 8) — Ctrl+digit buffer jump
  (registry `@vectors bank8` slot 25; stub record `vector-registry.txt:603`).

Consequence for the owner's picture (§8, risk R2): when bank A eventually
collects the framebuffer actions, its migration cohort must sweep these bank-8
residents too — which would also relieve ceiling-bound bank 8 (70 B spare).
Not proposed for execution now (owner: "not decided yet"; #184 overlap caution
in §7).

### 1.2 Internal structure of `data.keymap.actions.asm`

One file, assembled ONLY into bank 1 — sole copy directive
`src/stevie_b1.asm:155` (verified by grep across all `src/stevie_b*.asm`;
`data.keymap.presets.asm` at `src/stevie_b3.asm:134` is a different,
dialog-preset table and out of scope here).

Three top-level tables (label line numbers):

1. `keymap_repeat.actions` (line 10-28): 17 entries × 4 B (action word +
   repeat-speed class word each) = 68 B. Autorepeat allow-list scanned by
   `edk.key.process.repeat.check` (`src/modules/edk.key.process.asm:149-158`).
2. `keymap_actions.editor` (line 33-296): 72 entries = 288 B. Scopes:
   `pane.focus.fb` ×67 and `id.dialog.replace.confirm` ×5.
3. `keymap_actions.cmdb` (line 297-913): 164 entries = 656 B. Scopes:
   `pane.focus.cmdb` ×30 and 30 dialog scopes ×134 (one entry less than the
   naive split because `id.dialog.replace.confirm` lives in the EDITOR table —
   see §1.3).

Cross-check: 68 + 288 + 656 + 2 (EOL sentinel `data EOL`, line 913) =
1014 B = exactly the measured listing span. The accounting is closed.

Entry format (uniform, 4 bytes):

```
byte  <keycode>, <scope>     ; one key byte, one scope byte (pane-focus or dialog ID)
data  <handler label>        ; absolute word, resolved AT ASSEMBLY TIME
```

Lookup semantics (`src/modules/edk.key.process.asm:82-146`): linear scan,
4-byte stride (`ai tmp2,4`, line 141); key match then scope match; **scope
mismatch does NOT stop the scan** — it continues to the next entry (step (8),
lines 131-139); first full (key, scope) match wins; table exhaustion falls
through to character buffering (`edkey.key.process.addbuffer`). Consequences:

- Entry ORDER matters only between entries sharing the same (key, scope) pair.
- Splitting the file into several copy units within bank 1 is mechanically
  clean (any order preserves behaviour except duplicate-pair ordering), but
  buys zero bytes and zero function — see the options matrix in §3.3.
- Handler words may name LOCAL labels (direct bank-1 addresses) or GENERATED
  STUB labels (cross-bank farjump trampolines). Both kinds coexist today; the
  assembler resolves whichever label exists in bank 1's symbol space. This is
  precisely why moving a handler module to bank C requires NO keymap-file
  edits: the registry-generated stub re-defines the same label inside bank 1
  (§4.3). Probe-verified precedent for the symbolic-resolution property:
  wip-loadbufdisp `A-PATH-PREP.md` §2(4) — equ-value change 61→114 flipped
  exactly 4 scope bytes in `stevie_b1.bin` with a byte-identical keymap source
  (blob hash `a502a386…` before/after).

Handler-resolution classes across the 236 keyed entries (script-derived,
§9 methodology; 4 edge cases hand-resolved):

| class | count | meaning |
|---|---|---|
| direct local (bank-1-defined handler labels) | ~126 | include the 3 colon-less aliases `edk.act.cmdb.clip.1/2/3` (`src/modules/edk.cmdb.file.clip.asm:7,11,15`) and `edk.act.up/home` (defined `src/modules/edk.fb.mov.topbot.asm`, mirrored inbound exposure bank 8 → bank1 vec.13/14) |
| stub-mediated cross-bank | ~110 | registry-recorded stubs in bank 1 pointing at banks 2,3,4,5,6,7,8,9 — including 2 via RAW blocks (`build/stub-raw/bank1-03-dialog.main.blk` etc.; the `dialog.main` bindings at lines 286/839) |

So roughly HALF the binding surface is already cross-bank. The reorg does not
invent this pattern; it extends it (precedents in production today:
`edk.act.quit.key` → bank 8 vec.29 trmp form, `edk.act.save.all` → bank 9
vec.13, `edk.act.loadbuf.key` → bank 9 vec.9 inline-plain form chosen
explicitly because "bank 1 runs at single-digit headroom" —
`vector-registry.txt:603-607`).

### 1.3 ID-space composition vs the fb/cmdb family split

Framework rule, verbatim (`src/modules/edk.key.process.asm:188-199`):

```
        ; Don't add character if dialog has ID >= 100
        ...
        ci    tmp0,99
        jgt   edkey.key.process.enter
```

IDs `< 100`: typed characters ride into the CMDB buffer (via
`@edk.act.cmdb.char`, line 203). IDs `>= 100`: unmatched keys are swallowed
(SPACE additionally closes the dialog through the generic fallback, lines
212-217). Full tabulation from `src/modules/equ.asm:103-142`:

| class | IDs (value — dialog) | count |
|---|---|---|
| < 100 (input-capable) | 10 open, 11 insert, 12 append, 13 save, 14 saveblock, 15 delete, 20 opt.clip, 25 cat (RETIRED — "do not reuse", equ.asm:110), 30 run, 35 hist, 36 fav, 40 print, 50 printblock, 60 goto, 61 loadbuf, 70 find, 71 replace, 72 replace.with | 17 (16 live) |
| >= 100 (non-input) | 100 main, 101 unsaved, 102 block, 103 clipboard, 104 help, 105 file, 106 cart.type, 107 basic, 108 opt, 109 bufs, 110 font, 111 shortcuts, 112 replace.confirm, 113 quit | 14 |

Does the boundary correlate with the owner's framebuffer-vs-command-buffer
action-family split? **Partly — and the exceptions matter for how he frames
the consolidation:**

- The correlation that DOES hold: `<100` ≈ "dialogs with a command-line
  prompt" — their handlers are overwhelmingly `edk.cmdb.*` (the family slated
  for bank C), and their bindings live in the `keymap_actions.cmdb` table.
- Exception 1 — the pickers: `id.dialog.hist` (35) and `id.dialog.fav` (36)
  are `< 100` yet behave like the ≥100 class: unbound keys are swallowed
  whole by the explicit special case at `edk.key.process.asm:190-197`
  ("Both pickers are pure pickers"). Their handlers live in bank 9
  (`dialog.hist.*`, `dialog.fav` — `src/stevie_b9.asm` copy list).
- Exception 2 — `id.dialog.replace.confirm` (112, ≥100) is scoped in the
  EDITOR table (`data.keymap.actions.asm:43-57`), because the replace-match
  walk keeps the command buffer hidden so focus sits on the frame buffer.
  Table placement follows the FOCUS domain, not the ID class.
- Exception 3 — dispatcher-class dialogs (`bufs` 109, `quit` 113, `loadbuf`
  post-conversion) bind ONE handler (`dialog.bufs.key`, `edk.act.quit.key`,
  `edk.act.loadbuf.key`) to many keycodes; the File-Buffers digit block
  (`data.keymap.actions.asm:535-568`, ten `key.num.0..9` entries) is the
  pattern the loadbuf digit restoration will mirror.

Bottom line for the owner: the clean split axis in this codebase is
**(focus-domain table) × (handler family)** — editor-table + `edk.fb.*` on
one side, cmdb-table + `edk.cmdb.*`/`edk.act.cmdb.*` on the other — not the
numeric ID boundary, which encodes prompt capability with three documented
exceptions. The reorg below is designed on the former axis.

### 1.4 Cross-bank references INTO/OUT OF bank 1's keyboard-action region

Inbound (who calls into b1's keyboard region from other banks), complete list
parsed from `build/vector-registry.txt` `@stubs` sections — 20 stub records
target bank 1 in total:

| caller bank | targets (slot) | touches the movable cmdb family? |
|---|---|---|
| 2 | `edb.line.unpack` (4), `fb.vdpdump` (7), `pane.errline.show` (11), `pane.errline.hide` (8) | no |
| 3 | `tv.clock.start` (2), `edb.line.pack` (3), **`edk.act.cmdb.show` (5)**, `pane.errline.hide` (8), `pane.errline.show` (11) | YES — exactly one record |
| 4 | `edb.line.pack.fb` (3), `edb.line.unpack.fb`/`edb.line.unpack` (4) | no |
| 5 | `tv.clock.start` (2), `edb.line.unpack` (4), `fb.vdpdump` (7), `pane.errline.show` (11) | no |
| 6 | `edkey.keyscan.hook.debounce` (12) | no (stays behind) |
| 8 | `edb.line.pack.fb` (3), `edk.act.home` (13), `edk.act.up` (14) | no (stay-behind fb actions) |

`edk.act.cmdb.show` is defined in `edk.cmdb.misc.asm:13` — a MOVER — so the
entire inbound retarget surface of the cmdb migration is ONE registry record
(bank 3 → bank1 vec.5 becomes bank 3 → bankC vec.N). Everything else inbound
targets stay-behinds.

Outbound (what the region calls elsewhere): already substantial and fully
stubbed today — the keymap alone resolves ~110 of 236 entries through stubs
to banks 2,3,4,5,6,7,8,9 (§1.2). For the 26 mover modules specifically, the
dependency audit (§9 script `dep_audit.py`) finds outbound cross-bank targets:
`device.list` (b2), `pane.cmdb.hide/show` (b4), `fb.refresh` (b4),
`fm.directory/savefile/newfile/insertfile/run.ea5` (b2), `tv.set.font` (b6),
`edb.find.search` (b5), `fm.loadfile.slot` (b9), `cmdb.cmd.cursor_eol` (b3),
plus stay-behind bank-1 locals (`edkey.fb.goto.toprow` in
`edk.fb.goto.asm:22`, `edk.act.top` in `edk.fb.mov.topbot.asm:7`). None of
these needs new wiring for bank 1 itself; bank C gets its own `@stubs bankc`
section mirroring the forms (§4.3). No mover references `data.dialogs.asm`
labels (`txt.*`/`col.keys.*` grep over all 26 files: zero hits) → bank C
needs NO `>b000` data scaffold.

Framed-hop law exposure: the movers are KEY ACTION handlers. The contract
(`docs/devs/function-bank-overview.md`, "Returning from a key action" section)
is: callers enter via `bl` into the stub (never tail `b @stub`), and the
handler ends with `b @edkey.keyscan.hook.debounce` (= hookok), never a return
into the trampoline's saved r11. The existing trmp-form precedents
(`edk.act.quit.key`, `edk.act.save.all`) already satisfy this; the migration
must keep every one of the 51 external entry points on a proven form. Runtime
failure mode if violated is NOT a build error — it is the silent keystroke
swallowing documented in that section (found 2026-12-12). This is the single
highest-risk class in the whole reorg and drives the hardware-smoke
touchpoints in §6.

Position-dependent-code scan: grep over all movable `edk.cmdb.*` /
`edk.act.*` / `edk.fb.del` / `edk.fb.mov.word` files for hard-coded ROM-window
immediates (`>6xxx`/`>7xxx` in `equ`/`li`/compare operands): ZERO hits.
Within-bank PC-relative branches always reach inside an 8 KB bank. No
position-dependency entanglement found (§9 disclosure: scan was pattern-based,
not a full semantic proof).

### 1.5 Sizes of potentially-movable units

Per-module byte spans (mode-6080 listing heuristic, upper bounds incl.
padding — §9): the 26 bank-1 `edk.cmdb.*` modules total **~2032 B**
(per-module figures in §1.1.2). Scattered candidates elsewhere:

| module | bank | span | notes |
|---|---|---|---|
| `edk.cmdb.fav.toggle.asm` | 2 | ~164 B | b2 sits at 6 B spare |
| `edk.cmdb.replace.asm` | 3 | ~372 B | heavy coupling (§3.4 OUT) |
| `edk.cmdb.cfg.save.asm` | 5 | ~138 B | light coupling |
| `edk.cmdb.filebrowser.{prevcol,nextcol,prevpage,nextpage,preview}.asm` | 6 | 70+96+86+86+124 = ~462 B | b6 at 38 B spare |
| `edk.act.quit.key.asm` | 8 | ~70 B | quit-confirm chain |
| `edk.act.loadbuf.probe.asm` | 8 | ~118 B | boot-pristine probe; registry comment: "stays in bank 8 for the _edb.table window labels" |
| `edk.fb.mov.word.asm` | 8 | ~220 B | fb family (future A cohort) |
| `edk.fb.del.asm` | 8 | ~416 B | fb family (future A cohort) |
| `edk.act.buf.jump.asm` | 8 | ~246 B | Ctrl+digit chords |
| `edk.key.repeat.asm` | 8 | ~254 B | autorepeat engine; #184 modifies it |
| `edk.act.cmdb.load.buf.asm` | 9 | ~608 B | loadbuf prompt machinery |
| `edk.act.quit.enter.asm` | 9 | ~96 B | quit ENTER body |
| `edk.act.save.all.asm` | 9 | ~184 B | FCTN+M |

### 1.6 The "scattered" inventory — full bank map of edk*/keyboard-ish families

Every `edk*` module file in `src/modules/` (62 files: 6 `edk.act.*`,
34 `edk.cmdb.*`, 19 `edk.fb.*`, 3 `edk.key.*`) attributed to its bank
via copy-directive parse; dependency sketches from the audit scripts:

- **Bank 1 (45 files):** the whole core described in §1.1.2 — `edk.key.*`
  (2), `edk.fb.*` (17), `edk.cmdb.*` (26). Dependencies: everything (it is
  the hub); mostly via existing stubs.
- **Bank 2 (1):** `edk.cmdb.fav.toggle` — deps: `cfg.fav.toggle` (b6),
  `fm.browse.fname.set` (multi-bank defn; registry-resolved today). Inbound:
  ONE keymap stub record (`vector-registry.txt` → bank2 vec.18; keymap line
  412, `id.dialog.open` scope).
- **Bank 3 (1):** `edk.cmdb.replace` — deps: `edb.find.replace.{start,one,skip,all}`
  (b4), `pane.cmdb.hide/show`, `pane.cursor.hide`, `cmdb.dialog.close`,
  `cmdb.cmd.getlength`. Inbound: 5 keymap stub records (bank3 vec.44-48:
  replace.enter/one/skip/all/case.toggle); two source mentions elsewhere
  (`data.strings.asm:97`, `pane.botline.asm:68`) are COMMENTS ONLY (verified).
  Keymap bindings split across BOTH tables (editor table :43-56 for the
  confirm-walk; cmdb table :307-311 ^C bindings and :798-802 ENTER bindings
  for the dialog scopes).
- **Bank 5 (1):** `edk.cmdb.cfg.save` — deps: `pane.errline.show`,
  `cmdb.dialog.close`. Inbound: one keymap stub (bank5 vec.19).
- **Bank 6 (5):** `edk.cmdb.filebrowser.*` — deps: `pane.filebrowser{,.hilight}`
  (b4), `cmdb.refresh_prompt` (b3), `cmdb.cmd.cursor_eol` (b3/b9),
  `fm.browse.fname.set`. Inbound: five keymap stubs (bank6 vec.8-11, 21).
  All five bind at `pane.focus.cmdb` scope (keymap lines ~820-860).
- **Bank 8 (6):** `edk.key.repeat` (engine; #184 overlap), `edk.act.quit.key`,
  `edk.act.loadbuf.probe`, `edk.fb.mov.word`, `edk.fb.del`, `edk.act.buf.jump`
  — deps run deep into the multi-file-buffer machinery (`edb.file.*` in b8,
  `edb.line.del` b5, `vdp.cursor.tat` b6, `fb.restore/markrow` b4) and into
  the quit/loadbuf chains (b9). Recent deliberate placements ("moved out of
  ceiling-bound bank 8 per the seq 33c precedent" — registry comments on
  slots 10/13).
- **Bank 9 (3):** `edk.act.cmdb.load.buf` (~608 B, the loadbuf dispatcher
  `edk.act.loadbuf.key`), `edk.act.quit.enter`, `edk.act.save.all` — deps:
  `fm.loadfile.slot` (b2), `pane.cmdb.*` (b4/b3), `edb.file.*` (b8/b3),
  `info.display` (b6), `dialog.bufs` (b3). Same recent-deliberate-placement
  lineage.
- **Banks 4/7/E/F:** no `edk*` modules (4 owns the `fb.*` render core and
  pane chrome the handlers call; 7 is TI-Basic/SAMS; E is dialog-data
  residency; F is help content).

This is the complete scattering the owner invited consolidation of. The IN/OUT
advice with pricing is §3.4.

------------------------------------------------------------------------

## 2. White-box impact audit

Question: what do tests/probes/artifacts assume about ADDRESSES or BANK
MEMBERSHIP that a reorganization would break? Classification key:
**safe-relative** (follows moves automatically or is membership-independent),
**breaks-on-move** (fails or lies after a move), **needs-update-with-move**
(still passes, but carries a latent assumption a future edit could trip).

### 2.1 Symbol-resolution harness — safe-relative, with one latent trap

`tests/harness/symbols.cjs` resolves `symbolAddress('label')` by scanning ALL
`build/list/*.lst` files; it THROWS when a label appears at more than one
address. Consequences:

- Tests pinning state symbols follow any move automatically — the listings
  are regenerated by the build. SAFE-RELATIVE.
- Audit of every `symbolAddress(...)` pin in `tests/cases/*.cjs` (full list
  extracted): all pinned labels are DATA/STATE symbols (`tv.linenum.visible`,
  `edb.slot.num`, `fb.column`, `fb.rowdirty`, `cmdb.dialog`, `sams.pool.*`,
  `dialog.bufs.confirm`, …) — RAM-workspace structs or framebuffer state.
  NOT ONE pins a keyboard-action handler label. So no current test breaks on
  the handler moves themselves.
- LATENT TRAP (needs-update-with-move class): once a handler moves out of
  bank 1, its label exists at TWO addresses across listings (real definition
  in the destination bank, generated stub in bank 1) — exactly the
  situation that already exists today for `dialog.bufs.key` (real in b3, stub
  in b1) and which no test trips only because nobody pins such labels. Any
  FUTURE test that pins a moved handler label via `symbolAddress` will hit
  the multi-address throw. Rule to carry into the implementation docs:
  pin stub-layer behaviour through emulator-observable effects, never through
  `symbolAddress` of a dual-homed label.

### 2.2 Hard-coded absolutes in tests — all RAM-side, unaffected

Grep of `tests/cases/*.cjs` + `harness/` for 4-digit hex constants:

- `history.test.cjs:28-35`, `favorites.test.cjs:33-53`: `CMDB_DIALOG=0xa71e`,
  `CMDB_DIALOG_VAR=0xa720`, `CMDB_CMD=0xa733`, `FAV={count:0xfa00,...}`,
  `EDB_DIRTY=0xa506` — these are offsets into the RAM workspace struct
  (`cmdb.struct equ >a700`, `src/modules/equ.asm:789`; the >a000/>f000
  regions are RAM/VDP-map, not cartridge ROM). A ROM bank reorganization does
  not move them. SAFE-RELATIVE.
- `samsgc.test.cjs:102-107`, `pool.test.cjs:45-48`: geometry-drift guards
  (`ADDR.freecnt===0xa608` etc.) — same RAM-struct class, deliberately pinned
  to catch layout drift. Unaffected by bank moves; would only fire if RAM
  struct geometry moved (it cannot via this plan).
- `harness/stevie.cjs:46-64`: the copied-equates table (same RAM addresses,
  tied to listings by a guard test) — unaffected.
- `harness.test.cjs:58-65`: pokes >6000/>6002 to prove the bank-window
  mapping mechanic (writes select which bank maps at >6000) — tests the
  MECHANIC, not any bank's contents. SAFE-RELATIVE; stays valid forever.
- `navigation.test.cjs:102`: pins the cartridge header version string —
  header lives in bank 0 (`src/stevie_b0.asm:48` `rom.header.asm`), untouched
  by this plan. SAFE-RELATIVE.
- `multifile-m25-diagnostic.cjs:22,39-41`: RAM absolutes (0xa500 edb struct,
  0xa018/0xa120 scratch) — unaffected; NOTE it also references
  `../../build/bin/stevie3080.bin`, a filename that does not exist (the real
  artifact is `stevie30_8.bin`) — the file looks dead/aspirational. Flagged
  for hygiene, NOT a reorg blocker, NOT fixed here (read-only lane).
- `tests/probe-*.cjs` (tracked scratch probes): grep for ROM-window absolutes
  (>6xxx/>7xxx): ZERO hits. They drive the emulator through harness APIs.

### 2.3 Golden captures and committed artifacts

- `docs/images/manual/*.png`: rendered UI screens. A pure bank move changes
  no pixels provided behaviour is preserved (which is the whole point of the
  gate battery). `tests/manual/check.cjs` validates links/tables/version
  stamps — no addresses. SAFE-RELATIVE; re-capture only if a stage
  accidentally changes rendering (it must not).
- Committed `build/bin/*`, `build/list/*`, `build/.buildinfo/*`: deliberately
  lag sources between merges (shipping §6). Every reorg stage legitimately
  changes them; per bank-refactor Phase 4 the regenerated binaries ride with
  the source commit, and the post-merge realign chore remains the
  orchestrator's. No sensitivity beyond churn.
- `build/vector-registry.txt` is an INPUT (hand-maintained), never restored
  blindly (shipping §5 warning) — the reorg's primary edit target.

Verdict: the hidden test-side cost of this reorg is LOW. No committed test
carries a ROM-bank-relative assumption that the planned moves break; the only
new obligations are (a) the dual-homed-label discipline above and (b) keeping
the framed-hop return contract intact (§1.4), which no test can catch at
build time and which therefore rides on emulator batteries + hardware smoke.

------------------------------------------------------------------------

## 3. Target design per owner vision

### 3.1 Bank C = home of the cmdb keyboard-action handlers

What moves: the 26 `edk.cmdb.*` handler modules of bank 1 (~2032 B measured,
§1.1.2). What does NOT move: `edk.key.hook/process` (dispatcher), the binding
tables (§3.3), the fb family (stays until the future A migration).

Byte math (planning floor = worst mode 3080, b1 spare 26 B):

- b1 frees: ~2032 B (module code leaves the bank).
- b1 adds: one stub record per externally-referenced mover label. Exact
  count computed by cross-referencing keymap `data` lines, stay-behind
  caller grep, repeat-table refs and inbound registry records
  (script `slot_census.py`): **51 distinct external labels** (per-module
  breakdown sums to the same 51; biggest single contributor: the 16
  `edk.act.cmdb.file.directory.*` labels of `edk.cmdb.file.dir.asm`).
  Cost at lean form (10 B/stub + one shared `_trampoline.bankC.ret` helper
  ~18 B — `docs/devs/function-bank-overview.md` "Stub forms"): ~530 B +
  alignment slack ≈ **~550 B**. Pessimistic all-inline variant (18 B × 51,
  no helper): ~960 B. Even the pessimistic case nets ≥ 1 KB relief.
- Net bank 1 after the move: ≈ 26 − 550 + 2032 ≈ **+1.5 KB spare (worst
  mode)**; ≥ 1.4 KB across all three modes with margin. This is the number
  that unblocks the queued consumers (§5).
- Bank C absorbs: the ~2032 B of code + its own `@stubs bankc` outbound
  section. Distinct outbound cross-bank targets from the audit: ~12-14
  (`pane.cmdb.hide/show`, `fb.refresh`, `fm.*` set, `device.list`,
  `tv.set.font`, `edb.find.search`, `fm.loadfile.slot`, `cmdb.cmd.cursor_eol`,
  …) → ~14 stub records + per-target-bank helper/raw twins ≈ 350 B. Plus the
  vector-island consequence below. Projected C usage ≈ 2.4-2.6 KB of its
  7998 B spare → **≈ 5.4 KB still free**. Comfortable.

Slot-count consequence (disclosed, mechanical, automatic): 51 external entry
points EXCEED the 32-slot main table, so bank C must carry the extension
island (slots 33-52 at `bankx.exttab >7F60`, `src/modules/equ.rom.build.asm:51-53`);
its `.ifge` guard moves >7f88 → >7f60 and `gen_vectors.py` owns that coupling
(`ceiling_errors`; shipping §5: "never lift a threshold" — here the tool
lowers it correctly and automatically). Net usable space loss: 40 B. Optional
avoidance: route the 16 directory labels through a small dispatcher to drop
below 32 externals — REJECTED for the default plan (it restructures a
user-facing hot chord family for 40 B; conservative bias; revisit only if the
owner objects to island-C).

Return-contract requirement: all 51 stubs use proven key-action forms
(trmp+`_trampoline.bankC.ret` twin, or lean where `convert-lean` proves
branch reach; inline-plain only where a stub must stay self-contained). No
tail-`b @stub` exits (§1.4 law).

### 3.2 Bank A = reserved future home for framebuffer actions (NOT migrating now)

Reservation mechanics so the future move is cheap:

- Semantics: A is declared (here, in `docs/devs/function-bank-overview.md`
  at implementation time) as the overflow pool for the fb action family.
  Nothing enforces this mechanically — banks are independent images; the
  reservation is a planning invariant kept in docs + digest.
- Future migration shape (for cost visibility, not executed now): move the
  17 `edk.fb.*` modules (~1534 B from b1) PLUS the three bank-8 residents
  (`edk.fb.del`, `edk.fb.mov.word`, `edk.act.buf.jump`, ~882 B) into A —
  same registry mechanics as §3.1; expected external-entry count also
  exceeds 32 (67 fb-scope keymap bindings + repeat-table refs) → A takes the
  island likewise. b1 would gain a further ~2.3 KB minus stub cost (~0.6 KB)
  ≈ net +1.7 KB; bank 8 would gain ~880 B of relief (it sits at 70 B).
  Preconditions then: #184 merged (it touches adjacent fb.* modules and the
  registry), and owner decision (his words: "not decided yet").
- Until then: keep `src/stevie_ba.asm` untouched; no slots allocated; the
  `@vectors banka` section stays 0/52 TRAP-filled (registry lines 381-414).

### 3.3 Binding tables stay in bank 1 — the interpretation the owner must ratify

The directive says "move all command buffer actions to bank C". This plan
reads "actions" as HANDLER CODE. The BINDING TABLES cannot follow, for a
hard architectural reason:

- The lookup walks the tables with bank 1 mapped (`li tmp2,keymap_actions.cmdb`
  then a plain byte-scanning loop, `edk.key.process.asm:88,120-146`). A
  table residing in bank C would be addressed by an absolute word assembled
  in bank 1 — at runtime the CPU reads whatever bank is mapped at >6000,
  i.e. bank 1's bytes, not C's. Making tables C-resident would require a RAM
  copy regime (like `cmdb.struct` at >a700) or a second walk mechanism — a
  materially larger project with its own residency law questions (single
  runtime home, data.dialogs precedent).
- There is no byte benefit to splitting either: the tables assemble
  contiguously in b1 regardless of file shape.

Options matrix for the keymap FILE structure (judgment split the brief asked
for):

| option | shape | bytes | risk | verdict |
|---|---|---|---|---|
| A. Keep monolithic (recommended) | one file, three tables, bank 1 | 0 change | none | **IN** — owner plan needs nothing else; linear-scan cost unchanged |
| B. Split by scope family into 3 files, same bank | editor / cmdb+dialogs / repeat as separate copy units | 0 change | low (order constraint only for duplicate key+scope pairs; §1.2) | available, zero gain — defer unless the file's maintainability forces it |
| C. Move the dialog-scope half to bank C beside the handlers | C-resident table | negative value | HIGH — breaks the walk architecture above; violates data-residency norms | **OUT — rejected with evidence** |

If the owner meant the tables too, that is a different (bigger) project and
this doc says so plainly rather than smuggling it in (§8, R1).

### 3.4 Consolidation candidates — COST/RISK/BENEFIT, recommended IN/OUT

Conservative bias applied: every OUT justified, every IN priced. Ordering
principle: first prove the pattern with the coherent cluster (§3.1), then
extend — never scatter the stages.

| # | candidate | move | COST | RISK | BENEFIT | verdict |
|---|---|---|---|---|---|---|
| 1 | `edk.cmdb.fav.toggle` (b2) | → C | 1 slot C; retarget 1 registry record (bank2 vec.18 → bankc); ~10 B stub in b1 regenerated | LOW — deps `cfg.fav.toggle` (b6) + `fm.browse.fname.set` resolve via C outbound stubs; inbound is keymap-only | relieves the MOST acute pressure point in the build (b2 = 6 B spare) and starts making "cmdb actions live in C" true | **IN — wave 2 (first stage after the core move certifies green)** |
| 2 | `edk.cmdb.cfg.save` (b5) | → C | 1 slot; retarget 1 record (bank5 vec.19) | LOW-MED — sits beside the `cfg.*` settings machinery it presets from; deps light (`pane.errline.show`, `cmdb.dialog.close`) | completes the cmdb-family story; b5 not critical (266 B) | **IN (optional) — fold into wave 2 or skip without regret** |
| 3 | `edk.cmdb.filebrowser.*` ×5 (b6) | → C | 5 slots; retarget 5 records (bank6 vec.8-11,21); C outbound stubs for `pane.filebrowser*`/`cmdb.refresh_prompt`/`cmdb.cmd.cursor_eol` (~4 targets) + twins | MEDIUM — five modules moving together keeps the cluster cohesive (law #1) but the catalogue-browser flow straddles b3/b4/b6; preview toggle shares state with `pane.filebrowser.preview` (b6, stays) | relieves b6 (38 B spare, LOW); all five bind at `pane.focus.cmdb` scope → logically cmdb family | **CONDITIONAL IN — wave 3, execute only if/when b6 pressure bites or owner wants completion; not needed for any currently queued work** |
| 4 | `edk.cmdb.replace` (b3) | → C | 5 slots; retarget 5 records; C outbound stubs ×~8 (`edb.find.replace.*` b4 et al.); bindings live in BOTH keymap tables | HIGH relative to gain — splits the replace feature cluster (actions b3↔replace engine b4↔prompt scope editor-table); bank-refactor law #1 says move cohesive clusters, and this module is one arm of a three-bank feature | b3 relief (70-116 B) — real but not urgent | **OUT — justified: cluster-splitting for modest relief; revisit only if the whole replace flow is ever re-homed** |
| 5 | b8/b9 `edk.act.*` (quit.key, quit.enter, save.all, loadbuf.probe, buf.jump, cmdb.load.buf) | anywhere | large registry surgery across TWO banks | HIGH — recent deliberate placements ("seq 33c precedent" registry comments), deep `edb.file.*` entanglement, active loadbuf-arc ownership, and #184 in flight touching registry + bank-9 vectors/stubs + `edk.key.repeat` | organizational tidiness only; no headroom crisis in b8/b9 attributable to these | **OUT — justified: re-litigates settled rebalancing mid-flight; conflicts with #184; zero urgency** |
| 6 | `edk.fb.del` / `edk.fb.mov.word` / `edk.act.buf.jump` (b8) | → A (future) | deferred cohort | n/a now | belongs to the fb family, i.e. the FUTURE bank-A cohort (§3.2), not C | **OUT now — parked in the A-reservation design** |
| 7 | `edk.key.repeat` (b8) | nowhere | — | — | frame-paced autorepeat engine, hot path, #184 modifies it | **OUT entirely — not a candidate** |
| 8 | `edk.key.hook` / `edk.key.process` (b1) | nowhere | — | — | the dispatcher IS bank 1's keyboard identity per the owner's own framing | **OUT — stays by definition** |

Net recommendation: wave 1 = the 26-module core (§3.1); wave 2 = candidates
1 (+optionally 2); wave 3 conditional on b6 pressure. Waves 2-3 are each
independently committable and independently revertible.

------------------------------------------------------------------------

## 4. Mechanics — how a module changes bank in this build system

### 4.1 Membership definition

Module→bank membership is defined SOLELY by the `copy` directives in each
bank main file (`src/stevie_b<N>.asm`, step-2 section). There is no manifest,
no link script, no object list: `build/lib/assemble.sh` invokes xas99 ONCE
PER BANK (separate assembly units → separate symbol spaces), and
`build/lib/concat.sh` concatenates the 16 × 8192-byte bins in bank order into
the 131072-byte image. Two safety properties fall out of this:

- A cross-bank label reference FAILS AT ASSEMBLY TIME (unknown symbol) —
  a missed stub is a hard error, never silent corruption (bank-refactor
  Phase 3.1). This is why staging can be aggressive about deleting copies.
- Conversely, nothing stops a WRONG-but-resolvable wiring at build time
  (e.g. a trampoline raw block whose `data bank<N>.rom` operand names the
  wrong bank) — the build cannot catch that; verification discipline covers
  it (§6 gates).

### 4.2 aorg handling and zero-cost includes

Each bank main file: step-1 copies `runlib.asm` + `ram.resident.asm` at
`aorg >2000` (assembler-satisfying relocated code; `save >6000,>8000` emits
only the >6000..>7FFF window, so these cost ZERO image bytes — proof: every
bank bin is exactly 8192 B); step-2 code/data assembles at `aorg
kickstart.code2` (= >6000) up to the `.ifge` guard; then fixed islands
(`bankx.crash.showbank >7ff0`, vdptab >7fc8, vectab >7f88, optional exttab
>7f60). Moving a module between banks therefore involves NO org/aorg surgery
in the module itself — position within the destination's copy sequence is all
that matters (dependants after dependees; preserve relative order,
bank-refactor Phase 2.1).

### 4.3 What physically changing a module's bank entails

For the cmdb migration concretely (the template for every wave):

1. **Source relocation**: cut the 26 `copy "edk.cmdb.*"` lines from
   `src/stevie_b1.asm` (their block at lines ~118-146), paste into
   `src/stevie_bc.asm` step-2 (which today jumps straight from `main:` to the
   stub includes — `src/stevie_bc.asm:63-72`). Fix banner comments the move
   falsifies (bank-refactor Phase 2.1). Note: the empty banks' step-1 blocks
   all carry the boilerplate "Activate bank 1" comment/code
   (`src/stevie_bc.asm:53-56`) — a house-wide pattern in non-boot banks
   (also b2/b3 et al.), zero image cost, never executed; tidy at most.
2. **Registry surgery** (`build/vector-registry.txt`, hand-maintained source
   of truth): allocate the 51 slots under `@vectors bankc` (TRAP-fill the
   rest; numbering ≤32 preferred but 51 forces island use — the generator
   moves the guard, §3.1); add `@stubs bankc` outbound records mirroring the
   forms bank 1 uses for the same targets today; retarget the ONE inbound
   record (bank 3 → `edk.act.cmdb.show`); the bank-1 side needs NO hand edits
   for keymap/caller sites — see step 4.
3. **Tooling promotion**: remove `'c'` from `EMPTY_STUB_BANKS` in
   `build/tools/gen_vectors.py:58` (and the `[1-8]` docstring/REGISTRY_HEADER
   mentions per bank-refactor Phase 2.3) so the generator writes a real
   `rom.stubs.bankc.asm` from the registry instead of the 9-line placeholder
   that exists today. Own commit, separate from source (shipping §6 hygiene).
4. **Stub generation does the rewiring**: `python3 build/tools/gen_vectors.py
   generate` renders `rom.stubs.bank1.asm` entries for every moved label that
   bank 1 still references (keymap `data` lines, `edk.key.process.asm` calls
   to `edk.act.cmdb.char`/`close.dialog`, the repeat table) — the SAME label
   names, so zero source edits at call sites; and renders
   `rom.stubs.bankc.asm` + the vector tables. Raw twin block
   `build/stub-raw/bank1-NN-_trampoline.bankC.blk` (copied from the bank9
   twin, `data bankC.rom` operand corrected — the classic silent-failure
   pitfall, bank-refactor pitfalls catalogue) provides the shared return
   trampoline.
5. **Regenerate + guard**: `gen_vectors.py generate` then `check` (must print
   `src matches registry`) before building.
6. **Verification**: three-mode build with verify-by-grep (§6); scoped binary
   diff — save pre-move images first, then per-bank `dd`+`cmp`: exactly
   banks 1, 3 (retargeted record), C (new occupant), plus any caller bank
   whose stub bytes changed, may differ; bank E differs by the build stamp
   only (`strings` diff shows the `EBuild:` line) — bank-refactor Phase 3.2.
7. **Listing/artifact regeneration** rides with the source commit;
   `build/vector-registry.txt` is NEVER restored/wiped (shipping §5).

### 4.4 Bank-guard behavior during transitions

The `.ifge` guard fires per mode at assembly time; a failed mode logs
"Skipping to next mode" and the script STILL EXITS 0 (shipping §5) — so every
stage gate is verify-by-grep, never exit codes. Staging rule that keeps every
committed state buildable+green: source deletions from b1 and registry/stub
additions land in the SAME commit (an intermediate state with copies deleted
but no stub records fails assembly loudly — harmless but uncommittable; an
intermediate with stubs added but copies present creates duplicate-label
conflicts in b1 — also fails assembly). The safe direction is monotone: b1
only ever LOSES bytes in these stages (guard risk strictly decreases), C's
additions are ~2.5 KB into 7998 B (no risk), and the tooling promotion
(step 4.3.3) generates byte-identical output while the bank is still empty —
provable by round-trip: `generate` over an unpopulated registry must emit the
current placeholder-equivalent files, and `extract` must re-derive the
hand-written records canonically (bank-refactor Phase 3.5).

### 4.5 Bisectability strategy

One logical cluster per stage (§6): each stage tip passes the full battery
(build ×3 verify-by-grep, `gen_vectors.py check`, subset of emulator suites
per touched surface, bank-headroom certification via `build_report` output
committed into the stage's report). Reverting any stage is a clean single-commit
revert with artifact regeneration — no irreversible operations anywhere in
the plan (extract is canonicalising, compact --reap is explicitly NOT used).

------------------------------------------------------------------------

## 5. Unblock arithmetic — the three queued b1 claimants under the new layout

### 5.1 Ten loadbuf digit-keymap entries (the headline unblock)

Mechanism (pre-scoped, owner ruling: digits restored as keymap hotkeys):
mirror the File-Buffers per-digit pattern — `data.keymap.actions.asm:535-568`
binds `key.num.0..9` to `id.dialog.bufs`, all routed through the single
dispatcher `dialog.bufs.key` which reads `@keycode1` itself (comment block at
:516-534; handler `dialog.bufs.asm`, dispatcher writes dialog state incl.
`@cmdb.dialog.var` per the held prep package). The loadbuf equivalents are
ten entries of the exact shape already present for ENTER/FCTN.9/E/X at
`data.keymap.actions.asm:771-787` (`byte key.num.N, id.dialog.loadbuf` /
`data edk.act.loadbuf.key`), appended beside that block.

- Where: `data.keymap.actions.asm`, `keymap_actions.cmdb` table (dialog-scope
  entries all live there, §1.2), bank 1 — the table cannot leave bank 1
  (§3.3) and need not.
- Byte math: 10 × 4 B = **40 B** (comments cost nothing). No new stubs, no
  new slots: `edk.act.loadbuf.key` is ALREADY a registered stub label in
  bank 1 (bank9 vec.9, `vector-registry.txt:607`) serving four existing
  bindings; ten more `data` lines referencing the same label add zero
  cross-bank layer.
- Fit proof: post-reorg bank 1 spare ≈ 1.5 KB worst mode (§3.1) ≥ 40 B with
  ~37× margin. The wall documented in wip-loadbufdisp `A-PATH-PREP.md` §9c.4
  ("~40-60 B needed: OVER the guard — bank 1 sits at 34 B spare") is dissolved
  by wave 1; that analysis remains correct PRE-reorg and is cited here only
  as the before-picture.
- Interaction with the displayname lane: the equ swap (`id.dialog.loadbuf`
  61→114, `A-PATH-PREP.md` §2-3) flips four scope bytes and is orthogonal to
  bank moves — either order works. Post-reorg, however, the pristine-build
  OFFSET claims in that package (b1.bin offsets 7880-7892) are superseded by
  the new layout; the MECHANISM (symbolic resolution, blob-hash-identical
  source) is unchanged. Integration point: the conversion resumes at the
  equ site (`src/modules/equ.asm:120`) + D1-D6 test ladder; neither touches
  any file the reorg stages touch (no registry involvement in an equ swap).

### 5.2 Paging band-height fix and dispatcher bindings (other two claimants)

Priced qualitatively — both were blocked by the 26-34 B floor, and the exact
sizes belong to their own briefs (not this lane's to design):

- Paging band-height fix (queued item 2): a geometry/render correction in the
  paging path; plausible magnitude tens of bytes in b1-local code or data.
  Post-reorg budget ≥1.4 KB absorbs any plausible size with ≥20× margin.
- Potential dispatcher bindings (queued item 3): new keymap bindings are
  4 B/entry plus, IF they introduce new cross-bank handlers, one stub (~10-18 B)
  + slot each. Even a dozen-entry binding batch with all-new handlers prices
  under ~300 B — inside the post-reorg margin. Pre-reorg, the same batch was
  impossible at any meaningful size.

Certification obligation for whoever implements them: run the three-mode
headroom capture and quote actual spare bytes in the stage report (house rule:
numbers from live tools, never remembered — shipping §5).

### 5.3 Harmonization placement implication (NOT designed here)

The queued shared-table-drawing-core harmonization task (two dialogs:
File Buffers b3 vs Load-into-Buffer b9 family) has NO natural home under the
owner's new scheme as stated: C is declared for cmdb KEYBOARD ACTIONS, A for
framebuffer actions; dialog draw/navigation code is neither. Facts to carry
into that design when scoped: bank 3 spare is 70-116 B (core cannot land
there without its own relocation); bank 9 hosts the loadbuf family with
2826 B spare; wip-loadbufdisp `A-PATH-PREP.md` §9b-9c measures the duplicated
primitives at ~206 B (bufs side) / ~292 B (loadbuf side) and prices a shared
core + adapters + stubs near the larger copy plus registry overhead — savings
are maintenance ergonomics, not ROM bytes. If the owner later wants a neutral
home, the B/D reserves (§3.2-style declaration) are the clean answer. This
doc records the implication only; harmonization design is explicitly out of
scope.

------------------------------------------------------------------------

## 6. Staged plan proposal (subject to owner ratification)

Gate battery per stage (abbreviated "the battery"): `bash
build/build.sh 2480 3080 6080` + verify-by-grep of BOTH signature groups
(raw-log case-insensitive `.error|aborted|unsupported|file not found` = 0;
house signatures `Unknown symbol|*****|Errors? found|Skipping to next mode|
DRIFT` = 0, benign FINALGROM-copy exception noted) + composite freshness/size
(3 × 131072 B) + `gen_vectors.py check` + `check_structs.py` + battery subset
of emulator suites named per stage + bank-headroom capture quoted in the
report + cross-worktree leakage check (`git -C <main> status --short --
build/` empty). Hardware-smoke touchpoints marked [HW] where owner testing
is advised at each semantic boundary (house culture: user-producible
verification).

### S0 — THIS DOCUMENT + owner ratification checkpoint (HARD GATE)

Deliverable: this file, committed on `chore-bank-reorg-plan` (local only).
Ratification checklist for the owner, each item a yes/no:

1. Interpretation ruling (§3.3/R1): "move all command buffer actions to bank
   C" = handler CODE moves; binding tables + repeat table + dispatcher stay
   in bank 1. (Alternative reading = bigger project, needs its own spike.)
2. Wave structure (§3.4): wave 1 = 26-module cmdb core; wave 2 =
   `edk.cmdb.fav.toggle` (+ optionally `edk.cmdb.cfg.save`); wave 3
   (filebrowser ×5) CONDITIONAL on b6 pressure. Confirm or amend the IN/OUT
   list.
3. Island-C acceptance (§3.1): bank C takes the extension island (guard
   >7f60) because 51 external entry points exceed the 32-slot main table;
   alternative (directory-chord dispatcher refactor to stay ≤32) rejected
   by default.
4. Sequencing (§7): reorg waves land before/around #184/#185 merge traffic
   per the map; digit-hotkey restoration (S3) scheduled after wave 1.
5. Bank A / B / D reservation semantics (§3.2) recorded in
   `docs/devs/function-bank-overview.md` at implementation time.

Duration prediction (§12): S0 is this lane — actuals disclosed in §9.

### S1 — Bank-C infrastructure dry run (no behaviour change)

Edits: `gen_vectors.py` EMPTY_STUB_BANKS promotion ('c' out; docstring/
REGISTRY_HEADER mentions) + registry skeleton for `@stubs bankc` (empty or
placeholder-consistent) + raw twin block `bank1-NN-_trampoline.bankC.blk`
added WITHOUT activating any reference (or added inert — implementer chooses
the minimal-diff route; round-trip proof decides). Certification:
`generate` produces byte-identical src files (round-trip contract, gen_vectors
docstring); battery full; headroom IDENTICAL to baseline (§1.1.1 table) —
this stage must move zero bytes. Rollback: trivial revert. Duration:
10-20 m worker clock (micro-probe class + first-run provisioning amortised).

### S2 — Wave 1: the cmdb core cluster (26 modules, b1 → C)

One cohesive cluster in one commit (bank-refactor law #1; picker-cluster
precedent of 2026-12-26 moved two dialogs + full registry surgery in one
stage). Contents exactly per §4.3 steps 1-7. Battery: full three-mode build
+ verify-by-grep + gen_vectors check + scoped binary diff (banks 1/3/C +
caller-stub-changed banks; E = stamp only) + emulator subset focused on the
moved surface: `editing`, `picker`, `history`, `favorites`, `shortcuts`,
`replace`, `filemenu`, plus `boot`/`navigation` as invariant anchors;
[HW] owner smoke AFTER this stage: exercise the moved chords on real hardware
or FinalGROM — movement keys (FCTN+S/D/E/X/H/L), modifier deletes (FCTN+1/3),
file dialogs (^O family save/open/delete/print flows), Options dialog letters
(^A/^C/^O/^F/^L/^S), directory chords (^0-^9, ^A-C, ^I, ^F-G), Find/Replace
walk — because the framed-hop return contract is the one failure class the
build cannot see (§1.4). Headroom certification: b1 ≥ ~1.4 KB spare all
modes; C ≥ ~5 KB spare; no bank tighter than baseline. Risk register:
dual-homed symbol latence (§2.1 — monitored, not blocking); trampoline-twin
operand error (mitigation: binary-diff inspection of generated stub bodies,
bank-refactor Phase 3.3); per-mode variance surprise (mitigation: all three
modes gated every stage anyway). Rollback: single-commit revert + artifact
regen. Duration: 50-90 m worker clock (stacked-multi-commit/feature-class
band; escalators: registry surgery breadth, binary-diff triage) + 15-30 m
orchestrator overhead (§12 additive law 1).

### S3 — Digit-hotkey unblock (the queued consumer #1)

Ten `key.num.N, id.dialog.loadbuf` entries appended beside the existing
loadbuf block (`data.keymap.actions.asm:771-787` region), handler
`edk.act.loadbuf.key` (existing stub label — zero cross-bank additions),
pattern-mirroring :535-568. RED-proof per shipping §9: demonstrate the digit
keys are inert BEFORE the entries land (loadbuf-nav/targeting suites), green
after. Battery: full + `loadbuf*` suite family + `slotpanel` neighbour run
(not edited); [HW] owner smoke: digits 0-9 inside the Load-into-Buffer
dialog jump to the numbered buffer. Fit: 40 B vs ≥1.4 KB margin (§5.1).
Dependency: S2 landed AND the A-PATH-PREP conversion's owner-ruling sequence
(digit restoration as keymap hotkeys) — coordinate with the displayname
lane so the equ swap and the digit entries do not race the same file region
(same file, different hunks: equ.asm vs data.keymap.actions.asm — actually
disjoint files; the real coordination is test-ladder ordering, D-lane owns
the suites). Duration: 15-25 m (focused-diagnostic class) + overhead.

### S4 — Wave 2 consolidation (fav.toggle ± cfg.save)

Per §3.4 rows 1-2: registry retargets (bank2 vec.18 → bankc; optionally
bank5 vec.19 → bankc), module copies move, C outbound stubs for
`cfg.fav.toggle`/`fm.browse.fname.set` already exist or are added in the same
registry commit. Battery: full + `favorites`, `fileio`, `filemenu` subsets;
headroom certification (b2 relief visible: 6 B → ~170 B; C still ≥ ~5 KB).
[HW] optional: favorites toggle chord in the Open dialog. Rollback: revert.
Duration: 25-40 m. Gate condition: S2 certified green for ≥ one review cycle
(pattern proven before extension — conservative bias).

### S5 — Wave 3 (conditional): filebrowser ×5 b6 → C

Only if b6 pressure materialises or owner ratifies completion. Same shape as
S4 at five-module scale; battery adds `pickerpreview`, `preview`; [HW]
catalogue-browser chords. Duration: 30-50 m. Skippable without regret.

### Stage-order rationale and bisectability

Every stage tip is independently committable, gate-certified and revertible;
b1 headroom increases monotonically across S2-S5; no stage depends on bank A/B/D
content; the only cross-lane dependencies are S3 ↔ displayname lane (test
ordering) and the §7 sequencing against #184/#185. Hardware-smoke touchpoints
sit at each semantic boundary (key-routing changes after S2 and S3; catalog
chords after S5).

------------------------------------------------------------------------

## 7. Conflict / sequencing map

### 7.1 Open-branch reach vs the reorg

- **#184 feat-split-view (DRAFT, open; tip `fa712972`, 30 files):** touches
  `build/vector-registry.txt`, `src/modules/rom.vectors.bank9.asm`,
  `rom.stubs.bank9.asm`, `src/stevie_b9.asm`, `edk.key.repeat.asm`,
  `equ.asm`, the fb.* render set (`fb.cursor.{bot,botscr,down}`,
  `fb.dumpdirty`, `fb.goto.toprow`, `fb.refresh`, `fb.vdpdump`),
  `pane.topline`, `pane.vdpdump`, `tib.uncrunch`, `tv.reset`,
  `edb.file.switch`, `vdp.cursor.tat.fb`, `split.engine`/`split.calc.budget`
  + splitview suites (file list verified by name-only diff vs 9c4c1f74).
  Overlap with this plan: (a) the REGISTRY — every reorg stage edits it;
  collisions are resolvable centrally per shipping §10 (hunk-level, both sides
  append), but the orchestrator should avoid landing heavy registry surgery
  and #184 updates in the same window; (b) bank-9 adjacency — avoided
  entirely by the §3.4 OUT verdicts on candidates 5-6; (c) `equ.asm` — the
  reorg adds no equates (S1-S5 touch no equ values), so only the displayname
  lane's one-value swap collides, trivially. RESIDUAL: `edk.key.repeat.asm`
  (#184-modified, bank 8) is OUT of all reorg waves — no interaction.
- **#185 slotpanel heal (LANDED mid-lane as `40c7c891`):** touched
  `tests/cases/slotpanel.test.cjs` only. Zero file overlap with the reorg;
  its landing RELEASES the D6 ladder rung of the displayname lane
  (A-PATH-PREP §4 D6: staged-only until #185 lands) — that rung is now
  unblocked. Independent track; this plan's base (`9c4c1f74`) predates the
  merge by one commit-pair, which is test-file-only.
- **displayname branch `feat-loadbuf-displayname`:** base 9c4c1f74, ZERO
  commits (verified in `wip-loadbufdisp/stevie`: HEAD = 9c4c1f74, only
  probe-build artifact churn in status). Its equ swap is orthogonal to the
  reorg; its digit-hotkey tail benefits from S2+S3.
- **#111 kbd-engine-bank9 (OPEN since 2026-12-25, unmerged):** predates the
  multi-file-buffer era; experiments with keyboard-engine placement
  ("resident kbscan stub + bank-9 engine body", "fix farjump p1") — i.e.
  exactly the territory this plan systematises, with an older mental model.
  Recommendation: owner close-or-supersede it; leaving it open invites
  confusion about whether keyboard-engine placement is already decided.
- Other open PRs (#181 outcome pins, #182/#183 skills docs, #136/#137 plan
  drafts): disjoint from every file the reorg stages touch.

### 7.2 Recommended global sequence

The dispatch hint was: reorg ratify → reorg implement → C1 hotkeys →
displayname conversion (D1-D6 ladder) → harmonization. VERIFIED against
evidence, with two corrections:

1. **Ratify + S1** (infrastructure dry run) can proceed immediately — zero
   conflict with anything open.
2. **Correction 1 — the displayname conversion does NOT have to wait for the
   reorg.** Its substance (equ 61→114, prompt-class conversion, D1-D6
   ladder) is size-neutral wherever it lands (A-PATH-PREP §2(4)/§7: four
   operand bytes flip; no new b1 bytes beyond the existing entries). Only the
   DIGIT-HOTKEY RESTORATION needs freed b1 space. Therefore: displayname
   conversion (minus digits) may run in parallel with S2; the digit tail
   queues behind S3 regardless. Running them strictly serialised wastes a
   cycle for no safety gain — the two lanes touch disjoint files
   (equ.asm+tests vs registry+copies+keymap-append-region; S3 and the digit
   entries touch the same keymap REGION, so S3 stays the single writer of
   those ten lines — one-writer law, shipping §3).
3. **Merge-traffic drainage around S2:** #184 is draft/owner-gated and
   #185 is test-only; neither blocks S2's files directly, but #184's pending
   registry/bank-9 edits argue for landing S2 (and ideally S3/S4) BEFORE
   #184 matures into a merge, or having the orchestrator sequence the
   registry hunks deliberately. Do NOT schedule wave-3-style b8/b9-adjacent
   work while #184 is open (it isn't, per §3.4 — the plan already avoids it).
4. **C1 hotkeys** (the digit restoration = S3) after S2 certified.
5. **Harmonization last**, as a scoped feasibility/design lane of its own
   (§5.3 placement question included), after the bank picture has settled —
   consistent with A-PATH-PREP §9d's align-in-place-not-shared-refactor
   recommendation, which this plan does not disturb (no dialog modules move).

Recommended order, compressed: **ratify → S1 ∥ displayname-conversion-minus-digits
→ S2 → S3 (+digit tail of displayname) → S4 → [#184 drain when ready;
#185 already landed `40c7c891`] → harmonization feasibility → S5 only if b6
bites.**

------------------------------------------------------------------------

## 8. Risks that change the owner's picture (honesty section)

- **R1 — "Move all command buffer actions to bank C" is only half-executable
  as literally written.** The BINDING TABLES (`data.keymap.actions.asm`,
  1014 B) and the dispatcher (`edk.key.process`, 330 B) must stay in bank 1:
  the CPU scans the tables with bank 1 mapped; C-resident tables would need
  a RAM-copy architecture (§3.3, rejected with evidence). Handler code moves
  cleanly; the owner should ratify this reading explicitly (S0 checklist
  item 1) before anyone starts cutting copy lines.
- **R2 — The framebuffer family is not wholly in bank 1.** ~882 B of it
  (del/word-motion/buffer-jump handlers) already lives in bank 8 behind stubs
  (§1.1.3). The future bank-A migration cohort must include them, and doing
  so relieves ceiling-bound bank 8 — a benefit worth remembering when the
  A-decision comes up ("later... not decided yet").
- **R3 — Bank C will not look like a plain bank.** 51 external entry points
  exceed the 32-slot main table → C carries the extension island and its
  guard drops to >7f60 (§3.1). Mechanical and automatic (gen_vectors owns
  it), but the owner should not be surprised that C joins banks 3/4 in the
  island club.
- **R4 — The b1 wall is worse than the day-number.** Worst-mode spare is
  26 B (3080), not 34 B (§1.1.1). Three consumers queued correctly; the
  reorg's first real payoff is making b1 breathable (≥1.4 KB).
- **R5 — The ID<100/≥100 boundary is NOT the fb/cmdb family boundary.** It
  encodes prompt capability, with the pickers (35/36) and replace.confirm
  (112) as documented exceptions (§1.3). Consolidation logic keyed to ID
  ranges would mis-sort; key it to focus-domain tables + handler families.
- **R6 — Latent dual-homed-symbol exposure in the test harness.** After
  moves, handler labels exist at two listing addresses; no current test pins
  such labels (audited, §2.1), but future pins would throw. Carry the
  discipline forward; do not "fix" the harness speculatively.
- **R7 — Stale competing branch.** #111 (kbd-engine-bank9, Dec-25) occupies
  conceptual ground this plan re-decides; recommend closure to keep the
  decision record single-sourced (§7.1).
- **No mechanical objection found to the core proposal.** Within the R1
  reading, the owner's vision is executable with the staging below, and the
  headroom arithmetic supports every claim in it with ≥20× margins on the
  queued items.

------------------------------------------------------------------------

## 9. Methodology, coverage statement, duration accounting

Coverage — what was attributed and how:

- Bank membership: EVERY copy directive of all 16 `src/stevie_b*.asm` parsed
  (script `scratch/dep_audit.py`), nested copies expanded through the real
  include paths; per-bank expanded-file counts: b0=15, b1=73, b2=44, b3=60,
  b4=55, b5=43, b6=42, b7=35, b8=37, b9=31, a/b/c/d=17 each, e=22, f=20.
- Module sizes: parsed from fresh mode-6080 listings (copy-unit boundary
  markers `> file.asm` / `< parent` + emitted-address tracking;
  `scratch/listing_spans.py`). Span = first-emitted-address-to-next-unit-start
  → UPPER BOUND including inter-unit padding. Disclosed approximation; used
  only for planning magnitudes, never for guard arithmetic (guards come from
  the build's own headroom report).
- Keymap census: all 236 keyed entries + 17 repeat pairs parsed and
  classified (`scratch/keymap_census.py`, `keymap_handler_map.py`); 4 edge
  cases hand-resolved (colon-less aliases `edk.act.cmdb.clip.1/2/3`;
  raw-block-mediated `dialog.main` ×2; `edk.act.up/home` dual-appearance).
- External-entry computation: union of keymap refs into movers, stay-behind
  caller refs, repeat-table refs, inbound registry records
  (`scratch/slot_census.py`) = 51 distinct labels; per-module sum agrees.
- Headroom: three fresh full builds (2480/3080/6080), per-mode `bank_report`
  captured; gates verified by raw-log signature grep (zero hits in all three)
  + composite sizes + `gen_vectors.py check`.
- Dependency sketches: outbound/inbound audits via `scratch/dep_audit.py` /
  `dep_summary.py` / `inbound.py` over registry + expanded sources.

Left INDETERMINATE (and why):

- Per-MODE byte variance of individual mover modules (only bank totals were
  measured per mode; the observed total spread across modes is ≤8 B for b1,
  so per-module mode-sensitivity is bounded small but not individually
  proven).
- Final stub-FORM mix (lean vs inline vs trmp) for the 51 stubs — depends on
  branch-reach measurements `convert-lean` will make at implementation time;
  the byte budget above prices both extremes.
- Whether xas99 emits the four MULTI-class labels identically in every
  consuming listing — empirically green today (suite passes), reasoned about
  in §2.1, not exhaustively proven per-label.
- #184's eventual merge timing (draft, owner-gated) — sequencing advice in
  §7 is conditional on it.

Withheld claims: NONE. Nothing in this doc is asserted that was not measured
or cited to a file:line; where judgment entered (IN/OUT recommendations,
interpretation ruling R1), it is labelled as advice/options, not fact.

§12 element 7 — duration prediction vs actuals (bands per
`docs-skill-duration-law`, shipping §12 on branch
`origin/docs-skill-duration-law`, not yet merged at time of writing):

- Dispatched predicted band: 45-90 m worker clock (spike-with-design-output
  class widened for whole-build-system mapping + pin audit; splitview-S0
  anchor 29 m for a narrower census).
- ACTUAL (this lane): ≈ 85-100 m from provisioning to report-write
  (anchored on worktree creation → first build log timestamp 15:31 →
  report write; the lane ran three full builds, two extra per-mode rebuilds,
  and seven scratch analysis scripts). Top-of-band / slightly past: the
  materialised escalators were PIN-AUDIT BREADTH (white-box sweep across
  cases/, harness/, screenshots pipeline, committed artifacts, tracked
  probes) and THREE-MODE headroom certification — both named in the dispatch;
  the feared position-dependent-code entanglement did NOT materialise (§1.4
  scan: zero hits). Orchestrator overhead (+15-30 m, §12 law 1) is separate
  and not included here.
- Provisioning note (§12 additive law 2): fresh worktree + spectra2 copy +
  npm install cost the predicted +5-10 m once.

Commands that produced the evidence (all runnable from the planning
worktree): `bash build/build.sh 2480 3080 6080` (plus per-mode reruns),
`python3 build/tools/gen_vectors.py check`, the `scratch/*.py` census
scripts, targeted greps cited inline throughout.
## 10. S2 execution log — wave-1 surgery, the regression, mechanism closure, OWNER HOLD (2027-01-01)

Status banner: **OWNER HOLD — DO NOT PROCEED** (Jan 1 evening). The four-door decision (§10.4) is
pending; no wiring changes since the HOLD; this section is an uncommitted working-tree note
(commit decision deferred to owner). Findings detail: `scratch/mechanism/s2-p2-findings.md`;
owner package: `scratch/mechanism/s2-owner-decision-package.md`.

### 10.1 Addendum — the clip leaf-retreat (the §10 reference in the stevie_bc.asm / rom.stubs.bankc.asm headers)
Mid-wave the census met a blind spot: the colon-less aliases `EDK.ACT.CMDB.CLIP.1/.2/.3`
(edk.cmdb.file.clip.asm:7/11/15) pushed external-name demand to 54 against the hard cap of 52
(32 main + 20 island, generator-enforced SLOT_MAX). Ruling: **LEAF RETREAT 25/26** —
`edk.cmdb.file.clip.asm` (~62 B, true leaf) stays pristine in bank 1; the placement-only law is
preserved; dispatcher-folding / geometry-extension / raw-thunks were considered and rejected at
ruling time. Ruling conditions (a)–(g) — including the documented-deviation clause, the 51/52
slot-ledger entry, and sweep-script persistence — live in the lane's working notes
(scratch/mechanism/); this subsection is the durable summary. The geometry-headroom conversation
is DEFERRED-NOT-AVOIDED until S4/S5 carry real numbers.

### 10.2 The regression (found before any commit — containment held)
After mover surgery + lean-stub wiring the navigation trio went deterministically red and the
crash banner appeared: `System crashed near >6186, Caller address near >2FDA` (6186 = bank-1
`edkey.keyscan.hook`@>617C+0xA; 2FDA = exactly `kthread_exit`). 69-unique-red set,
mode/form-independent; the picker "hang" is a regression-induced js99er event-pump wedge
(lean@3080 189.6 s / lean@6080 432.6 s / inline@3080 320.3 s; never at 2480, pristine, or V-C).
ZERO commits past the red set; contaminated vs trustworthy evidence segregated; tree frozen at
documented experimental state **"build-e"**.

### 10.3 Mechanism closure (sealed arithmetic)
The ROM's own leak assertion (`ci stack,sp2.stktop` in edkey.keyscan.hook) fires at the first
menu transition: regressed R9 => **>A8EE = 18 bytes / 9 words** below baseline; pristine A/B
(stash/pop cycle, timestamp-verified): **ALL legs GREEN** ⇒ every deviation surgery-introduced.
Chain: `rom.farjump` pushes tmp0–3 onto the value stack; only an **unwinding** target pops them
(fall-through return protocol, read in full). The trio chain strands 4 (show-farjump into the
hook-exit action) + 1 (wrapper r11 frame) + 4 (debounce-mirror farjump into the multi-frame
tmgr1/kthread walk) = **9 words = 18 bytes = A8EE exact**. Raw tail-safe stubs fix the wrapper
frame but cannot fix the temp-stranding — orthogonal layer ⇒ **no registered AND no raw kind can
invoke cross-bank stack-neutrally for the tail-exit class**. F-A equ-cure tried and
**EVIDENCE-KILLED** (bank-C port + local >2F2E fetches invalid bytes under the step-1 library
layout → silent regime exodus wp>0300, all input dead); reverted; its footprint had been
wiring-only. Consumer census: 84 data-word + 10 tail-site consumers, zero call-class
(scratch/mechanism/consumer-audit.txt); extab exonerated. Anomalies logged-not-chased:
`fj.stackpnt` reads >0000 constantly despite working farjumps; earlier V-C green inconsistent
with today's model (coverage/timing suspect).

### 10.4 The four doors (owner ruling PENDING) + orchestrator recommendation
1. **ALT-1** SP/farjump repair shim(s) — hand-authored raw-emitted bank-C shims neutralizing the
   stranding at every non-unwinding farjump landing; wiring-layer only (stub-raw + registry +
   generated), zero mover/tooling lines; NEW micro-mechanic needing owner blessing; must sit at
   every hop of multi-hop chains (51 consumer records + 3 resident mirrors + debounce).
2. **ALT-2** owner package adjusting the leak-assertion boundary in edk.key.hook.asm (stay-behind,
   hot-path semantics — weakens a global safety net).
3. **ALT-3** defer the cluster from wave-1 (audit: zero call-bl refs to the 51 labels ⇒ no safe
   subset exists; the ~2 KB relief would not materialize; diagnosis preserved).
4. **ALT-4** owner package = generator tail-safe kind (forbidden F-B′(ii) tier here) and/or a
   rom.farjump sibling entry skipping the temp pushes for non-unwinding targets (generator
   architecture).
Orchestrator recommendation relayed to owner: **BOUNDED ALT-1 PILOT** — shim template on ONE
chain class only (the converted show/close-dialog trio), stack-parity probe fixture + trio-leg
validation, composition-cost extrapolation across the 51 records BEFORE any fleet decision;
explicit falsification criterion (trio still RED with shims ⇒ theory incomplete ⇒ stop, package
v2 with new evidence) and a rollback recipe. Plain-language explanation delivered to owner
Jan 1 evening; ruling pending under HOLD.

### 10.5 Frozen-state inventory (resume anchor)
Tree `wip-bankreorg-s2/stevie`, branch `chore-bank-reorg-s2`, HEAD `7466c218` (= dev tip
post-#188), **zero commits, nothing staged**. Composition "build-e": frozen V-D surgery +
show/close-dialog raw-lineage conversions + debounce mirror restored + equ-cure removed. Builds
green (both grep-signature groups, 0 hits), `python3 build/tools/gen_vectors.py check` clean;
headroom b1 1142 / b3 108 / bc >6B74. Modified tracked: src/modules/rom.stubs.bank{1,3,c}.asm,
src/modules/rom.vectors.bank{1,c}.asm, src/stevie_b1.asm, src/stevie_bc.asm,
build/vector-registry.txt (+ generated listings/binaries/buildinfo). Untracked evidence:
scratch/baseline/, scratch/mechanism/ (findings, owner package, consumer audit, 65-crash-dump
corpus), scratch/scripts/s2/ (probe-spdrift.cjs, probe-trio-parity.cjs, watchdog_run.py,
s2_registry_surgery.py). Predicted committed-lean relief if shipped: **+1492 B worst-mode** b1.

### 10.6 Resume protocol + downstream gating
On owner ruling: relaunch the S2 lane from build-e (inventoried above); if ALT-3 (stand-down),
archive the cluster with the diagnosis preserved and re-plan the waves without the ~2 KB
assumption. Downstream gates unchanged: **S3 digit-hotkey unblock** (ten loadbuf entries, ~40 B
against freed ≥1.4 KB — slot-headroom precondition applies), then **displayname conversion**
(A-PATH-PREP ladder D1–D6), then **dialog harmonization**. All await owner GO; none may start
under HOLD.
