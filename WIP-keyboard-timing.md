# WIP — keyboard timing: missed keystrokes during fluent typing

Last updated: 2026-12-25 (branch `multi-file-buffer`; **investigation and
planning only — no source code was changed**). Revision 2: adds the git
history of the old realkb-based scanner, the console ROM KSCAN algorithm
extracted from the annotated ROM listing, and a revised proposal that
answers the challenge "roll-your-own debounce must match the ROM's careful
timing".

Goal (user request): "a lot of editor keystrokes are missed and fluent typing
is not possible" — find out how the keyboard scanning/handling can be
optimized, especially the timing. Challenge (rev 2): Stevie once had its own
realkb-based scanner; it was replaced by the console ROM KSCAN because the
roll-your-own version was less stable. Any new design must be **fast enough
for fluent typing and as debounce-stable as the ROM** — so the ROM's timing
has to be understood and reproduced (or beaten) deliberately, not by trial
and error like 2021.

## 1. How the keyboard path works today

Everything runs under Spectra2's TMGR polling loop
(`spectra2/src/modules/timers_tmgr.asm`), interrupts **off** (`limi 0`),
polling the VDP status flag. Per VDP frame (16.7 ms NTSC) exactly one
keyboard pass happens, when the frame flag appears:

1. **Kernel thread** (`timers_kthread.asm`) → **RKSCAN**
   (`keyb_rkscan.asm`) → calls the **console ROM KSCAN (GROM >02B2, entered
   via the >000E vector) exactly once per frame**, mode 0, with
   `>83C6 = >0200` preloaded (see §5 for what that byte does). The ROM
   routine scans the matrix, keeps an edge state in the ISRWS (`>83C7..CA`),
   and latches **one** result: key code in `>8375`, "new key" flag in
   `>837C` (>20). RKSCAN copies the code to WAUX1 and sets ANYKEY (CONFIG/R2
   bit 11). The alternative `keyb_real.asm` (realkb, direct scan) exists but
   is deselected: `equ.rom.build.asm` has `rom0_kscan_on equ 1`.
2. **User hook** — `edkey.keyscan.hook` (`src/modules/edk.key.hook.asm`):
   bank-switch to bank 8 (`rom.farjump`) → `edk.key.repeat` (re-reads the CRU
   matrix for physical modifiers, tracks new-vs-held, paces the two-speed
   autorepeat) → if a key is due: `edkey.key.process` (linear scan of the
   ~128-entry keymap, CRU check for ^SPACE) → action or `edk.fb.char` →
   `fb.insert.char` + `vdp.cursor.tat`. **At most one key per frame**; the
   hook then blocks itself (CONFIG bit 6) until next frame.
3. **Between frames**: timer slots. Slot 0 `task.vdp.panes` (~every 2 ticks)
   → `pane.vdpdump`. **Every printable character sets `fb.dirty` +
   `fb.status.dirty`**, so per keystroke: `fb.vdpdump` copies the **entire
   visible framebuffer** (1920 B at 24×80, up to 4800 B at 60×80) to VRAM
   **byte-by-byte** (`xpym2v` MOVB loop ≈ 1 µs/byte at 3 MHz ≈ 2–5 ms), plus
   `pane.topline`/`pane.botline` re-render both full status lines (~1–3 ms).

## 2. Empirical results (js99er harness, 3080 mode)

Probes typed `THEQUICKBROWNFOXJUMPS` (21 chars) with varying press-hold and
inter-key gap; 1 frame = 16.7 ms. Scratch probes outside the repo
(`/tmp/stevie-kbd-probe*.cjs`).

| Scenario | Landed | Note |
| --- | --- | --- |
| hold=6 / gap=10 (harness `DEFAULTS`) | 21/21 ✓ | what the test suite uses |
| hold=2 / gap=3 (33 ms press, 50 ms gap ≈ 20 ch/s) | 21/21 ✓ | |
| **hold=1 / gap=4 (17 ms tap)** | **18/21 ✗** | drops from the 3rd char |
| **hold=3 / gap=1 (no all-keys-up frame between presses)** | **16/21 ✗** | |
| **Rolling** (next key down before previous released) | **10–17/21 ✗** | irregular drops |
| Single-key latency (press → char on screen) | **4 frames ≈ 67 ms** | |

