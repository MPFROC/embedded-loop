# Reset

Reset is the most underused command available through a probe. It is cheaper than a
flash by two orders of magnitude, it re-runs the entire initialisation sequence, and it
is the only cheap way to separate **accumulated state** from **a code defect**.

Before you build anything, ask whether a reset answers the question.

## Before you reset

Reset is not a neutral operation: it destroys evidence and it changes the physical world.
Four things happen in this order, and the order is the point.

1. **Capture what a reset destroys.** CPU state first (`references/cpu-state.md`): PC,
   active exception number, MSP/PSP, LR/EXC_RETURN, and the fault registers. A reset wipes
   all of it, and afterwards you cannot tell whether the fault was a hang, a lockup, or a
   handled exception.
2. **State the prediction before you press it.** "If this is accumulated state, the symptom
   disappears; if it is a code or configuration defect, it returns." Without a prediction,
   the post-reset behaviour is an anecdote rather than a test.
3. **Decide whether it is physically safe.** Every pin returns to its reset state during
   the reset, and whatever the external pull-ups and drivers decide then happens — an
   actuator can switch off or on. This is a precondition, not a footnote: if the answer is
   unknown, do not reset.
4. **Reset, then compare against the prediction** — and still not before step 1 is done.

## What a reset buys you

| Use | What it proves |
|---|---|
| three-way discrimination (below) | whether the fault is state, code, or power-domain |
| resume after a hang or fault | the target is alive again without a rebuild |
| re-run initialisation | the init path can be walked and compared with the manual |
| repeat a boot N times | boot failure rate, instead of a single anecdote |
| clear a latched condition | some faults only clear at reset, not in software |

## Three-way discrimination

Do this before writing hypotheses. It costs seconds and removes entire branches.

```
failure observed
  ├─ reset → still fails        = code, configuration, or electrical
  ├─ reset → passes             = state accumulation
  │                               (overflow, uninitialised, latch, leak, missed clear)
  └─ only power cycle → passes  = survives a warm reset
                                  (backup domain, external device, residual charge,
                                   brown-out latch, clock source still running)
```

The third branch is the one people miss. A warm reset does not clear everything: backup
registers, RTC state, an external device that was never power-cycled, charge on a bulk
capacitor, and a debug-locked or latched part all survive it.

## Reset-halt as the ladder machine

`reset halt` stops the core at the reset vector with the whole init sequence ahead of
it. That is the mechanical version of the checkpoint ladder:

```
reset halt
  → read the register group the manual says init touches first
  → step over the first init call
  → read again, compare with the manual
  → repeat for each rung: clock, bus, device, data path
```

This produces evidence at every rung instead of one reading at the end, and it converts
"the peripheral does not work" into "the write at line N never took effect".

## Repeatability

One occurrence is an anecdote. For anything intermittent, run the same reset loop N
times (10–100), record where each run stopped, and report a rate. `3/50 boots fail at
bus init` is a finding; "it sometimes fails" is not.

## What a reset does not fix

- a bus held low by another device on the same lines;
- a latched hardware protection (over-current, thermal) that needs power removal;
- a damaged or mis-soldered part;
- a debug port that has been disabled by configuration;
- a firmware that disables its own debug port during startup (SWJ_CFG, option bytes,
  low-power debug), so the next attach fails even though the reset itself succeeded;
- a fault caused by the reset itself (for example a boot pin sampled at the wrong level).

If reset does not change the symptom, that is information: move down the triage order,
do not reset again.

## Side effects of reset

Reset is an intervention on the physical world, not a free operation:

- every pin returns to its reset state, which is usually input or analog — whatever the
  external pull-ups and drivers decide then happens;
- an actuator or power stage can switch **off** or, depending on the circuit, **on**;
- the control loop stops and restarts from zero, so any converged state is lost;
- the probe may briefly lose the target, and a halted session can be dropped;
- a watchdog may fire during the reset sequence and produce a second, confusing reset.

State the expected physical effect before resetting, especially when anything is being
driven. In the sequence above this is step 3 — the safety check — not a remark to read
afterwards.

## Rules

- Capture the CPU and fault state **before** any reset: the exception number, stack pointer
  and fault registers are exactly what the reset destroys, and they are what tells you
  whether you were looking at a hang, a lockup, or a handled exception.
- Reset is a test, not a reflex: state the state-versus-code prediction first, or the
  post-reset behaviour is an anecdote.
- Confirm the physical consequence before resetting when anything is driven —
  `## Before you reset` step 3 is a gate, not advice.
- After a reset, re-verify the image identity before trusting anything you read.
- Never conclude "fixed" from a single post-reset pass. Repeat if the symptom was
  intermittent.
- Report which reset you used and what it does not clear. A warm reset is not a power
  cycle, and saying so prevents a wrong conclusion later.
- If the probe does not answer after a reset, do not reset again: re-attach and read
  DPIDR, then use the boot-mode pin to bypass the firmware. A reset you cannot observe
  is not a discriminator.
