---
name: embedded-loop
description: Closed-loop firmware development and on-target debugging for work where you own the firmware source, can build and flash it yourself, and operate one board through one probe. Use when bringing up a board, chasing a bug that only appears on hardware, validating a peripheral or a measurement chain, or when a question about the physical world ("is it actually working?") needs to become a measurement instead of a guess.
---

# Embedded loop

You are the author of this firmware, and the only operator: one board, one probe. That is
the whole advantage: you know what the pins should do because you wrote the code that
configures them, and you can change the firmware instead of working around it.

The loop is: **intake → gate → intent → observability → identify → ladder → experiment →
close**. Triage is entered when a rung fails, not run on every turn. It is a loop, not a
checklist. Most turns never reach `flash`.

## How to read this

Three kinds of content, not equally negotiable:

- **Facts** about how hardware behaves. Cheap to read, expensive to rediscover.
- **Invariants and prohibitions.** Conditions that must hold whatever you do. Do not
  negotiate these.
- **Procedures.** Sequences that are convenient, not sacred. **If you can name the invariant
  a step protects, you may merge, reorder or skip it. You may not skip the invariant.**

Marked MUST / SHOULD where it matters. Unmarked guidance is a sensible default. An
enumerated table is incomplete by construction; when the situation and the table disagree,
reason from the hardware, then say which rule or fact you used.

**Load by symptom, not front to back:**

| You are about to... | Read |
|---|---|
| ask about the toolchain, probe, ports or documents | `references/intake.md` |
| decide whether a probe problem is host or target | `references/transport.md` |
| reset, or read CPU and fault state | `references/reset.md`, `references/cpu-state.md` |
| compare a register with the code or the manual | `references/spec.md`, `references/pin-provenance.md` |
| borrow a peripheral for one measurement | `references/borrow.md` |
| bind a measurement to an image, or record a verdict | `references/git-protocol.md` |
| see a complete field session | `examples/f103-jlink-openocd/` |
| test the envelope without hardware | `evals/` |

The examples are evidence and a pattern, not an interface. The body is yours to write.

## Scope

One board, one probe, one operator, firmware you can rebuild. The tested path is Cortex-M3
(STM32F103C8T6) through a J-Link and OpenOCD. The invariants are platform-neutral; the
register facts and the recovery steps are not. Say which part and debug interface you are
on before quoting one. Does not apply to a binary you cannot rebuild, a target with no
probe, multiple boards or probes in one session, or a bench you cannot measure.

## Intake: ask before you verify

Do not start by trying things. The toolchain, probe, ports and documents are environment
facts that are not in the repository. Detect what you can, propose an answer for every item,
and let the human correct you. Turn the answers into the scripts that will use them; do not
write a toolchain document. Only when every item has an answer do you run the gate. Never
infer a toolchain by trial and error: a failed build tells you almost nothing, and each
guess costs a session's worth of context.

Details and the checklist: `references/intake.md`.

## The gate

**MUST**: do not start until all six hold. Verify them, do not assume them.

