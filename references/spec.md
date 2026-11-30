# The specification

The manual is not reference material you consult when stuck. It is the oracle. It is the
only source in the loop that does not inherit the code's bug.

## What counts as the specification

All four, for this exact design:

1. the reference manual for the exact part, at the revision you are using;
2. the errata sheet for that silicon revision;
3. the datasheet for electrical limits: thresholds, input ranges, absolute maximums;
4. the package and pinout for the physical part you actually soldered.

A family datasheet, a vendor example, a forum answer, a generated header or your memory
of a similar part are **not** the specification. They are wrong often enough, in small
enough ways, to cost days.

If the manual is not available, the loop runs at whole-system observation only. Say which
document you need. Do not reason register-level from analogy.

## The three-column method

For every peripheral you touch, keep this table in the conversation:

| Register / field | Manual says | Library does | Silicon shows |
|---|---|---|---|
| `MODER.PA12` | `10` alternate function, RM §x.y | `HAL_GPIO_Init` with `AF_PP` | `10` |

Any disagreement between two columns is the finding:

- manual ≠ library → the library is wrong, or you are reading the wrong manual revision;
- library ≠ silicon → the write never took effect: early return, fault, wrong build,
  or something wrote afterwards;
- manual ≠ silicon → the configuration was never applied, or the part is not what you
  think it is.

Do not collapse the table into one column called "expected". That is how a library bug
becomes a confirmed behaviour.

## Vendor libraries are not the specification

Rare, and therefore expensive: everyone assumes the library is correct. The recurring
classes of defect, roughly in order of how often they matter:

1. **Clock enabled after the peripheral is configured.** Writes are dropped silently
   while the peripheral has no clock.
2. **Register written while the peripheral is still in reset.** Needs a release-and-wait
   that the library skipped.
3. **Missing wait-for-flag.** The next write lands before the previous one completed, and
   the sequence appears to work until timing changes.
4. **Wrong field width or prescaler assumption.** Off-by-one in a divider, a truncated
   value, a rounding assumption that differs from the manual.
5. **Mode set before alternate function** (or the reverse), producing a brief drive
   conflict that is invisible in a steady-state read.
6. **Calibration or trim sequence skipped**, or run in the wrong order relative to
   enable.
7. **Erratum workaround absent.** The manual documents the defect, the library predates
   it or targets a different revision.
8. **Init order between coupled peripherals.** DMA armed before the stream, timer source
   selected after the counter started, analog switch configured after the ADC.

### A snippet is not the manual either

The F1 ADC starts a conversion on the **second** write of `ADON`, not on `SWSTART` alone
(RM0008 §11.3.1 and §11.13.3). A body written from the F4 habit times out with EOC=0; the
timeout is a fact about the snippet, not about the ADC. Read the part's own sequence
before concluding the peripheral is broken.

When the symptom contradicts the code, check level 4 (library) before rewriting the
application. It is rarer than a code bug, but it is the one that survives every rewrite
of your own logic.

## The manual also tells you what the hardware cannot do

This is the part that turns the manual from a lookup table into understanding. Electrical
limits explain symptoms that look like software:

- an input threshold at a fraction of the supply explains why a signal that "looks fine"
  on a slow scope was never sampled correctly;
- an input range that excludes the buffer's mode explains a damaged front end, not a
  register bug;
- a maximum slew requirement explains a clock line that only reaches half amplitude;
- a settling or recovery time explains why the second conversion is wrong;
- a current or thermal limit explains a part that works until it warms up;
- an uncalibrated sensor's spread is part of the measurement: DS5319 Table 51 gives
  V25 = 1.34–1.52 V and 4.0–4.6 mV/°C, so a computed temperature without those
  conditions is a number, not a measurement.

Read these before proposing a fix that changes timing or drive strength. A fix that
contradicts an absolute maximum is not a fix.

## Errata discipline

Before concluding "silicon defect" or "impossible behaviour":

- confirm the silicon revision actually on the board, not the one in the part number;
- search the errata by peripheral name, not by symptom;
- if an erratum applies, put its number in the commit message, and note whether the
  workaround is implemented.

An undocumented deviation is possible, but it is the last hypothesis, not the first, and
it needs a repeatable measurement to support it.

## Rules

- Cite a section number for every register-level claim. No citation, no claim.
- Quote the manual's requirement before describing what the code does, not after.
- When the manual and the measurement disagree, re-check the revision and the errata
  before touching code.
- When the library and the manual disagree, the manual wins and the divergence goes in the
  commit message.
- Keep the electrical limits in view whenever you change drive strength, timing, gain, or
  a supply rail.
