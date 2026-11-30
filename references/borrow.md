# Borrowing the target as an instrument

A running MCU exposes a memory-mapped peripheral fabric. The debug probe is a second access
path to that fabric that does not need the CPU to execute. It still needs the bus clock,
the peripheral's clock and the debug power domain to be alive — which is why it survives a
hang, a fault or a broken console, but not a dead rail.

**How to use this file.** The three invariants in the next section are binding. Everything
else is reference: descriptions of what each borrowed instrument can and cannot tell you.
Reason with them; do not execute them as a checklist. A table of instruments is incomplete
by construction, and the situation in front of you will not be in it. If the physics and
the table disagree, the physics wins.

Borrowing is the last resort of the read-only hierarchy, not the first tool:

```
1. the peripheral already reports it   → read its status register
2. a register read answers it          → level 0, no mutation
3. only the pin itself knows           → borrow it, in one command
4. the answer needs the pin held       → not a borrow; a declared intervention
```

**Step 1 and 2 are only "no mutation" if the read has no side effects.** Reading is not free
by construction:

- read-to-clear status registers lose the flag the moment you read it;
- FIFO and data registers pop or acknowledge when read, so a read is a consume;
- some interfaces advance a state machine on a read;
- a read can steal a byte from DMA, or race the firmware that owns the register;
- a peripheral whose clock is off can read as 0 instead of returning a bus error. On
  this F103, ADC1 with its APB2 clock disabled read SR=0 and DR=0, while a real
  conversion later returned 1868 counts. The 0 was "no clock", not 0 V.

If you cannot say whether a specific read is destructive, look it up before using it. A read
that consumed the flag you were about to observe has already destroyed the evidence — and
it will look like the flag was never set.

## The transaction is one command

A borrow opens a window in which the target is not in its normal state. That window must be
bounded by **one command**, not by your turn boundaries.

The reason is a difference in scale. The measurement takes microseconds. If you mutate in one
tool call and restore in the next, the target stays modified for the length of a turn —
seconds to minutes — through model latency, a timeout, a compaction, or a wrong next step.
Nothing about the measurement needs that window, so the entire risk is manufactured by the
way you split the work.

Three invariants **MUST** hold. The order you achieve them in is yours, and reading the
register first is a convenience rather than a separate step.

- **One window.** The target is modified only inside a single command. While it is modified,
  nothing else touches the probe — no disk write, no human step, no second access.
- **Restore on every path.** A failed measurement, an early return, a timeout: the restore
  still runs.
- **Printed evidence.** The command prints the value before, the value measured, and the
  value after the restore. That output is the record; no file has to be written.

**MUST**: the declared set is the restore set. A write outside it is not a borrow; it is a
declared intervention. On a real target the envelope cannot see the debugger's writes, so
the declaration is the only thing that makes the restore possible.

| The command must contain | Because |
|---|---|
| read before the write | otherwise you cannot prove what you changed |
| the measurement | otherwise there is no experiment |
| restore plus a read after it | "restored" without a readback is a belief |
| a bounded duration | a killed process restores nothing |

## Unconditional restore

A list of `-c` arguments is not an atomic sequence: an error in the middle aborts everything
after it, and the restore is after it. Put the transaction in a script where the restore is
reached on every path:

```tcl
set old [read the register]
if {[catch {
        write the register
        wait
        set got [read the measurement]
    } err]} {
    echo "MEASURE FAILED: $err"
}
write the register $old
set chk [read the register]
echo "old=$old got=$got restored=$chk"
```

A host process that is killed cannot restore anything, so two more conditions:

- the command's own duration must sit comfortably under the tool's timeout;
- never disable or extend the timeout while the target is modified.

The measurement itself should be short. If it needs to be long — a thermal settle, an
oscillator start, a control loop converging — say so explicitly and keep it inside the same
command, because the alternative (holding the window across turns) is strictly worse.

## Repairing a transaction that died

A killed process cannot restore anything, so the repair has to be derivable rather than
stored. It is: **the intended value is the value the initialisation code writes.**

At the start of a session, and after any unexpected disconnect, for each register you were
borrowing:

```
read current  →  compare with the value the init code sets
               →  if different, write the intended value
               →  read again to confirm
```

No snapshot file is needed, because the authoritative value lives in the source. This is
also why the journal was never a safety mechanism: it recorded a value the code already
knows.

Two limits worth stating:

- if the firmware changes that register at runtime, do not borrow it at all — restoring
  would fight the firmware;
- if the init code never sets the field you changed, you are outside the borrowable set;
  treat it as a declared intervention.

## When it cannot fit in one command

If the mutation has to survive across turns, or needs a human to do something while a pin is
borrowed, it is not a borrow any more. It is a declared intervention: state what is modified,
what is expected while it is modified, how it ends, and who is watching. Giving a borrow a
long timeout is exactly the shape that leaves hardware in a modified state overnight.

## Intrusiveness ladder

A default ordering, not a gate. Use the lowest rung that answers the question, and expect
cases that do not fit: a read can be intrusive if it halts a running control loop, and a
level-1 reconfiguration can be trivial on an unused pin and destructive on one driving a
power stage. Judge by what the rung does to the system, not by its number.

