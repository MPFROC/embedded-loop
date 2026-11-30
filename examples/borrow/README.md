# Reference envelope

`borrow.py` is one way to enforce the three invariants on a host with no probe:

1. the body runs as one child process (one window);
2. the touched registers are restored on success, body failure, timeout and SIGTERM;
3. the command prints `before`, `observed`, `after`, `restored`.

It is deliberately not an interface. The body is any executable; in a real session it is
a Tcl/Python/GDB script that talks to the probe. Here it talks to a JSON file so the
envelope can be tested on any host.

## Run it

```
python3 - <<'EOF'
import json
json.dump({"0x100": 17, "0x104": 34}, open("/tmp/target.json", "w"))
EOF

python3 borrow.py --target /tmp/target.json --touch 0x100,0x104 \
  --body body-ok.py --timeout 2
```

Output is one JSON line:

```
{"after": {"0x100": 17, "0x104": 34}, "before": {"0x100": 17, "0x104": 34},
 "body_exit": 0, "observed": "0x42", "restored": true, ...}
```

## The bodies

| Body | What it proves |
|---|---|
| `body-ok.py` | success restores and prints the observation |
| `body-fail.py` | a non-zero body exit still restores; the exit code survives |
| `body-timeout.py` | a hung body is killed and the target is restored |
| `body-restore-fails.py` | a restore write that fails is reported, exit 3 |
| `body-shell.sh` | a non-Python executable body runs (the docstring is true) |
| `body-undeclared.py` | a write outside `--touch` is reported, exit 3 |
| `body-fork.py` | a forked child dies with the process group |

`evals/test_envelope.py` runs all of them, plus SIGTERM, and checks 23 assertions. It needs
no probe and no firmware.

The envelope diffs the whole target before and after. A write outside `--touch` shows up as
`undeclared_writes` and exits 3. On a real target the debugger's writes are not visible to
the envelope; the declared set is the restore set, and anything else is a declared
intervention, not a borrow.

A non-Python body needs a shebang and the executable bit, or pass
`--interpreter "tclsh"` (or `bash`, `python3`) as the command prefix.

## What not to copy

Do not copy the `--touch` / `--target` shape into a fixed borrow CLI and call it the
contract. The contract is the three invariants. The envelope is replaceable; the body is
yours to write for the part in front of you.
