# Git protocol for the loop

Git is not here for backups. It is the only part of the loop's state that you cannot
misremember: it says what the code was, and therefore what a measurement is attached to.

Without it, "this fixed it" is unfalsifiable, and a measurement taken after a flash
cannot be attributed to any source state.

## Hard gate

Before the first flash of a session:

- `git rev-parse --is-inside-work-tree` succeeds;
- `git status --porcelain` is empty, **or** the only dirty paths are the files this
  experiment declares;
- the build directory and generated artefacts are ignored.

No repo → stop, run one baseline commit, then start the loop.

## Identity on the target

A measurement is only valid for one image. Make the image say which one it is:

- embed a build identity string (commit and dirty flag) in read-only data;
- keep the build timestamp beside it as a diagnostic, not as part of the identity;
- after flashing, read it back through the probe;
- compare with `git rev-parse --short HEAD` plus the dirty flag.

Build time is diagnostic, not identity. `__TIME__` makes every rebuild a different image:
a measurement on the 13:40 build is not literally the same image as the 13:45 build at the
same commit. Either make the identity deterministic (commit + dirty flag + build
configuration) and keep the timestamp beside it, or re-measure after every rebuild. Do not
call two different builds "the same image" because the commit matches.

The identity is the commit the image was built from, not necessarily HEAD at measurement
time. A docs-only or bench-only commit after the build makes HEAD differ while the image
is unchanged. Record the firmware commit in the measurement commit, or rebuild from HEAD
before the identity check.

If they differ, stop. You are measuring a different image than the one you think.

A measurement that is not attached to a commit is not data.

## Branch, commit, tag

```
main                     latest image that passed an acceptance measurement
exp/<id>-<slug>          one branch per experiment, one variable per branch
bench/<id>/pass|fail     tag; annotation holds the measured numbers
```

Commit message carries the verdict, because that is where the next session will look:

```
fix(adc): scan mapping off by one after refactor

Hypothesis H2 confirmed: DRDY flag cleared per channel instead of per scan.
Refuted: H1 flag timing (unchanged with 10x delay); H3 mux settling (identical at 10x settling).
Measured: 378 scans/s (was 121), 8/8 channels, zero dropped.
Experiment: E-014
```

The `Refuted:` line is not decoration. The expensive part of a debugging session is usually
the hypotheses that were eliminated, not the one that survived, and a later session will
happily re-run an eliminated experiment if nobody wrote it down. The commit is the only place
that is both portable and mechanically checkable, so that is where the negative results live.
Write `Refuted: none` when there were none.

Rules:

- `main` only accepts commits that carry an acceptance measurement.
- Tag annotation holds numbers, not adjectives: `PASS: 378 scans/s, 8/8 online, 0.100 W ±3%`.
- **MUST**: never rewrite history that carries measurements. No rebase, no hard reset. Undo
  with `revert` so the record stays readable.
- After a fix, the branch is merged or discarded explicitly. No orphan branches that
  encode half-forgotten attempts.

## Make it mechanical, or it will not happen

"Remember to write the measurement in the commit" is the same maintenance obligation as a
markdown ledger, just moved somewhere easier to skip. Git only becomes a reliable store when
it refuses an incomplete commit:

- a commit template with four required lines: hypothesis, `Refuted:`, `Measured:`, experiment id;
- a `commit-msg` hook that rejects a firmware-touching commit whose message lacks a
  `Measured:` or `Refuted:` line, an acceptance commit missing a tag, or a message containing
  bench instrumentation markers (`BENCH_`, `#region DEBUG`, a temporary test define);
- the tag annotation written by a script from the last acceptance measurement, not by hand.

The hook is the whole point. Without it, this file is advice; with it, the record exists
whether or not anyone remembers. Until the hook is installed in this repository, this
section is a specification, not an enforcement.

## The one file

`bench/findings.md`, append-only, one line per entry, created on the first finding:

```markdown
2026-11-17  ch5 amplifier reversed: output inverts, clips below 2.1 V. ch5 data before this date invalid.
2026-11-22  I2C SCL held low by a leaking bypass capacitor. I2C timing data before this date suspect.
2026-11-24  refuted: DAC threshold theory for PA7 glitch — identical output with slew VERY_HIGH.
```

It holds only what git and the code cannot: physical facts about the assembly, and refuted
hypotheses from experiments that produced no commit. Both can invalidate earlier measurements,
and invalidation is the reason the file exists.

Negative results from experiments that *did* produce a commit do not belong here — they go in
the commit's `Refuted:` line, where a hook enforces them and `git log --grep` finds them.

## What git does not cover

| Fact | Owner |
|---|---|
| what the code is | git |
| what is running on the board | embedded identity string, verified by probe |
| whether the board is assembled correctly | `bench/findings.md` |
| bench wiring, supply, temperature | the experiment in front of you; the number goes in the commit |

Never let a clean tree imply a correct board.
