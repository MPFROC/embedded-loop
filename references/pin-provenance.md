# Pin provenance: where the truth about a pin lives

Three different questions, three different authorities. Mixing them is how a driver's
assumption ends up overruling the manual.

| Question | Authority |
|---|---|
| Which pin does the firmware intend to use, and for what? | the definition the drivers compile against |
| How is this part **allowed** to be configured? | the reference manual |
| How is it configured **right now**? | the register read back from silicon |

The rest of this file is about the first question. For the second, `references/spec.md` is
the oracle — code never overrides it. For the third, read the register.

Never answer from memory. For intent, answer from the first three sources, in this order;
the fourth is reality, and it has the final word.

## 1. The definition the drivers actually use

A pin macro or table that a driver compiles against, for example:

```c
#define DAC_CS_PIN   GPIO_PIN_7
#define DAC_CS_PORT  GPIOA
```

This is the strongest source available **for intent**, and the reason is structural, not
stylistic: if the value is wrong, the firmware misbehaves. It is **load-bearing** — the
compiler and the hardware keep it honest. It cannot silently drift the way a document does.

It says nothing about what the part is *allowed* to do. A load-bearing definition can still
be an illegal configuration; the manual decides that, and wins.

Prefer this source. When a project keeps most of its pin knowledge here, debugging is
cheap. When it does not, that is itself a finding worth reporting.

## 2. The code that programs the pin

The initialisation that writes mode, alternate function, pull and speed. Read the actual
call, not the comment above it. Confirm the values are in effect, because a later
re-initialisation can overwrite an earlier one and the last writer wins.

## 3. Peripherals configured outside the driver layer

Clock, bus and some pin configuration may be produced by vendor generation rather than
written by hand. It is still valid intent *for as long as nothing has changed it*, but
its provenance is weaker: it was correct at generation time, and hand edits may live
elsewhere.

When this layer and layer 1 disagree, layer 1 wins for the pins it covers, and the
disagreement means the pin has two owners — report it.

## 4. Silicon

The register value read back through the probe. This is reality and has the final word.

Comparing 3 against 4 is the most efficient debug step available: it tells you whether
the configuration was ever applied, without any code change.

```
expected (from code)   vs   actual (from register)
```

A mismatch has a small number of explanations, check in this order:

- the init never ran (early return, fault before it, wrong build);
- it ran and something else overwrote it afterwards;
- the value was computed from the wrong clock or wrong constant;
- a board-level fact differs from the assumption (pull-up present, driven externally).

## Rules

- Never build a pin table document, mirror, or per-board model file. It duplicates the
  source, rots silently, and gets trusted after it is wrong.
- Never resolve a mismatch by consulting the project's original scaffolding or generator
  input. It records the day the project was created, not the board in front of you, and
  it will be missing precisely the pins that were added while debugging.
- When a pin's ownership is split across layers, say which layer you are reading and why
  you trust it. Ambiguous provenance is a defect worth writing down.
- When layer 4 contradicts all of 1–3, the code is not the bug. Something did not run,
  or something ran and was overwritten. Find which before editing code.