Drop patterns are irregular, consistent with missed press *edges* rather
than fixed-rate overflow.

## 3. Root causes (ranked)

1. **The ROM KSCAN edge state machine is the gatekeeper, and it has blind
   spots** — both failure modes happen *before* Stevie sees anything; ANYKEY
   simply never gets set:
   - *Short taps*: one matrix sample per frame; a press that does not span
     the sample reliably is not reported (probe: hold=1 drops; the listing
     alone does not fully explain the exact threshold — see §7.1 for the
     white-box trace that settles it).
   - *Rolls*: the ROM keeps **one** saved transition value (`>83C8`). When
     one key's release and the next key's press happen without an
     all-keys-up sample in between, the state machine never sees a clean
     release → the next press produces **no new-key event**. That is exactly
     what fluent typing does — hence "a lot of keystrokes missed".
2. **No key queue; one latch, one key per frame.** `>8375` holds a single
   key; the hook processes ≤1 key/frame. The harness encodes this ceiling:
   `tests/harness/input.cjs` `DEFAULTS = {hold: 6, gap: 10}` — 267 ms per
   key.
3. **Per-keystroke full-screen redraw creates blind windows and latency.**
   ~3–6 ms of byte-wise VRAM traffic between scans; 48/60-row modes worse.
4. Minor: `edk.key.repeat` re-reads the CRU matrix every frame even when
   idle; `rom.farjump` per key event. *(Correction to rev 1: the FCTN-4
   checks in `fh.file.read/write.edb` call the >0020 vector, which is the
   **stateless** QUIT-key scan at >04B2 — it does not disturb the ROM's
   debounce state. No action needed there.)*

## 4. Git history: the realkb era and why it was unstable

