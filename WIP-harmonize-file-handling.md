# WIP — harmonize file handling

Branch `harmonize-file-handling`, from `options-file` @ 27385749.
Goal (user request): the high-level file operations exist in **two versions** —
one for the editor buffer, one for the file picker and settings. Harmonize
them into a **single high-level set**, add callback hooks where the unified
flow needs them, and bank the ROM savings from the removed redundancy. File
I/O is the most delicate area of Stevie, so this is staged: every stage ends
with a full build and the whole test suite (59 cases, four modes) green
before the next one starts.

## The two versions, mapped (before)

**Version 1 — editor buffer (bank 2):**

| routine | what it duplicates |
|---|---|
| `fh.file.read.edb` | PAB header+descriptor+open; record read+status+clamp; length-prefixed copy; close paths (eof/error/interrupt/memfull); callback-assert chain; KB counter; dead `offsetopcode` CPU-buffer branch |
| `fh.file.write.edb` | PAB header+descriptor+open; record write+status; close paths; callback-assert chain; KB counter |

**Version 2 — picker + settings:**

| routine | where | what it duplicates |
|---|---|---|
| `fh.file.read.mem` | bank 2 | PAB header+descriptor+open (template-driven); record read+status; length-prefixed copy; close paths; callback-assert chain — used by `fm.directory` (catalog) and `fm.clock.read` |
| `cfg.file.open` / `cfg.file.close` | bank 5 | PAB header+descriptor+open; close+cleanup — own copy of the PAB template (`cfg.pab.header`, byte-identical to `fh.file.pab.header`) |
| `cfg.line.read` | bank 5 (cfg.load.asm) | record read+status+clamp+copy |
| `cfg.save.record` | bank 5 | record write+status |
| `fh.file.delete` | bank 2 | PAB header+descriptor; callback-assert chain |

So the DSR protocol (PAB setup, open, record read, record write, close,
status handling, callback validation) is implemented **five times**, and the
settings file even carries its own copy of the PAB template.

## Design — two tiers, one protocol implementation

**Tier 1 — `fh.file.common.asm` (new, bank 2): the single protocol.**

| routine | input | output / effect |
|---|---|---|
| `fh.cbs.assert` | `@fh.callback1..5` (contiguous, +80..+88) | crashes on an insane pointer; replaces the 4 hand-rolled assert chains |
| `fh.file.pab` | `@fh.fname.ptr`, `@fh.pabtpl.ptr` | copies the 9-byte PAB template + appends the file descriptor to the VDP PAB |
| `fh.file.open` | `@fh.fname.ptr`, `@fh.pabtpl.ptr`, `@fh.ftype.init` | `fh.file.pab` + `xfile.open` + status into `@fh.pabstat`/`@fh.ioresult`; `tmp0 = >0000 ok / >ffff error` |
| `fh.file.read.rec` | `@fh.ram.ptr`, `@fh.reclen.pref` | `file.record.read` + status + clamp to `fh.rec.length` + optional length-prefix + copy to RAM; `tmp0` result; `@fh.reclen` = bytes |
| `fh.file.write.rec` | `@fh.wram.ptr`, `@fh.reclen` | clamp + copy to `fh.vrecbuf` + `file.record.write` + status; `tmp0` result |
| `fh.file.close` | — | `file.close` + clear `@fh.fopmode` + clear the >83a0 scratchpad garbage (the five hand-rolled close/cleanup copies) |
| `fh.counter.add` | `@fh.reclen` | the KB progress counter (read.edb + write.edb copies) |

New fh struct fields (from `fh.free`, +218): `fh.wram.ptr`, `fh.reclen.pref`.
`fh.ftype.init`/`fh.ram.ptr` already exist (the +90/+92 overload slots).

**Tier 2 — the high-level operations, all built on tier 1:**

- `fh.file.read.edb`, `fh.file.write.edb`, `fh.file.read.mem`,
  `fh.file.delete` keep their callback interfaces (callback1..5 slots,
  unchanged semantics) and their caller-specific logic (SAMS pages, editor
  index, line termination, FCTN-4, circbreaker, catalog processing) — but
  their PAB/open/read/write/close/assert plumbing becomes calls into tier 1.
- The dead `offsetopcode` CPU-buffer branch in `fh.file.read.edb` is dropped
  (documented dead since FastMode removal, a6bb7535 — `file-io-diagnostics.md`).

**Settings (bank 5) moves onto the shared set:**

- `cfg.file.open` → `fh.file.open` (template `fh.file.pab.header`);
  `cfg.file.close` → `fh.file.close`; `cfg.pab.header` data deleted.
- `cfg.line.read` becomes a thin wrapper: `fh.file.read.rec` (no prefix,
  target `cfg.line`) + the cfg-specific uppercase/keepcase handling.
- `cfg.save.record` becomes a thin wrapper: set `@fh.wram.ptr`/`@fh.reclen`,
  call `fh.file.write.rec`, keep the `@outparm1` convention its callers use.
- Cross-bank: 4 new bank-2 vector slots (14-17) + 4 lean stubs in bank 5,
  joining the existing `helper bank2` group.

**Callback hooks — what is and isn't added.** The unified set needs no new
hook *slots*: the high-level operations keep callback1..5, and the
settings/history flows are status-driven straight-line orchestration (parse,
keepcase, tolerate-missing-file) that gains nothing from hooks — they call
the primitives and branch on the result. The new shared mechanism is
`fh.cbs.assert`: every high-level operation validates its callbacks through
one routine instead of four ad-hoc chains (which also fixes a latent gap —
`fh.file.write.edb` never validated its callback4). Routing settings through
`fh.file.read.mem` with callbacks instead of the thin wrappers was considered
and rejected: it restructures the boot-critical settings flow for no extra
savings; the wrappers keep the risk surface small. Noted as a follow-up.

