# Commit hooks

`commit-msg` enforces the commit record on firmware-touching commits:

```
fix(adc): scan mapping off by one after refactor

Hypothesis H2 confirmed: DRDY cleared per channel instead of per scan.
Refuted: H1 flag timing; H3 mux settling.
Measured: 378 scans/s (was 121), 8/8 channels, zero dropped.
Experiment: E-014
```

The subject line is the hypothesis. The hook requires `Measured:`, `Refuted:` and
`Experiment:`. `Refuted: none` is valid. Docs-only commits are exempt.

`pre-commit` rejects `BENCH_` and `#region DEBUG` in staged C/assembly. The split matters:
the message hook cannot see the diff, and the diff hook cannot see the message.

Tag annotation is not a hook job. `main only accepts commits with a measurement` and
`tag annotation holds numbers` belong to the release script or the human; `commit-msg`
cannot see tags.

Install:

```
examples/commit-msg/install.sh
```

`.git/hooks` is not cloned, so the installer is the mechanism. Test the matrix with:

```
bash evals/test_hook.sh
```
