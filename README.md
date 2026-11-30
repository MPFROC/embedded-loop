# embedded-loop

An agent-facing skill for closed-loop firmware debugging.

**Premise:** the agent wrote this firmware, and can build it, flash it, and read the target
back. The scope is one board, one probe, one operator. Without those, this skill does not
apply — see *Scope* below.

**Claim:** in hardware, the hard part is not finding the cause. It is making sure the thing
you measured is the thing you think you measured.

## Why this is not another debugging checklist

Software debugging and hardware debugging fail differently. Five differences, each one with
a consequence that shows up as a rule in this skill:

| In software | On hardware | What it forces |
|---|---|---|
| Most software tests are cheap, repeatable, and leave the process usable | Flashing takes seconds and destroys the thermal and charge state you were observing | Minimise flashes; read, borrow, reset, and only then rebuild |
| Reading state has no effect | Reads can clear flags, pop FIFOs, and acknowledge conversions | A read is not automatically safe; check the register's semantics first |
| A restart is a software event you can repeat at will | A reset wipes the fault registers, moves every pin, and can switch a load | Capture the evidence before resetting, and decide whether reset is physically safe |
| The code is the truth | Code, vendor library, manual and silicon can all disagree | Three authorities, not one: intent (the code), allowance (the manual), reality (the silicon) |
| A wrong answer fails loudly | A wrong measurement **succeeds**: it returns a plausible number about the wrong thing | Anchor the measurement to a probe serial and an image identity, or the whole batch is void |

## The borrow contract

The technique this skill is built around: while the target is running, its peripherals are
instruments you can borrow for one measurement and give back.

Three invariants, no signature, no whitelist:

```
Any borrow is one command:
  - mutate and restore in the same invocation
  - restore runs on every path, including failure
  - the command prints: before / observed / after

If the modification must outlive the command, it is not a borrow —
say what is modified, what is expected, how it ends, who is watching.
```

What you write inside is your business. That is the point.

## Scope

Applies when you are the author of the firmware, can build, flash and read it, and operate a
single board through a single probe. Does not apply to debugging a binary you cannot
rebuild, to a target with no probe, to multiple boards or probes in one session, or to a
bench you cannot measure.

## What's inside

- `SKILL.md` — the loop, the gate, the cost ladder, the triage order, the prohibitions
- `references/borrow.md` — borrowing peripherals; the transaction; what each instrument cannot tell you
- `references/reset.md` — reset as the cheapest discriminator, and the evidence it destroys
- `references/spec.md` — why the manual outranks the library, and the eight ways libraries are wrong
- `references/pin-provenance.md` — intent vs allowance vs reality for one pin
- `references/cpu-state.md` — where the CPU is, with one halt or with fifty samples
- `references/transport.md` — probe identity, host pass-through, and who may execute what
- `references/git-protocol.md` — measurements bind to commits; negative results belong in the message
- `references/intake.md` — ask before you verify
- `examples/f103-jlink-openocd/` — one complete field session: gate, identity, ADC borrow, SWD recovery
- `examples/borrow/` — a reference envelope and bodies that fail, time out, or break restore
- `examples/commit-msg/` — the commit hook the protocol describes, and an installer
- `evals/` — host-only tests for the three borrow invariants

## Status: v0.1

Field-tested once on an STM32F103C8T6 through a J-Link OB over USB/IP: the gate, image
identity, halt/reset, and a seven-register ADC borrow, including restore after a
deliberately failed measurement. The session's two headline transport facts are now in
`references/transport.md`: OpenOCD's J-Link driver uses `jlink serial`, not `adapter
serial`, and a CubeMX-generated `NOJTAG` call can disable SWD on a clone after reset
(recovered via BOOT0 + mass erase).

Content validity: three replayed incidents and one intake test, as reported by the author;
the replays are not yet published. On-hardware behaviour is being validated; counterexamples
and failed reproductions are the most useful thing you can send.

## License

MIT. See `LICENSE`.
