---
name: embedded-loop
description: Closed-loop firmware development and on-target debugging for work where you own the firmware source, can build and flash it yourself, and operate one board through one probe. Use when bringing up a board, chasing a bug that only appears on hardware, validating a peripheral or a measurement chain, or when a question about the physical world ("is it actually working?") needs to become a measurement instead of a guess.
---

# Embedded loop

You are the author of this firmware, and the only operator: one board, one probe. That
is the whole advantage: you know what the pins should do because you wrote the code that
configures them, and you can change the firmware instead of working around it.

The loop is: **intake → gate → intent → observability → identify → ladder → experiment
→ close**. Triage is entered when a rung fails, not run on every turn. It is a loop,
not a checklist. Most turns never reach `flash`.

## How to read this

Three kinds of content, not equally negotiable:

- **Facts** about how hardware behaves. Cheap to read, expensive to rediscover, often not
  obvious. Use them.
- **Invariants and prohibitions.** Conditions that must hold whatever you do. Do not
  negotiate these.
- **Procedures.** Sequences that are convenient, not sacred. **If you can name the invariant
  a step protects, you may merge, reorder or skip it. You may not skip the invariant.**

Marked MUST / SHOULD where it matters. Unmarked guidance is a sensible default, not a rule.

The reference files are mostly facts and judgement. They are there to widen what you
notice, not to be executed line by line — an enumerated table is incomplete by
construction, and your situation will probably not be in it. When the situation and the
table disagree, reason from the hardware, then say which rule or fact you used.

## Intake: ask before you verify

Do not start by trying things. The toolchain, the probe, the ports and the documents are
environment facts that are not in the repository, so they cannot be discovered by reading
code — they have to be asked for.

1. **Detect what can be detected.** Look for a build preset, a compiler on `PATH`, a
   connected probe, serial devices. Detection is cheap and it makes the questions concrete.
2. **Propose an answer for every item**, never a blank questionnaire. "I found
   `CMakePresets.json` with a `Release` preset and the bundled toolchain at
   `~/.local/share/stm32cube/...`; is that the one to use?" is a question the human can
   answer with one word.
3. **Ask about what detection cannot settle**: which probe is yours to use, which board and
   serial number, what is currently powered, what is safe to drive, which part and silicon
   revision, where the manual is.
4. **Turn the answer into an executable.** Write the build and flash commands into the
   scripts that will run them, with the probe serial and port as defaults inside. Using the
   script is the verification, and there is no second copy to drift. Do not produce a
   toolchain document.

Only when every item has an answer — from the human or from a confirmed detection — do you
run the gate. Never infer a toolchain by trial and error: a failed build tells you almost
nothing, and each guess costs a fresh session's worth of context.

The intake checklist and the questions to ask: `references/intake.md`.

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

If the gate fails, say exactly which item failed and what you need. A degraded loop
that still pretends to observe is worse than no loop.

Gate proof is once per session, per image: items 1–3 and 5 cost one build, one flash and one
reset to establish, and do not need repeating for every measurement. The cost ladder below
applies to the loop after the gate, not to the gate itself.

Flash and reset are different operations. A `program ... reset` that fails at the reset step
is not a failed flash; `verify` already passed. Re-attach, read DPIDR, and only then decide
whether the target is dead. A firmware that disables its own debug port (SWJ_CFG on STM32F1,
option bytes, low-power debug) produces the same symptom as a broken probe.

Every gate item is verified **against the probe serial recorded at intake**. If a different
device answers — or the same device on a different bus path — the gate has failed before
you start.

Extra observation channels (UART log, logic analyser, bench instrument) are optional.
They raise bandwidth. They never gate the loop.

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
read-to-clear status flags, FIFO pop registers, data registers that acknowledge a
conversion, interfaces where a read advances a state machine. Reading can also disturb
timing, steal a byte from a DMA channel, or race the firmware that owns the register.

So before treating a read as free, answer: *does this register have read side effects, and
does the CPU own it right now?* If you cannot answer, read the manual's description of that
register first. A read that silently consumed a flag has already destroyed the evidence you
were about to collect.

So the loop's job is to **minimise flashes**, not to minimise thinking.

Before every flash, ask in this order: can I read it? can I borrow it? can I reset it?
A reset re-runs the whole initialisation and often answers the question that a flash
would have answered, at a hundredth of the cost — but never before you have captured the
state it destroys. See `references/reset.md`.

## Stages

### 1. Intent

State, in the conversation, what the firmware is supposed to do at the point you are
about to test: which pin, which mode, which rate, which expected value. One sentence
per claim, with the file and line you got it from.

If you cannot cite the line, you do not have intent yet — read the code, do not guess.