**Out of scope (follow-ups):** `fh.file.load.bin` / `fh.file.load.ea5`
(binary/EA5 image loading is a different operation class — `io.op.load`,
chunked), and the `fh.file.read.mem`-as-the-only-reader convergence hinted
at in its header comment.

## Staging (each stage: build 4 modes, 59/59 green, bank report)

0. Plan (this file) + baseline. **Done — 59/59 on `options-file`.**
1. `fh.file.common.asm` + struct fields + registry slots + bank-5 stubs;
   nothing calls it yet → suite must stay green, bank deltas recorded.
   **Done — `f19d0294` (stages 1-4 together).**
2. `fh.file.read.mem` onto tier 1 (simplest consumer, exercises open +
   read.rec + close + assert). Catalog and clock cases cover it. **Done.**
3. `fh.file.read.edb` + `fh.file.write.edb` onto tier 1 (+ drop the dead
   offsetopcode branch). Heavily covered by `fileio.test.cjs`. **Done.**
4. `fh.file.delete` onto tier 1 (fh.file.pab + cbs.assert). **Done.**
5. Settings onto the shared set (cfg wrappers, cfg.file.* removed,
   cfg.pab.header deleted). Covered by `settings.test.cjs` +
   `history.test.cjs` + every boot case. **Done — `e3699b36`.**
6. Docs (`function-table.md`, `function-bank-overview.md`, this file),
   bank report, final commit. **Done.**

## Result

**Done — 59/59 in all four modes (2480/3080/4880/6080); `gen_vectors.py check`,
`vector_report.py` and `bank_report.py` clean.** The DSR protocol (PAB setup,
open, record read/write, close, status handling, callback validation) now
exists once, in `fh.file.common.asm` (bank 2); the five high-level operations
and the settings/history adapters are built on it.

Bank headroom: bank 2 402 → **564 B** free, bank 5 888 → **998 B** free
(net ~270 B removed across the two banks; the tier-1 addition is smaller than
the five hand-rolled copies it replaces).

### Bugs found on the way (all fixed)

- **`fh.cbs.assert` clobbered the EQ flag** — an `ai tmp0,2` sat between
  `mov *tmp0,tmp2` and its `jeq`; removed.
- **`fh.file.read.rec` did not set `@outparm1` on end-of-file** — callers
  read the previous record's success and never stopped; now `seto @outparm1`
  at `fh.file.read.rec.eof`.
- **`fh.ram.ptr` overloaded `fh.kilobytes.prev`** (+92) — the editor flow
  sets it per record while its callbacks read kilobytes.prev; moved to
  `fh.struct+222`.
- **`.pushregs 2` / `.popregs 3` mismatch** in `fh.file.read.rec` and
  `fh.file.write.rec` — the stack drifted +2 words per call and the return
  address was popped as garbage (`>0010 >02B2: Illegal`); both exits are now
  `.popregs 2`.
- **The bank-5 ROM descriptor trap (stage 5, the interesting one).** `cfg.fname`
  is a bank-5 ROM address, but `fh.file.pab` reads the file descriptor from
  `@fh.fname.ptr` while **bank 2 is mapped** (the settings flow reaches it via
  the vec.14 stub). The DSR therefore read bank-2 ROM at that address, built a
  garbage descriptor and failed the open with `io.err.bad_device_name`
  (`@fh.pabstat = 0`, wbit2 set) — the settings file silently never loaded.
  The editor flows never hit this because their descriptors live in RAM/VDP.
  Fix: `cfg.file.open` copies `cfg.fname` into the RAM buffer `fh.name.buf`
  (`fh.struct+224`, `fh.free` moved to +236) before every default open, via
  `cfg.hist.copy` — the same pattern `cfg.hist.init` uses to install the
  history default. Diagnostic note: a failed open here looks exactly like a
  missing file (silent boot, defaults kept), and the only visible trace is
  `@fh.ioresult = >2000` with `@fh.pabstat = 0`.

### Follow-ups (noted, not done)

- `fh.file.load.bin` / `fh.file.load.ea5` stay on their own chunked
  `io.op.load` protocol (different operation class).
- `fh.file.read.mem`-as-the-only-reader convergence (its header comment).
- Settings could route through `fh.file.read.mem` with callbacks instead of
  the thin wrappers — rejected here as boot-flow risk for no extra savings.

## Risks and guard rails

- **Boot-critical settings flow**: stage 5 is the riskiest; settings +
  history + boot cases run after every step, and the stage is reversible
  per commit.
- **Per-record call overhead**: `fh.file.read.rec`/`write.rec` are direct
  in-bank calls from bank 2 (editor files: no stub, no measurable cost);
  settings/history files are ≤ 12 records, so their stub overhead is
  irrelevant.
- **Bank headroom**: bank 2 has 402 B free, bank 5 888 B. Tier 1 adds ~350 B
  to bank 2, tier 2 removes ~400 B from it — near break-even; bank 5 saves
  an estimated 200-300 B. Measured after every stage; if bank 2 runs out,
  tier 1 moves to a roomier bank with stubs (the per-record cost is
  acceptable, see above).
- **Status conventions**: tier 1 standardizes on the spectra2 convention
  (`tmp0 = >0000/>ffff`, status in `@fh.pabstat`, wbit2 in `tmp2` internally)
  — the convention `cfg.*` and `read.mem`/`delete` already use; the edb
  flows keep their `wbit2` checks at the call site.
- **The `>83a0` scratchpad clear and the dsrlnk reuse cache** stay exactly
  where they are (inside the spectra2 wrappers / the edb prexit paths);
  tier 1 does not touch the reuse mechanism.