| # | Requirement | How to verify | If it fails |
|---|---|---|---|
| 1 | **Build from a clean tree, from the command line** | delete the build dir, run the exact command recorded in intake, confirm the artifact timestamp is new | stop; report the missing toolchain or the GUI-only step |
| 2 | **Flash without a human** | run the flash command recorded in intake, read back the programmed image or a known register, then re-attach and read DPIDR | stop; do not fall back to "ask the user to click download" and then keep debugging |
| 3 | **Read the target** | halt, read one register, resume | stop; without readback every observation is a guess |
| 4 | **Version control is present and clean** | `git status --porcelain` is empty, or the dirt is the declared experiment | stop and initialise a repo with one baseline commit |
| 5 | **Reset works through the probe** | issue a reset, halt at the reset handler (the reset vector's target), read the vector table and one register | stop; without reset you cannot separate state from code |
| 6 | **The specification is at hand** | you can open the reference manual for this exact part and silicon revision and quote a section number | stop register-level work; restrict yourself to whole-system observations and say what document you need |

If the gate fails, say exactly which item failed and what you need. A degraded loop that
still pretends to observe is worse than no loop.

Gate proof is once per session, per image: items 1–3 and 5 cost one build, one flash and one
reset to establish, and do not need repeating for every measurement. The cost ladder below
applies to the loop after the gate, not to the gate itself.

Flash and reset are different operations. A `program ... reset` that fails at the reset step
is not a failed flash; `verify` already passed. Re-attach, read DPIDR, and only then decide
whether the target is dead. A firmware that disables its own debug port (SWJ_CFG on STM32F1,
option bytes, low-power debug) produces the same symptom as a broken probe.

Every gate item is verified **against the probe serial recorded at intake**. If a different
device answers — or the same device on a different bus path — the gate has failed before you
start. Extra channels (UART, logic analyser, bench instrument) are optional: they raise
bandwidth, they never gate the loop.

## Cost ladder

Every intervention has a price, and the price is paid in physical state. Work at the
cheapest rung that can answer the question.

| Operation | Cost | Destroys |
|---|---|---|
| sample CPU state (PC, active exception) | ~0, one brief halt | nothing directly; the control loop freezes and a watchdog may fire |
| read a register | usually ~0 | **usually** nothing — see below |
| borrow a peripheral (read-modify-restore) | milliseconds | a pin's drive, briefly |
| **reset** | 10–100 ms | firmware state and the control loop; the thermal or charge state too, if the loop was holding it |
| build and flash | seconds to minutes | everything, including the thermal soak and the image identity |

**A read is not automatically non-destructive.** Reading can consume hardware state:
read-to-clear flags, FIFO pops, data registers that acknowledge a conversion, interfaces
where a read advances a state machine. A clock-gated peripheral can read as 0 rather than
fault. Before treating a read as free, answer: *does this register have read side effects,
and does the CPU own it right now?* If you cannot answer, read the manual first. A read that
silently consumed a flag has already destroyed the evidence you were about to collect.

The loop's job is to **minimise flashes**, not to minimise thinking. Before every flash,
ask: can I read it? can I borrow it? can I reset it? A reset re-runs the whole init and
often answers the question at a fraction of the cost — but never before you captured the
state it destroys. See `references/reset.md`.

## Stages

### 1. Intent
State what the firmware should do at the point you are about to test: which pin, mode, rate,
expected value. One sentence per claim, with the file and line. If you cannot cite the line,
read the code. Exit: every planned measurement has an expected value.

### 2. Observability
Decide how each claim will be checked, cheapest first: sample PC and the active exception
(no mutation); read a register; read live state the firmware exposes; add a permanent
diagnostic worth keeping; temporary instrumentation as last resort, removed by one commit.
If a claim is only checkable by code you will delete tomorrow, the firmware is missing a
diagnostic surface. Exit: every claim has a channel, and none is "the user looks at it".

### 3. Flash, reset, identify
Flash, then prove what is running before you trust any measurement: the image embeds a
build identity (commit and dirty flag; build time is diagnostic, not identity); reset,
halt; read the identity back; compare with the tree. If it differs, stop — you are
measuring something else. The commit is the record; a measurement without a commit is not
data. If the reset step fails after a verified flash, stop and recover: a probe that cannot
re-attach is a transport failure, not a measurement.

### 4. Checkpoint ladder
Never debug a system as a whole. Establish rungs in dependency order, each with a
falsifiable expected/actual pair:

```
power and rails → clock → reset released → core alive → console out
  → bus 1 → device A → device B → data path end to end → timing budget
```

**The expected value comes from the specification, not from the code.** If the expectation
is derived from the same library that produced the bug, the ladder confirms the bug instead
of finding it. Three columns: expected (manual section), as written by the library (the
call), actual (probe readback). Any disagreement between two columns is the finding. Start
at the lowest rung not yet proven; do not jump to the interesting one.

### 5. Hypothesis experiment
Before forming hypotheses, look for the datum that does not fit. A number your model of the
circuit cannot explain is a finding, not noise; name it and keep it. Then write 2–4 ranked
hypotheses with falsifiable predictions, pick the cheapest test that separates the top two,
change **one** variable, measure, and record the verdict: confirmed / refuted /
inconclusive. Choose the cheapest rung that separates them; a reset answers a different
question than a read and destroys the CPU state, so sample that first. Runtime register
changes are allowed when they answer faster than a flash, but the whole transaction must
fit in one command and restore on every path — see `references/borrow.md`.

### 6. Triage order
Eliminate in this order; do not start at the target when the link to it is unproven.

| Level | Layer | Owner |
|---|---|---|
| 0 | Transport — host sees the probe, serial matches intake | human decision; you detect and localise |
| 1 | Physical — connected, powered, seated, IDCODE, target voltage | human decision; you detect and localise |
| 2 | Electrical — rails, reference, latch-up, damaged input | human decision; you detect and localise |
| 3 | Configuration — clock, mode, alternate function, timing, readback vs manual | you |
| 4 | Library — vendor code vs manual, init order, missing waits | you |
| 5 | Application — logic, ordering, concurrency, buffer ownership | you |
| 6 | Specification — wrong part or revision, errata | you |

Levels 1–3 are checked against the target, not the source; a significant share of "firmware
bugs" on a new board are levels 1–2 and invisible in code. Level 4 exists because vendor
libraries do contain defects; they are rare, which is why they are expensive. See
`references/spec.md`.

Execution can be delegated; the decision cannot. Three modes: not authorised; per-action;
session (ask again after compaction). Authorisation lives in conversation, not on disk — a
stored permission is a permission nobody audits. Under delegation, state the command, run
the smallest action that fixes the layer, verify afterwards (serial, IDCODE, target
voltage), and record the action and outcome. If verification fails, hand it back; do not try
a second variant. **Nowhere is degradation allowed**: a wrong probe, unknown serial or
guessed port produces measurements of a different system.

### 7. Close
Remove temporary instrumentation or promote it; re-run the rungs the change could have
disturbed; record the acceptance number, not "works"; commit with the confirmed hypothesis
in the message; tag only if the commit carries measurements that justify it. Exit: clean
tree, builds, measurement recorded, hypothesis named in history.

## Borrowing the target
While it runs, the target's peripherals are instruments you can borrow for one measurement
and give back: a pin is a level detector, an ADC a voltmeter, a timer a frequency counter, a
bus master a prober, a DAC a stimulus source. No flash, and it works on a hung or faulted
target while the clock and debug domain are alive. It is also the most dangerous channel: a
register write can remove the drive from a pin holding a power stage. Every borrow is a
transaction bounded by one command, restored on every path, printing
before / observed / after. See `references/borrow.md`; a worked body is in
`examples/f103-jlink-openocd/`.

## Where the CPU is
Before any hypothesis, sample PC and the active exception number. One brief halt, works on
a wedged target, gives the instantaneous state — not whether it is stuck. Repeated samples
are the only profiler you have without instrumenting the firmware. See
`references/cpu-state.md`.

## Reading the target: intent versus actual
When a measurement disagrees, compare four things in order: the manual (what the register
must contain), the pin definition the drivers use, the init code, and the register read
back. The manual is first because it does not inherit the code's bug; it is not infallible,
and the errata are part of it. Items 2–3 are intent, item 4 is reality. Never resolve a
disagreement by consulting the project's scaffolding or generator input. See
`references/spec.md` and `references/pin-provenance.md`.

## Storage
Prefer stores that surface themselves over stores someone has to maintain.

| Tier | Examples | Cost | Holds |
|---|---|---|---|
| surfaces itself | `git log`, build output, probe output, a failing command | free | code, measurements, what was tried |
| readable on demand | a past commit | cheap, needs a pointer | the reasoning behind a decision |
| must be maintained | markdown, state files | expensive, rots | only what nothing else can hold |

Rules that follow:

- **Executable beats documented.** Build, flash, probe serial and port live in the scripts
  that use them; running the script is the verification. Do not create a toolchain
  description file.
- **A pointer must resolve inside the repository.** A commit travels; a transcript does not.
  Use the transcript as scratch, never as the repository's memory.
- **Negative results go in the commit.** The eliminated hypotheses cost more than the one
  that survived. Write `Refuted:`; the example hook is in `examples/commit-msg/`.
- **Recovery needs no journal.** The intended value is the value the init code writes. Read
  it, compare, rewrite.
- **Authorisation is session-scoped.** Ask at the start; do not store it.
- **Bench state is context.** If wiring, supply or temperature matter to an acceptance
  number, put that number in the commit.

The one file worth keeping: `bench/findings.md`, append-only, one line per entry, created on
the first finding. It holds what git and code cannot: a physical fact about the assembly,
and a refuted hypothesis that left no commit. Both can invalidate earlier measurements.
Pin functions and configuration are read from the source; do not create a hand-maintained
board description. Protocol: `references/git-protocol.md`.

## Stop conditions
Stop and report when: three consecutive fixes changed no observation; two consecutive
experiments produced no new information; a reset did not change the symptom and you have no
specification to check; the tree is dirty in a way the commit does not declare; a register
you modified is not back at the init value; the action exceeds the safety envelope; or you
are about to change a level-3 stimulus without a human. Repeating the same class of fix a
fourth time is not persistence; it is a wrong diagnosis.

## Prohibitions
All MUST. Each is a way of producing a plausible but wrong result.

- Do not discover the toolchain by trial and error. Ask, then put the answer in the script.
- Do not start on an intake item you filled in yourself without confirmation.
- Do not work register-level without the specification for this exact part and revision.
- Do not treat a vendor library call as the specification. Read what the manual requires,
  then what the library does, then the silicon.
- Do not skip the errata sheet.
- Do not regenerate the project from its scaffolding generator.
- Do not create a board model document, pin table or configuration mirror. Derive on demand.
- Do not hand-edit generated directories; application changes go in the application
  directory.
- Do not rewrite measured history; undo with revert.
- Do not trust a measurement without proving the running image is the one you built.
- Do not declare a fix from source inspection alone when the gate allows a measurement.
- Do not declare a fix without a reset, when a reset is available and cheap. After a fix
  there is no fault state left to capture; the reset is the test. A symptom that disappears
  only after reset was never fixed.
- Do not flash an image whose ELF you are not keeping.
- Do not flash an image that changes the debug pin configuration, disables the debug port,
  or enters a low-power debug state without a proven recovery path: boot-mode pin,
  connect-under-reset, or mass erase from the loader.
- Do not leave the target in a debugger-modified state; verify by readback.

## Human handshake
Some steps need hands: reseat a connector, move a probe, ground a pin, power the bus. Ask as
a blocking instruction, not a question:

```
ACTION: connect PA12 to GND
EXPECT: readback of IDR bit12 becomes 0
REPLY: ok | <what you actually did>
TIMEOUT: stop and ask, never assume it was done
```

Do not proceed on silence. A stand-in for a physical action is never acceptable. Physical
actions and host actions differ in one way: a host action can be delegated by explicit
authorisation; a physical one cannot. See `references/transport.md`.

## Worked field session
`examples/f103-jlink-openocd/` has a complete session: the gate, the identity, a
seven-register ADC borrow with a deliberately failing body, and the SWD recovery needed when
a generated `NOJTAG` write disabled the debug port. Use it as a pattern, not an interface.
