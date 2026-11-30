# Evals

Host-only tests for the borrow envelope. No probe, no firmware, no board.

```
python3 evals/test_envelope.py
```

They test the three invariants, not the experiment:

- one window: the body is one child process;
- restore on success, body failure, timeout and SIGTERM;
- before / observed / after printed, and `restored` is a readback.

The bodies are in `examples/borrow/`. The restore-failure body chmods the target read-only
so the envelope must report `restored=false` and exit 3. The undeclared body writes outside
`--touch`; the envelope diffs the whole target and reports `undeclared_writes`. The fork
body proves the process group is killed, not just the direct child.

This is a pre-check, not a hardware attestation. It proves the envelope holds; it does not
prove a measurement on a board. The field session in `examples/f103-jlink-openocd/` is the
hardware side.