Exit: every planned measurement has a stated expected value.

### 2. Observability

Decide how each claim will be checked, cheapest first:

0. **ask where the CPU is** — sample PC and the active exception number, no mutation, no
   flash, works on a hung or faulted target (`references/cpu-state.md`)
1. read a register through the probe (no flash, no firmware change)
2. read live state the firmware already exposes (counter, status struct, ring buffer)
3. add a permanent diagnostic path worth keeping (a status command, a black-box struct)
4. add temporary instrumentation (last resort; must be removable by one commit)

If a claim is only checkable by adding code that you will delete tomorrow, that is a
signal the firmware is missing a diagnostic surface. Fix the surface, not the symptom.

Exit: every claim has a channel, and none of them is "the user looks at it".

### 3. Flash, reset, identify

Flash, then **prove what is running before you trust any measurement**:

- the firmware embeds a build identity (commit, dirty flag, build time);
- reset the target through the probe and halt at the reset vector;
- read the identity back;
- if it does not match the tree you built from, stop — you are measuring something else.

The commit is the record. A measurement without a commit is not data.

If the reset step fails after a verified flash, stop and recover. A probe that cannot
re-attach is a transport failure, not a measurement.

Exit: running image identity matches the built tree, after at least one reset.

### 4. Checkpoint ladder

Never debug a system as a whole. Establish rungs, in dependency order, each with a
falsifiable expected/actual pair:

```
power and rails → clock → reset released → core alive → console out
  → bus 1 → device A → device B → data path end to end → timing budget
```

**The expected value comes from the specification, not from the code.** If the
expectation is derived from the same library that produced the bug, the ladder confirms
the bug instead of finding it. For every rung, the table is:

| Column | Source |
|---|---|
| expected | reference manual section |
| as written by the library | the call you made |
| actual at silicon | probe readback |

Three columns, and the disagreement between any two is the finding.

Drive the ladder mechanically where possible: reset-halt, step through initialisation,
read the register group after each step, compare with the manual. This turns bring-up
from an argument into a walk.

Start at the lowest rung that is not yet proven. Do not jump to the rung that
"probably" broke. Do not work on the interesting problem while the boring rung below
it is unproven.

Exit: every rung below the failure point is proven by a measurement, not by memory.

### 5. Hypothesis experiment

Before forming hypotheses, look for the datum that does not fit. A number your model of
the circuit cannot explain is a finding, not noise — name it and keep it on the list.
It is often the cheapest route to the real cause, because it is already measured.

When a rung fails and the cause is not obvious, run one controlled experiment:

1. write 2–4 ranked hypotheses, each with a prediction that could prove it wrong;
2. pick the cheapest test that separates the top two;
3. change **one** variable (code, bench wiring, or runtime register — not several);
4. measure;
5. record the verdict: confirmed / refuted / inconclusive.

Choose the intervention at the cheapest rung that can separate the hypotheses: a read,
then a borrowed peripheral, then a reset, and only then a flash. The ladder ranks cost, not
information — a reset answers a different question than a read, and it destroys the CPU
state, so sample that first. See `references/cpu-state.md` and `references/reset.md`.

Runtime changes to live registers are allowed and preferred when they answer the
question faster than a flash. The whole transaction must fit in **one command** — mutate and
restore in the same invocation, with the restore guaranteed on every path. See
`references/borrow.md`. They are **not** allowed to leave the target in a modified state,
and the target does not stay modified between your turns.

Exit: one hypothesis eliminated or confirmed, and the verdict recorded — in the commit
message, or as one line in `bench/findings.md` if the experiment produces no commit.

### 6. Triage order

When something is wrong, eliminate in this order. Do not skip a level because the
code "looks right", and do not start at the target when the link to it is unproven.

0. **Transport** — can the host see this probe, with the serial recorded at intake? Is it
   the only thing that can answer? A virtualised or remote host re-enumerates routinely;
   the symptom is identical to a dead target. See `references/transport.md`.
1. **Physical** — is the thing connected, powered, seated, oriented correctly? Did the probe
   see the chip (IDCODE, target voltage), not just the USB device?
2. **Electrical** — rails in range, reference stable, no latch-up, no leak, no damaged input?
3. **Configuration** — clock, mode, alternate function, pull, timing actually programmed, and does
   the readback match the manual?
4. **Library** — is the vendor or third-party code doing what the manual says, in the order the
   manual requires?
5. **Application code** — logic, ordering, concurrency, buffer ownership?
6. **Specification** — the number you assumed is not the number that applies, for this exact part
   and silicon revision. Check the errata before concluding a defect.

