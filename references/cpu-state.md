# Where is the CPU right now

The cheapest observation in the whole loop. It needs no flash, changes nothing, and
works on a target that is hung, faulted, or has a dead console.

Ask this before any hypothesis, and before any reset — a reset wipes the evidence.
Three of four branches close immediately.

## What to read at a halt

| Item | Meaning |
|---|---|
| `PC` | the instruction; symbolize it against the matching ELF |
| `xPSR.IPSR` (bits 8:0) | active exception number; **0 = thread mode** |
| `SCB->ICSR` (`0xE000ED04`) | VECTACTIVE, the same number, read explicitly |
| `MSP` / `PSP` + `CONTROL.SPSEL` | which stack is live, hence main versus handler |
| `LR` / `EXC_RETURN` | `0xFFFFFFF1/F9/FD` on Cortex-M4F/M7 — which frame and which stack; the set differs on M0/M23/M33 |
| `CFSR` / `HFSR` / `DFSR` | whether a fault was taken and of what kind |

Exception number and IRQ number differ: on Cortex-M, **IRQ = exception − 16**. Probe output often
prints the IRQ, while `xPSR` holds the exception number. Getting this wrong by 16 is a
classic wasted hour.

The core debug registers at `0xE000ED00`–`0xE000ED0F` are usually absent from the
vendor's register description file. They are not reserved for the vendor; they are
architectural, and they are the only place that says which handler is running.

## Reading the story

| Observation | Conclusion |
|---|---|
| handler mode, plausible PC | firmware alive, interrupts running |
| thread mode, PC in the main loop | normal |
| thread mode, PC parked in a wait-for-interrupt loop | idle, waiting — not hung |
| PC in the startup default handler | an interrupt fired with no handler installed |
| PC in a fault handler | a fault was taken; read the faults next, not the symptom |
| PC oscillating between two unrelated handlers | interrupt load or priority inversion |
| PC equals `0xFFFFFFFE` (some debuggers) | the core locked up; lockup is a state, not a fixed PC value. Reset first, then read CFSR after the next occurrence |

## PC sampling: the profiler you already have

```
resume → sleep a fixed interval → halt → record PC → repeat N times
```

Bucket by symbol. The result is an approximate time distribution with no instrumentation
and no build change. Ten samples is the minimum to say anything; fifty is enough to see
the shape.

Caveats, all of which change the interpretation:

- halt and resume cost milliseconds, so short handlers are under-sampled relative to
  their frequency;
- time spent in a wait-for-interrupt loop is real idle, but it dilutes every other
  bucket, so normalise before comparing;
- a single sample inside a handler means the halt landed there, not that the code is
  stuck there;
- a target that is being reset or that has just faulted gives a sample of the fault path,
  not of the workload;
- while halted, the loop's own counters do not advance: a 1.2 s halt of a 500 ms loop read
  the same count twice, and only resume moved it. A counter read at a halt is a state
  sample, not a rate;
- a `.bss` counter read at the reset vector is uninitialized RAM, not a measurement: the
  same address read `0x7e9dd9b7` before startup and `0x10` after the loop ran. The address
  was valid; the time was not.

## Reset plus this

`reset halt` stops at the reset vector with the whole initialisation ahead. Then:

```
read PC → step over one init call → read the register group → repeat
```

Every rung of the bring-up ladder becomes an observation instead of an assumption, and
the PC tells you exactly which init step failed even when the console is silent.

## Rules

- Symbolize against the ELF that matches the flashed image. Verify the image identity
  first; an address without its symbols is a number, not evidence.
- Report the exception number and the IRQ it maps to, not just "an interrupt".
- Never conclude "hung" from one sample. Take at least ten, and say what interval you used.
- Never conclude "running fine" from one sample either: a sample in a handler only proves
  that interrupts reach the CPU.