Stevie did once run its own scanner, based on `realkb` (Simon Koppelmann's
direct CRU matrix scan, from the book *"TMS9900 assembler auf dem
TI-99/4A"*; the same code Spectra2 still ships as `keyb_real.asm`):

- **Scan side**: Spectra2's kernel thread called `bl @realkb` every frame
  (verified in the pre-refactor listings; removed by `0c747589`). realkb
  reports the **raw** matrix state: no debounce, no release detection, no
  edge detection, **first key only** (no rollover), and it re-sets ANYKEY on
  **every frame a key is held**.
- **Hook side** (`hook.keyscan.asm`, 2020–2021): consumed WAUX1/ANYKEY with
  a `keycode1`/`keycode2` single-key comparison for autorepeat, and used
  **busy-wait delay loops as a stopgap debounce** — the commit history
  records the struggle literally: `e90ff7ed "Prevent double keypress"`
  (2000-iteration ≈ 8 ms loop after every new key),
  `fd8591d0 "Fine tuned keyboard debounce"` (retuned to 250 ≈ 1 ms per new
  key, 2000 per unchanged invocation).
- The January 2022 refactor (`0c747589 "WIP refactoring keyboard scanning"`,
  `272fde0c "proper mode 0 KSCAN instead of mode 5"`, `edb557d3`,
  `35e0cf2e`) removed realkb from the kernel thread and the busy-wait
  loops, and switched to the ROM KSCAN (mode 0; mode 5 was the mixed-case
  joystick-priority variant). Stability improved — the ROM's state machine
  is battle-proven — at the cost of the blind spots measured in §2.

Why the roll-your-own version dropped keys (the lessons to encode):

1. **No verified debounce.** realkb committed to the first raw sample;
   contact bounce (1–5 ms on membrane keys) produced duplicate/ghost keys —
   the busy-wait loops were a rate limiter, not a verifier, and they made
   hook throughput CPU-coupled (~8 ms per invocation during a hold, which
   also dragged TMGR's frame cadence).
2. **First-key-only + single shared key comparison.** Two keys momentarily
   held (every roll) → realkb reported only the first in column order; the
   hook's `keycode1`/`keycode2` compare had the same shared-state blind
   spot the ROM has today. Rolls lost keys.
3. **Two state machines at once.** The pre-refactor build ran realkb in the
   kernel thread *and* the ROM KSCAN in the hook — two independent edge
   machines over the same matrix fighting over WAUX1/ANYKEY/>8375. One
   owner of keyboard state is a hard requirement for the redesign.

## 5. The console ROM KSCAN algorithm (what "carefully timed" actually is)

Source: Heiner Martin, *The Operating System of TI 99/4A internal ROM and
GROM Listing with Commentary* (the annotated listing on oratronik.de),
KSCAN at GROM >02B2, entered via the >000E vector; GPL SCAN at >02AE; the
>0020 vector is the **separate, stateless** QUIT-key scan at >04B2.

Mode 0 (what Stevie uses) flow:

1. Read alpha-lock column; load keyboard mode from `>8374` (0 = full scan;
   1/2 = joystick; 3/4/5 preload `>83C6` with 0/1/2 — a case/debounce
   control byte, see step 5).
2. Scan 5–6 columns (CRU >0024 select via the 74LS156 decoder) × 8 rows
   (CRU >0006 read), invert, mask. **Only the first key found is taken**
   (>0360 "Already a key?" — no rollover). Raw key value = column×8 + row.
3. Edge state machine over **one** saved value `>83C8`:
   - raw == saved → **held key**: status `>837C` = 0; translate; store
     `>8375`; **no delay**.
   - raw != saved → **transition**: `BL @>0498` — a busy-wait of
     **1250 DEC/JNE iterations ≈ 15k cycles ≈ 5 ms at 3 MHz** — then save
     the new state. New key: `>837C` = >20 (the "condition bit"); release:
     `>8375` = 0.
4. Translate through the GROM tables selected by the modifier bits
   (>1700 plain/lowercase, >1730 SHIFT, >1760 FCTN, >1790 CTRL), store ASCII
   to `>8375`; reset the screen-timeout `>83D6`.
5. Case handling: if the ASCII is in 'a'..'z', the **low byte of `>83C6`**
   decides: 0 → force uppercase; ≠0 → consult the alpha-lock CRU bit and
   uppercase only when locked. Stevie's rkscan preloads `>83C6 = >0200`
   (low byte 0 → "upper case only", per the `272fde0c` comments), and
   Stevie's keymap layer builds on that.

**The key insight**: the ROM's "careful timing" is a *single ~5 ms blocking
busy-wait on state transitions* plus edge-only reporting plus first-key-only
scanning. It performs **no multi-sample stability verification** — its
bounce immunity comes from the transition spacing (≥5 ms) and the caller's
scan cadence, not from checking that the contact settled. So "accomplishing
the same" is not only possible, it is achievable in a *strictly stronger*
form: keep the timing constants (as sample-count budgets instead of
busy-waits), and add the three things the ROM lacks — per-key state (fixes
rolls), sample agreement (fixes bounce, verified), and a queue (fixes
bursts).

Cost reference points: one direct matrix sample ≈ 300–400 cycles ≈ 100–130
µs at 3 MHz (6× LDCR/STCR + decode); the old hook's busy-waits were
~1–8 ms **per invocation**; the ROM's transition block is ~5 ms **per
transition, inside the scan call**.

## 6. Revised proposal: a sampled per-key event engine

### 6.0 Validation experiment first (cheap, diagnostic, ~hours)

Before building anything: in Spectra2's kernel thread, call the **existing**
rkscan 2–3× per frame instead of once, and re-run the §2 probes.

- If rolls/taps mostly disappear → sampling rate is the dominant factor;
  the engine's spacing design (§6.1) is validated.
- If not → the ROM's shared-state edge machine is the limiter, and the
  per-key engine (§6.1–6.4) is required.

Caveats — this is a diagnostic, not the fix: every transition still pays
the 5 ms busy-wait inside KSCAN (a roll pair = release+press ≈ 10 ms of
blocking), there is still one latch and one key per frame, and no queue.

### 6.1 The engine (Spectra2; single owner of keyboard state)

1. **Sampler**: direct CRU matrix scan (realkb-style column select + row
   read) at **3–4× per frame** (target spacing 2–6 ms; ~0.5 ms/frame total —
   trivial budget). Scheduled from TMGR's housekeeping path (it already runs
   between frames) or as a frame-flag burst; the requirement is the spacing,
   the exact schedule is an implementation detail.
2. **Per-key debounce**: a 2-bit shift register per matrix position (64
   positions total): a state is *confirmed* only after **N = 2–3 agreeing
   samples** (agreement window ≈ 5–15 ms at the target rate — the ROM's
   5 ms immunity class, but verified instead of spaced). Plus a **per-key
   minimum transition spacing of 4–6 ms**, reproduced as a sample-count
   budget — the ROM's >0498 constant without the busy-wait.
3. **Per-key edge events**: a confirmed down-edge pushes
   `{translated code, modifier snapshot (SHIFT/FCTN/CTRL/ALPHA), raw matrix
   position}` onto a **4–8 entry ring queue**; a confirmed up-edge clears
   that key's held state (modifiers, repeat arming). Per-key registers make
   **rolls work by construction**: key B's down-edge confirms independently
   of key A's state — the ROM's single `>83C8` value is exactly the roll
   blind spot.
4. **Translation**: reuse the ROM's GROM tables (>1700–>17C0) through the
   same GROM window, or realkb's embedded equivalents. Must reproduce the
   current mode-0 + `>83C6 = >0200` behaviour **exactly** (including the
   upper-case-only/alpha-lock case handling Stevie's keymap layer builds
   on) — the editing/shortcuts/picker tests are the acceptance gate.
5. **Compatibility surface**: `>8375` = latest event code, `>837C` = >20 on
   new events, ANYKEY = queue-non-empty — existing Stevie consumers keep
   working; add a queue-drain API for the hook. The stateless >04B2 QUIT
   scan stays for FCTN-4 (unchanged).
6. **Coexistence**: the ROM KSCAN path stays behind the build flag —
   extend `rom0_kscan_on`: 0 = realkb raw (the 2021 behaviour, kept only as
   a reference), 1 = ROM KSCAN (current), 2 = engine. During TI BASIC
   sessions the console ROM's own KSCAN/ISR path remains authoritative; the
   engine stays dormant there (its CRU reads are harmless anyway).

### 6.2 Hook side (Stevie)

- `edkey.keyscan.hook` drains up to **N = 2–3 events per frame** (key
  processing ≈ 1–2 ms each) instead of one key.
- `edk.key.repeat` consumes queue events (press/release) instead of polling
  `>8375`/ANYKEY — retiring the ">83c7 reset" workaround in its header
  comment; the repeat-arming logic (`kb.repeat.allow`/`.class`) is unchanged.

### 6.3 Why each measured failure goes away

| Probe failure | Today's cause | Engine fix |
| --- | --- | --- |
| hold=1 tap drops | one sample/frame + ROM edge state | 3–4 samples/frame: a 1-frame press = 3–4 samples → N=2 agreement confirms within the frame |
| gap=1 / roll drops | ROM's shared `>83C8` edge machine misses transitions with no all-up sample | per-key registers: B's down-edge confirms independently of A |
| bursts beyond ~45 keys/s | one latch + one key/frame | ring queue + 2–3 keys drained per frame |
| 67 ms latency | debounce + pane-update cadence | sub-frame confirmation; with dirty-row redraw (§ below) ≤2–3 frames |
| bounce duplicates (the 2021 disease) | raw realkb, no verification | N-sample agreement + per-key spacing guard |

### 6.4 Redraw side (unchanged from rev 1, still needed)

Dirty-row-only `fb.vdpdump` (1–2 rows = 80–160 B instead of 1920–4800 B),
cursor-only moves via TAT/putat, status-line field updates instead of full
`pane.topline`/`pane.botline` re-renders. Shrinks the no-scan blind window
from ~3–6 ms to <1 ms and cuts latency. Independent of the scan engine;
can land first or in parallel.

> Cross-reference (2026-12-28, branch `gutter-aware-dump`): the §3-item-3
> per-keystroke full-screen redraw now ALSO covers the line-number-gutter-
> visible case — `fb.vdpdump` stages the gutter/ruler state to bank 6 and
> `fb.dumpdirty` composites each flagged row like `fb.linenum.dump`, so a
> keystroke dumps only flagged rows (~80 B + gutter bytes each) instead of
> the full frame; see `WIP-dirtyrow-redraw.md` §9.

### 6.5 The ring buffer is the keystone — ship it with the engine, not later

Design question raised 2026-12-25: should the keypress ring buffer be an
extra measure, or deferred until after the other measures land, with the
engine only "prepared" for it? Decision: **ship it with the engine**.
The other measures fix *detection* (rolls, taps, bounce); the queue fixes
*delivery* — detection-only still sheds bursts at the single `>8375`-style
latch (two keys confirmed in one frame window collide; at >30 keys/s with
per-key processing + redraw, events pile up across frames and a depth-1
latch drops the excess). It also decouples producer from consumer — the
sampler keeps sampling while the hook processes, which is the actual
cure for the 2021 busy-wait coupling and today's 4-frame latency. Cost is
trivial (4–8 entries × 4 B, ~25 instructions), and deferring would mean
rewriting the hook's event-consumption path twice (once against a latch
interface, once against the queue) — two hardware bring-up cycles on the
riskiest code. Calibration also needs burst scenarios, which a depth-1
latch cannot pass regardless of debounce quality.