**Who owns a level.** Levels 0–2 need a human decision: host privileges, a cable, a power
rail. You detect, localise, stop, and hand over the exact remedy. Levels 3–6 are yours.

**Who executes it.** Execution can be delegated; the decision cannot. Three modes:

| Mode | Who executes | Who decides | Lifetime |
|---|---|---|---|
| not authorised | human | human | — |
| per-action | you, this once | human | this action only |
| session | you | human | until the session ends; ask again after compaction |

A stored permission is a permission nobody audits. Authorisation is granted in conversation
and is not written down.

Under any delegation, state the command before running it, run the smallest action that
fixes the layer, verify afterwards (serial, IDCODE, target voltage), and record the action
and its outcome. If verification fails, hand it back — do not try a second variant.
Details and the never-delegated list: `references/transport.md`.

**Where you are allowed to degrade.** Nowhere. A wrong probe, an unknown serial, or a
guessed port produces measurements of a different system. Stop, do not adapt. Delegation is
not degradation: it is the same action, executed by a different pair of hands, with the same
verification.

Levels 1–3 are checked against the target, not against the source. A significant share
of "firmware bugs" on a new board are levels 1–2, and they are invisible in the code.

Level 4 exists because vendor libraries do contain defects: wrong init order, missing
wait-for-flag, a field written before the peripheral leaves reset, an erratum workaround
that was never applied. These are rare, which is exactly why they are expensive to find:
everyone assumes the library is the specification. It is not. See `references/spec.md`.

Exit: the level that failed is named, and the evidence for ruling out the levels below it
is written down.

### 7. Close

- remove temporary instrumentation or promote it into a permanent diagnostic;
- re-run the ladder rungs that the change could have disturbed;
- record the acceptance measurement (the number, not "works");
- commit with the confirmed hypothesis in the message;
- tag the commit only if it carries measurements that justify it.

Exit: clean tree, tree builds, measurement recorded, hypothesis named in history.

## Borrowing the target as an instrument

The target is not only the device under test. While it is running, its peripherals are
instruments you can borrow for one measurement and give back: an input pin is a level
detector, an ADC a voltmeter, a timer a frequency counter, a bus master a prober, a DAC a
stimulus source. No flash, and it still works on a hung or faulted target as long as the
peripheral's clock and the debug domain are alive.

It is also the most dangerous channel, because a register write can remove the drive from a
pin that is holding a power stage on. Every borrow is a transaction bounded by one command.
See `references/borrow.md`.

## Where the CPU is

Before forming any hypothesis, ask what the core is doing: sample the program counter and
the active exception number. It costs one brief halt, works on a wedged target, and gives
the instantaneous state — thread or handler, which handler, where. Whether it is *stuck*
there is a different question that needs repeated samples; one halt proves the state, not
the persistence. See `references/cpu-state.md`.

Repeated sampling is also the only profiler you have without instrumenting the firmware.
See `references/cpu-state.md`.

## Reading the target: intent versus actual

When a measurement disagrees with expectation, the disagreement is the clue. Resolve it
by comparing four things, in this order:

1. what the manual says the register must contain, for this part and revision;
2. the pin or peripheral definition the drivers actually use;
3. the code that programs it at init;
4. the register value read back from silicon.

Item 1 is first for a reason: it is the only source that does not inherit the bug.
Items 2–3 are intent, item 4 is reality. See `references/spec.md` and
`references/pin-provenance.md`.

Never resolve a disagreement by consulting the project's original scaffolding or
generator input. It describes the day the project was created, not the board in front
of you.

## Storage

Prefer stores that surface themselves over stores someone has to maintain. Every artefact
you must remember to write is a competing obligation, and one that gets written badly is
worse than none, because it will be believed.

| Tier | Examples | Cost | Holds |
|---|---|---|---|
| surfaces itself | `git log`, build output, probe output, a failing command | free | code, measurements, what was tried |
| readable on demand | a past commit | cheap, needs a pointer | the reasoning behind a decision |
| must be maintained | markdown files, state files | expensive, rots | only what nothing else can hold |

Rules that follow:

- **Executable beats documented.** The build command, flash command, probe serial and port
  live in the scripts that use them. Running the script is the verification; there is no
  second copy to drift. Do not create a toolchain description file.
- **A pointer must resolve inside the repository.** A commit resolves: it carries its diff and
  its message, and it travels with a clone. A transcript does not: it lives in one machine's
  tool data and disappears when the repository is copied. Use the transcript as scratch for
  the current session, never as the repository's memory.
- **Put the negative results in the commit.** The hypotheses that were eliminated cost more
  than the one that survived, and a later session will re-run them if they were not written
  down. They go in the `Refuted:` line, not in a file someone has to maintain.