| Level | Action | Example | Side effect |
|---|---|---|---|
| 0 | read only | input data register, ADC result, timer count, status flags | usually none material — but a read that clears a flag, pops a FIFO or acknowledges a conversion **is** a mutation |
| 1 | reversible configuration | switch a pin to input, enable a channel, enable a pull | the pin stops driving |
| 2 | additive enable | bring up a bus master that was idle and scan | occupies a peripheral, may contend for the bus |
| 3 | stimulus | drive a DAC or an output pin to act on the world | **changes the object being measured** |
| 4 | irreversible | option bytes, trim, OTP | not recoverable |

Level 3 requires an explicit statement of what is being driven, the bound, and a human
confirmation when the bound is anything other than logic-level.

## Knowing what a write will break

Before level 1 or above, answer: **what was this pin doing one instruction ago?**

- driving a load (gate, heater, LED, enable pin) → removing the drive changes the
  physical experiment, and on a power stage it can be a safety event;
- a bus line with an external pull-up → switching to input is usually harmless and is
  exactly what you want for a level check;
- a clock or strobe output → the far side stops working while you hold it;
- a reset or boot-strap pin → the target may not come back;
- a pin shared with the debug interface → you can lose the probe.

If the pin map is not answerable from the code you wrote, that is the finding. Do not
poke and observe the damage.

## What each borrowed peripheral can and cannot tell you

Reference, not a checklist. Each row is a *conditioned* statement: apply the condition
before you apply the conclusion, and say which one you used when you report the result.

| Instrument | Measures | Blind spot |
|---|---|---|
| GPIO input | digital level against VIH/VIL | no analog value; input leakage and ESD diodes clamp out-of-range; the level means nothing if the node has no defined potential |
| Open-drain bus line, read as input | usually the idle state, which is high | **high tells you almost nothing** (the pull-up already produces it). A **low** read is interesting only if the line has a defined pull: with no pull-up enabled on the pin and none external, low may just be a floating node. Enable the pull and read again before concluding that something holds the line low |
| ADC channel | voltage within the reference | muxing disturbs the front end; input buffer and gain settings change the measurement itself; sampling rate changes what you see |
| Comparator | threshold crossing, fast | no magnitude, threshold must be configured |
| Timer in input-capture / counter mode | frequency, period, pulse count | needs a pin routed to the timer; may steal the pin's alternate function |
| Spare bus master | presence, address, register contents of a device | contention with the firmware's own master; may need the firmware's bus idle |
| DAC / output pin (level 3) | nothing — it acts | it changes the circuit; always bound it |

Two habits that matter more than the table:

- **State the condition, not just the reading.** "PA12 reads high, which is the expected
  idle state for a pulled-up open-drain line" is a result; "PA12 reads high" is a number.
- **A reading you cannot explain is a finding.** If the value does not follow from your
  model of the circuit, write it down as an open question before moving on. The cheapest
  route to a real fault is often the datum that refused to fit.

## Worked example: one ADC borrow, and what it taught

The body is written for this board; the envelope is still the three invariants. This is
what a real one looked like on an STM32F103C8T6: read the internal temperature sensor
through ADC1, which the firmware never uses, and give the seven touched registers back.

The F1 start sequence is not the F4 one. The ADC powers up on the first write of `ADON`,
and a conversion starts on the **second** write of `ADON`; `SWSTART` alone is not the F1
path (RM0008 §11.3.1 and §11.13.3). The body's core was therefore:

```
write CR2 = ADON | TSVREFE      # power up + enable the internal channel
sleep 1                         # tSTAB
write CR2 = ADON | TSVREFE      # second ADON write: start the conversion
wait EOC; read DR; discard      # first conversion was low here; discard and verify
write CR2 = ADON | TSVREFE      # start again
wait EOC; read DR               # this one is the measurement
```

Three facts came out of the run, and all three belong in the result:

- **The first conversion was wrong.** On this board the discarded first read was 1502
  counts and the second was 1868, about 0.3 V apart. A body that trusts the first
  conversion returns a plausible number about the wrong thing.
- **Reading `DR` consumed the flag.** `SR` read `0x12` before the data read and `0x10`
  after it: EOC was cleared by the read. A later read of `SR` would have said "no
  conversion" about a conversion that happened.
- **The restore is a readback.** The successful run printed
  `BORROW raw=1868 ... restored=1`, and the deliberately broken body printed
  `MEASURE FAILED: EOC timeout (SR=0x00000000)` followed by the same `restored=1`.
  The timeout was information; the transaction still closed.

The computed temperature is the weakest part of the result. `DS5319` Table 51 gives
V25 = 1.34–1.52 V and 4.0–4.6 mV/°C, so a single conversion with the typical constants
says more about the constants than about the junction. Report `raw`, the assumed Vdda,
and the constants; do not report "7.5 °C" as if it were the room.

## Halting

Halting is itself an intervention:

- the control loop stops, so any closed-loop output holds its last value;
- a heater or current source keeps doing whatever it was doing;
- the watchdog may fire on resume, producing a reset that looks like a new bug;
- time-dependent state (bus transactions, DMA, protocol timeouts) does not advance.

Prefer a read that does not halt when the probe supports it. If you must halt, state for
how long and what is frozen during it. Keep the window as short as the measurement allows.

## Safety envelope

Agreed before the loop starts, restated before any level-3 action:

- maximum voltage and current the firmware may command;
- which rails may be energised and which must stay off;
- which pins are forbidden to drive;
- how to quiesce: the single action that returns every output to a safe state.

If the envelope is not stated, the loop runs at level 0–1 only.
