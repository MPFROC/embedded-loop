# Examples

Evidence and patterns, not an interface.

- `f103-jlink-openocd/` — one complete field session on an STM32F103C8T6 through a
  J-Link/OpenOCD: the gate, image identity, a seven-register ADC borrow, a deliberately
  failing body, and the SWD recovery that was needed when a generated `NOJTAG` write
  disabled the debug port.
- `borrow/` — a reference envelope and four bodies that fail in different ways. It exists
  to make the three invariants testable on a host with no probe.
- `commit-msg/` — the commit hook the protocol describes, and an installer. The hook is
  what turns "put the negative results in the commit" from advice into a record.

The body of a borrow is written for the board in front of you. Do not copy the Tcl body
into a different part and call it the contract; copy the envelope, then write the body.

Run the host-only tests:

```
python3 evals/test_envelope.py
```