- **Recovery needs no journal.** The intended value of a register is the value the
  initialisation code writes. On resume, read it and compare. A transaction that died is
  repaired from code, not from a snapshot file.
- **Authorisation is session-scoped.** Ask at the start of a session; do not store it.
  Losing it to compaction costs one question. Storing it wrong costs a measurement on the
  wrong target.
- **Bench state is context.** Wiring, supply and temperature belong to the experiment in
  front of you. If they matter to an acceptance number, put that number in the commit.

The one file worth keeping:

```
bench/findings.md      append-only, created on the first finding, one line per entry
```

It exists because two things have nowhere else to live: a physical fact absent from the
code, and a refuted hypothesis that left no commit. Their shared property — they can
invalidate earlier measurements — is the reason the file earns its place.

```markdown
2026-11-17  ch5 amplifier reversed: output inverts, clips below 2.1 V. ch5 data before this date invalid.
2026-11-22  I2C SCL held low by a leaking bypass capacitor. I2C timing data before this date suspect.
2026-11-24  refuted: DAC threshold theory for PA7 glitch — output identical with slew set VERY_HIGH.
```

Pin functions, peripheral configuration and expected values are **not** persisted. They
are read from the source when needed. A hand-maintained board description is duplicated
truth and will drift; do not create one.

Protocol and the mechanical gates: `references/git-protocol.md`.

## Stop conditions

Stop and report instead of continuing when any of these is true:

- three consecutive fixes produced no change in any observation;
- two consecutive experiments produced no new information;
- a reset did not change the symptom and you have no specification to check against;
- the tree is dirty in a way the commit does not declare;
- a register you modified is not back at the value the initialisation code requires;
- the requested action exceeds the agreed safety envelope;
- you are about to change an intrusiveness level 3 (stimulus) variable without a human in
  the loop. Intrusiveness levels are the ladder in `references/borrow.md`; they are not the
  triage levels above, which are numbered independently.

Repeating the same class of fix a fourth time is not persistence. It is a wrong diagnosis.

## Prohibitions

All of these are MUST. They are not style preferences; each one is a way of producing a
plausible but wrong result.

- Do not discover the toolchain by trial and error. Ask, then put the answer in the script
  that will use it. A failed build guess costs more than the question.
- Do not start the loop on an intake item you filled in yourself without confirmation. An
  assumed port or probe serial produces measurements of the wrong target.
- Do not work register-level without the specification for this exact part and revision.
  A family datasheet, a blog post, or a library header is not the specification.
- Do not treat a vendor library call as the specification. Read what the manual requires,
  then read what the library does, then read the silicon. Three different things.
- Do not skip the errata sheet. A documented erratum is a specification fact, and it is
  the one most often missing from third-party drivers.
- Do not regenerate the project from its scaffolding generator. It overwrites hand-written
  work and silently reverts days of debugging. Treat generator input as a one-time
  template, archived, not as a source of truth.
- Do not create a board model document, pin table file, or configuration mirror. Derive
  on demand.
- Do not hand-edit generated directories. Application changes go in the application
  directory; if a generated file must change, say so explicitly.
- Do not rewrite measured history (no rebase or hard reset of commits that carry
  measurements). Undo with revert.
- Do not trust a measurement without proving the running image is the one you built.
- Do not declare a fix from source inspection alone when the gate allows a measurement.
- Do not declare a fix without a reset, when a reset is available and cheap. After a fix
  there is no fault state left to capture; the reset is the test. A symptom that
  disappears only after reset was never fixed.
- Do not flash an image whose ELF you are not keeping. Without matching symbols the PC is
  a number, and most of the cheapest observations become unreadable.
- Do not flash an image that changes the debug pin configuration, disables the debug port,
  or enters a low-power debug state without a proven recovery path: boot-mode pin,
  connect-under-reset, or mass erase from the loader.
- Do not leave the target in a debugger-modified state, and do not rely on remembering
  that you restored it — verify by readback.

## Human handshake

Some steps need hands: reseat a connector, move a probe, ground a pin, power the bus.
Ask as a blocking instruction, not as a question:

```
ACTION: connect PA12 to GND
EXPECT: readback of IDR bit12 becomes 0
REPLY: ok | <what you actually did>
TIMEOUT: stop and ask, never assume it was done
```

Do not proceed on silence. A measurement taken against an assumption about the bench is
not a measurement.

A stand-in for a physical action is never acceptable: you cannot "assume the connector is
reseated and continue". Physical actions and host actions differ in exactly one way — a host
action can be delegated to you by explicit authorisation, a physical one cannot. See the
delegation table in the triage section and `references/transport.md`.
