#!/usr/bin/env python3
"""Envelope tests. No hardware, no probe, no firmware.

These test the three invariants, not the experiment:
  - one window (the body is one child process)
  - restore on success, body failure, timeout and SIGTERM
  - before / observed / after printed

A real body talks to a probe. These bodies talk to a JSON file so the
envelope can be tested on any host.
"""

import json
import os
import signal
import subprocess
import sys
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BORROW = os.path.join(ROOT, "examples", "borrow", "borrow.py")
BODIES = os.path.join(ROOT, "examples", "borrow")

passed = 0
failed = 0


def check(name, condition, detail=""):
    global passed, failed
    if condition:
        passed += 1
        print(f"PASS {name}")
    else:
        failed += 1
        print(f"FAIL {name} {detail}")


def target_file(directory, values=None):
    path = os.path.join(directory, "target.json")
    with open(path, "w") as f:
        json.dump(values or {"0x100": 17, "0x104": 34}, f)
    return path


def run(target, body, timeout=1.0):
    cmd = [
        sys.executable, BORROW,
        "--target", target,
        "--touch", "0x100,0x104",
        "--body", os.path.join(BODIES, body),
        "--timeout", str(timeout),
    ]
    proc = subprocess.run(cmd, capture_output=True, text=True)
    records = [line for line in proc.stdout.splitlines() if line.startswith("{")]
    record = json.loads(records[-1]) if records else {}
    return proc.returncode, record


def main():
    with tempfile.TemporaryDirectory() as d:
        # 1. Success: the body changes a register, the envelope restores it.
        target = target_file(d)
        rc, rec = run(target, "body-ok.py")
        check("success exit 0", rc == 0, f"rc={rc}")
        check("success restored", rec.get("restored") is True, str(rec))
        check("success before==after", rec.get("before") == rec.get("after"), str(rec))
        check("success observed", rec.get("observed") == "0x42", str(rec))

        # 1b. A non-Python executable body: the docstring must be true.
        target = target_file(d)
        rc, rec = run(target, "body-shell.sh")
        check("shell body exit 0", rc == 0, f"rc={rc}")
        check("shell body observed", rec.get("observed") == "shell-ok", str(rec))

        # 1c. A write outside the declared set is reported.
        target = target_file(d)
        rc, rec = run(target, "body-undeclared.py")
        check("undeclared exit 3", rc == 3, f"rc={rc}")
        check("undeclared reported", "0x108" in rec.get("undeclared_writes", []), str(rec))
        check("undeclared not restored", rec.get("restored") is False, str(rec))

        # 1d. A forked child must not survive the window.
        target = target_file(d)
        rc, rec = run(target, "body-fork.py", timeout=0.5)
        time.sleep(1.2)
        check("fork timeout exit 124", rc == 124, f"rc={rc}")
        check("fork restored", rec.get("restored") is True, str(rec))
        check("fork no orphan", not os.path.exists(target + ".orphan"), target + ".orphan")

        # 2. Body failure: the body exits 7, the envelope still restores.
        target = target_file(d)
        rc, rec = run(target, "body-fail.py")
        check("failure exit 7", rc == 7, f"rc={rc}")
        check("failure restored", rec.get("restored") is True, str(rec))
        check("failure before==after", rec.get("before") == rec.get("after"), str(rec))

        # 3. Timeout: the body hangs, the envelope kills it and restores.
        target = target_file(d)
        rc, rec = run(target, "body-timeout.py", timeout=0.5)
        check("timeout exit 124", rc == 124, f"rc={rc}")
        check("timeout restored", rec.get("restored") is True, str(rec))
        check("timeout before==after", rec.get("before") == rec.get("after"), str(rec))

        # 4. Restore write fails: the envelope reports restored=false and exits 3.
        target = target_file(d)
        try:
            rc, rec = run(target, "body-restore-fails.py")
            check("restore-fail exit 3", rc == 3, f"rc={rc}")
            check("restore-fail reported", rec.get("restored") is False, str(rec))
            check("restore-fail error listed", len(rec.get("restore_errors", [])) > 0, str(rec))
        finally:
            os.chmod(target, 0o644)

        # 5. SIGTERM: the envelope restores when the host kills it.
        target = target_file(d)
        cmd = [
            sys.executable, BORROW,
            "--target", target,
            "--touch", "0x100,0x104",
            "--body", os.path.join(BODIES, "body-timeout.py"),
            "--timeout", "30",
        ]
        proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        time.sleep(0.5)
        proc.send_signal(signal.SIGTERM)
        out, _ = proc.communicate(timeout=5)
        records = [line for line in out.splitlines() if line.startswith("{")]
        rec = json.loads(records[-1]) if records else {}
        check("sigterm record", bool(records), out)
        check("sigterm restored", rec.get("restored") is True, str(rec))

    print(f"\n{passed} passed, {failed} failed")
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