What *is* deferred: the consumer-side sophistication. The engine ships
with a simple drain (hook pops ≤N events/frame into the existing
`edkey.key.process`); the repeat-state-machine rework (press/release
events replacing the `>8375`/ANYKEY polling and its `>83c7` workaround)
follows behind the same stable queue interface. During bring-up,
`>8375`/`>837C`/ANYKEY mirror the queue head so unmodified Stevie paths
run against the new engine; the build flag keeps it revertible.

Design points settled now (cheap to decide, expensive to retrofit):

- Entry format: 4 B — code word + modifier snapshot (SHIFT/FCTN/CTRL/ALPHA)
  + raw matrix position.
- **Down-edges only** in the queue; releases update per-key held-state
  (modifier snapshots, repeat cancel) instead of queueing events.
- Overflow: drop-newest + sticky counter; human input cannot fill 8
  entries within a frame, so overflow is a bug indicator — peek-able for
  the harness.
- Context invalidation: flush queue + held-state on pane/dialog focus
  change, mirroring `edkey.key.repeat`'s existing cancel rules — stale
  events must not land in a dialog that opened after they were queued
  (the bug class `probe-hold-fast.cjs` targets).
- ANYKEY = queue-non-empty for existing consumers, but "consume" becomes
  an API call that drops the pending event atomically with the flag
  (`fm.resume`'s space-bar-hold skip depends on it).

## 7. Debounce calibration plan — "accomplish the same", rigorously

1. **White-box trace the current ROM path** (harness-only, no source):
   peek `>83C6..CA`, `>8375`, `>837C` per frame while typing the probe
   strings; reproduce the hold=1/gap=1 drops deterministically and pinpoint
   exactly which ROM state transition is missed. The listing alone does not
   fully explain the hold=1 threshold (possible emulator frame-phase
   artifact vs. real hardware) — the trace settles it, and the trace becomes
   the reference behaviour the engine must match.
2. **Bounce injection** (harness-only): extend the test harness to toggle
   matrix cells mid-frame (needs sub-frame stepping — check
   `tests/harness/machine.cjs` / the js99er wasm API; extend test-only if
   needed) to simulate 1/3/5 ms contact bounce.
3. **A/B matrix**: N ∈ {2,3} × rate ∈ {2,3,4}/frame × hold ∈ {1,2,3,6} ×
   gap ∈ {1,2,3,10} × roll overlap ∈ {0,1} × bounce ∈ {none,1,3,5 ms}.
   Pick the smallest config with zero drops and margin. Acceptance targets:
   - zero drops across the whole matrix;
   - latency ≤ 2–3 frames (press → on screen);
   - no phantom repeats: hold a key 100 frames → exactly 1 press + the
     expected autorepeat count, nothing else;
   - no double keystrokes under bounce injection at all bounce widths.
4. **Real-hardware soak** on the Spectra2 board: run the same probe strings
   and the §2 scenarios on real hardware; compare against the emulator
   baseline. The emulator's frame phase ≠ hardware phase — hardware is the
   final arbiter of "stable". (The existing `probe-hold-fast.cjs` pattern
   extends naturally.)

## 8. What not to do (lessons encoded)

- **Raw realkb without verification** → the 2021 experience: double
  keystrokes, roll losses, busy-wait rate coupling.
- **Two scan state machines at once** → the pre-2022 realkb+ROM-KSCAN
  conflict. Exactly one owner of keyboard state.
- **Busy-wait "bounce delays" in the hook** → CPU-coupled rate, dragged
  frame cadence. Spacing belongs in sample-count budgets, not delay loops.
- **Replacing one shared edge state with another** → the roll blind spot
  comes back. Per-key state is the structural fix.

## 9. Expected outcome

| Metric | Today | After |
| --- | --- | --- |
| Drops on rolls / fast bursts | heavy (10–17/21 chars) | eliminated (per-key edges + queue) |
| Drops on short taps (<33 ms) | yes | eliminated (N-sample agreement at 3–4 samples/frame) |
| Double keystrokes on bounce | (2021 disease; ROM-era: rare) | eliminated (verified debounce + spacing guard) |
| Burst throughput | ~30–45 keys/s with random loss | ≥60 keys/s (queue + multi-key drain) |
| Key latency | ~67 ms (4 frames) | ~33 ms (2 frames) |
| Per-key VRAM traffic | 1920–4800 B + status lines | ~80–320 B (dirty rows only) |

## 10. Sequencing

1. §7.1 white-box trace + §7.2 bounce injection (harness-only) — pins the
   reference behaviour and builds the acceptance net.
2. §6.4 dirty-row redraw (Stevie-only, independent) — latency + blind
   window.
3. §6.0 validation experiment (Spectra2, tiny) — confirms the sampling-rate
   hypothesis before the rewrite.
4. §6.1–6.2 engine behind `rom0_kscan_on = 2` + hook drain — the fix, with
   the ROM path as fallback.
5. §7.3 A/B calibration, then §7.4 hardware soak — sign-off.

## 11. Implementation split and branch strategy

Verified 2026-12-25 against the repos:

- The keyboard modules (`edk.key.repeat.asm`, `edk.key.hook.asm`,
  `edkey.key.process.asm`) are **identical on `master` and
  `multi-file-buffer`**; the multi-file commits in that path range only
  touched `tests/harness/disk.cjs`/`stevie.cjs`. Auto-repeat (`bd79f7f7`)
  and the test harness (`d6d0cedc`) are both on `master`.
- Spectra2 is a **separate repo** on a clean `master`; Stevie's build
  includes `../../spectra2/src/{equates,modules}` by relative path — no
  submodule, no pin. Stevie builds against whatever the sibling checkout
  holds.

Work split:

| Workstream | Repo | Size | Notes |
| --- | --- | --- | --- |
| Scan engine (§6.1) | Spectra2 | ~400–700 lines new asm | Sampler, per-key registers, debounce, edges, ring queue, translation, shim, scheduling; the timing-critical part; hardware soak needed |
| Consumer rewire (§6.2) | Stevie | ~100–250 lines changed | Hook drain + `edk.key.repeat` rework + atomic ANYKEY consume; smallest but most regression-sensitive |
| Dirty-row redraw (§6.4) | Stevie | ~100–300 lines | `fb.*`/`pane.*` only, independent of the engine; improves latency even on the old scan |
| Harness calibration (§7) | Stevie/tests | test-only JS | Bounce injection, fast-typing cases, white-box traces |

Branch strategy:

1. **Spectra2**: new branch off Spectra2 `master` (e.g.
   `kbd-sample-engine`). Keep `rom0_kscan_on` default 1 there until the
   engine is proven — the engine lands independently, and Stevie stays
   buildable against plain Spectra2 master via the shim.
2. **Stevie**: new branch off **`master`, not `multi-file-buffer`** — the
   keyboard work needs none of the 76 multi-file commits (identical
   keyboard code on both branches), and multi-file-buffer is a moving base
   owned by another agent session (`01a2ac3d`, same parent dir). Merge-time
   overlap is tiny: `equ.asm` (different struct regions) and possibly
   `tests/harness/{disk,stevie}.cjs`.
3. **Local dev**: Stevie `kbd-*` + Spectra2 `kbd-sample-engine` checked out
   side by side; the include paths make that work, `rom0_kscan_on=2` is the
   one-line switch.
4. The redraw project can be a separate branch off master or sequenced on
   the same Stevie branch — independent either way.

If multi-file-buffer lands first, rebasing the keyboard branch onto it
means small conflicts in `equ.asm` and the two harness files.

## 12. Implementation status and the resident-region size wall (2026-12-25)

Spectra2 side is implemented on branch `kbd-sample-engine`
(commit `f9b56bd`): `keyb_engine.asm` (sampled per-key scan, 3-generation
debounce, per-key edges, 3-entry ring queue, ROM-compatible delivery
shim, `rkscan` alias for `fm.resume`), three-way dispatch in `runlib.asm`
/ `timers_kthread.asm` (`rom0_kscan_on`: 2=engine, 1=ROM KSCAN, 0=realkb;
flat conditionals — xas99pi mishandles nested `.ifeq`/`.else`). The engine
assembles cleanly; the baseline path (on=1) still builds.

**The engine cannot live in the resident region — two walls, measured:**

| Constraint | Limit | Baseline usage | Engine (740 B) |
| --- | --- | --- | --- |
| Bank 0 ROM for `reloc.resident` (starts >60E2, image ends >8000) | 7966 B | 7866 B (**100 B spare**) | **640 B over** — the tail past >8000 is not even in the bank image; the 8K boot copy reads garbage → crash to title screen |
| RAM region >2000->4000 (guard `.ifge $,>4000`, boot copy `li r2,512` = 8K hardcoded) | 8192 B | 7866 B (326 B spare) | 414 B over |

The ROM wall is physical (8K bank) and binding: raising the RAM guard
alone does not help. Spectra2-only trims (drop the queue ~-100 B, GROM
console tables ~-160 B net, code golf ~-80 B) reach ~400 B — still over,
with zero margin and added risk. Conclusion: **the engine must move out
of the resident region.**

**Viable architecture (needs Stevie-side changes — gated):** engine body
in **bank 9** (8000 B free per the headroom report), called from the
kernel thread through a small resident farjump stub — exactly the pattern
Stevie's own keyboard hook already uses every frame for bank 8
(`rom.farjump`). Pieces:

1. `stevie_b9.asm`: `copy "keyb_engine.asm"` + a vector slot in
   `rom.vectors.bank9.asm` for the entry.
2. A resident stub (~15-30 B, fits the 100 B ROM headroom): the `kbscan`
   entry kthread calls; farjumps to bank 9 and returns (farjump stack
   restores the source bank — proven by the hook's per-frame use).
3. `fm.resume`'s `bl @rkscan` needs the same stub treatment (the alias
   cannot point at bank 9 code directly — bank 9 is not guaranteed
   mapped when `fm.resume` runs).
4. `rom0_kscan_on=2` dispatch in `timers_kthread.asm` stays as committed;
   the engine's state (scratchpad >8342->836D) and shim are location-
   independent (absolute addresses), so the body relocation is a
   placement change, not a redesign.

Alternative (rejected): splitting the boot copy across two banks at
boot time — more delicate boot-stub surgery for the same result.

**Test-harness note:** the committed harness probes
`js99er/src/app/emulator/classes/ti994a.ts`, but js99er was updated
today (merge of PR #123; `cf74d05 "Rename folder"` removed `classes/`),
so the harness no longer boots any machine. Sandbox testing used a
pre-rename js99er checkout (`/tmp/js99er-old` @ `ef99d3b`, node_modules
symlinked). Whoever adapts the harness to the new js99er layout should
re-point `config.cjs`'s probe (and `machine.cjs` imports if the rename
moved modules the harness loads).

**Sandbox:** `/tmp/kbd-sandbox/` holds stevie+spectra2 working copies
with a raised guard/copy-length used only for measurement; the real
stevie repo was not modified (build artifacts included). The engine
image built there crashes at boot for the ROM-wall reason above —
functional verification is blocked until the bank-9 placement lands.

## 13. Bank-9 placement landed — kbd-bank9 branch (2026-12-25)

Spectra2 moved on after §12: `c7fffe1` dropped the engine copy and the
`rkscan` alias from runlib ("leave resident placement to consumer"), and
`576eb40` fixed four boot-blocking engine bugs and got it running
end-to-end on the js99er harness (with the sandbox's raised guards —
emulator-only; the physical walls stand).

The placement itself landed on stevie branch **`kbd-bank9`** (off
`master` per §11, commit `9143f81f`; worktree at `/tmp/kbd-work/stevie`
— the build scripts require the `<parent>/stevie` + `<parent>/spectra2`
layout, hence the /tmp worktree instead of a repo sibling):

1. `stevie_b9.asm`: `copy "keyb_engine.asm"` into bank 9 (ends >6398,
   7152 B spare); bank 9 vector slot 1 = `kbe.scan` (registry + generated
   `rom.vectors.bank9.asm`).
2. `ram.resident.asm`: two resident tail-farjump stubs (16 B total):
   `kbscan` for the kernel thread (source bank 1 — the bank mapped while
   kthread runs) and `rkscan` for `fm.resume` (**source bank 2** —
   fm.resume is bank 2 code via the bank 1 stub; the farjump must restore
   the caller's mapped bank and the TMS9900 cannot query it, so one stub
   per caller context. The bring-up never exercised this path: RESUME is
   off by default, so fm.resume's `bl @rkscan` is skipped).
3. `equ.rom.build.asm`: `rom0_kscan_on = 2`.

Verification (js99er harness, `JS99ER_HOME=/tmp/js99er-old`, 3080):
build clean, both resident guards pass; boot/editing/fileio and
navigation/shortcuts/replace/hscroll/blocks/linenum pass/fail sets
**identical to the `rom0_kscan_on=1` baseline** on the same tree — the
pre-existing environmental failures (DSK1 I/O times out; some editing
cases fail on master too) are unchanged. Boot/typing/ENTER/delete pass
through the engine, i.e. every keystroke took the new farjump path.
Not covered end-to-end: fm.resume → rkscan (disk-dependent resume tests
are broken environment-wide); verified structurally only.

Still open: §7 calibration (bounce injection, A/B matrix, **real-hardware
soak** — the emulator cannot see the physical walls the placement works
around), §6.2 multi-key drain, §6.4 dirty-row redraw, and the harness
adaptation to the new js99er layout (§12 note above).

## 14. §7.1/§7.2 acceptance net landed — branch `kbd-acceptance-net` (2026-12-27)

Step 1 of the §10 sequencing, harness-only (zero src/ROM/build changes),
based on `origin/dev` @ ecf94207 so the net pins SHIPPED behaviour
(rom0_kscan_on=1). Deliverables:

* **`tests/cases/kbd-timing.test.cjs`** (8 cases, green on all four modes):
  workspace idle-signature guard (>8375=>ff, >837C<0x20, >83C6=>02 preload,
  edge words released); single-key white-box lifecycle (latch → flag → ISRWS
  transition values → clean-release reset, exactly one event per hold);
  healthy-cadence 1-event-per-char; the three documented failure scenarios
  with **per-mode pinned landed text** (DROP_REFERENCES: 2480 tap 14/21 fast
  17/21 · 3080 tap 18/21 fast 16/21 · 4880 tap 10/21 fast 12/21 · 6080 tap
  11/21 fast 11/21 — heavier modes drop more; determinism verified by
  repeated runs); rolling class invariant; latency ≤6 frames (measured 4 on
  3080, matching §2). Under an engine build the drop pins are EXPECTED TO
  FAIL — invert them to the full string; that inversion is the §7.3 zero-drop
  acceptance signal, and this file keeps the falsification history.
* **`tests/harness/bounce.cjs`** — frame-granular injection primitives
  (cellsFor/glitch/bouncedPress/rollTraced) plus the §7.2 resolution-limit
  findings: the shipped path samples once per frame, so sub-frame bounce is
  unobservable by construction tonight; raw `console.cpu.run()` slicing
  WITHOUT the frame machinery starves the machine completely (measured: zero
  keyboard events, blank screen) — do not shortcut it that way. Two viable
  sub-frame routes are documented in the file header for the engine era:
  (1) replicate `TI994A.frame()`'s scanline loop harness-side using
  `TMS9900.CYCLES_PER_FRAME/CYCLES_PER_SCANLINE` + `vdp.drawScanline*`
  (~30 lines of js99er-internals coupling); (2) CPU_MEMORY_READ breakpoint
  at RKSCAN's CRU-read instruction via `console.cpu.breakpoints`, toggling
  cells exactly at the sampling instant. Measured constant: ≈50062 cycles
  per frame ⇒ ~3000 cycles/ms at 3 MHz.
* **`tests/probe-kbd-trace.cjs`** — the §7.1 trace dumper (scenarios
  defaults/tap/fast/roll/life, TRACE_VERBOSE=1 for every-frame dumps): the
  reference-behaviour tables any future engine comparison should reproduce.

Sampling caveat discovered the hard way and encoded in the case comments:
the new-key flag stands from its KSCAN frame until the next frame's pre-scan
reset, so end-of-frame samples can attribute a pulse to the neighbouring
character's window under tight timing — the cases therefore pin LANDED TEXT,
not per-character pulse attribution.
