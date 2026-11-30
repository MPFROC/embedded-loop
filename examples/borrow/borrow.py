#!/usr/bin/env python3
"""Reference borrow envelope. This is an example, not an interface.

The contract is three invariants:
  - one window: the body runs as one child process group
  - restore on every path, including failure and timeout
  - print before / observed / after

The body is any executable with a shebang and the executable bit, or a Python
file. It gets:
  BORROW_TARGET   path to a JSON register file (the fake backend here)
  BORROW_OUT      path to write its observation (one line)

A real body talks to the probe; the JSON file exists so the envelope can be
tested without hardware. Write your own envelope if this one does not fit.
"""

import argparse
import json
import os
import shlex
import signal
import subprocess
import sys
import tempfile


class JsonTarget:
    """A fake target: a JSON object of {hex_address: value}."""

    def __init__(self, path):
        self.path = path

    def _load(self):
        with open(self.path) as f:
            return json.load(f)

    def read(self, addr):
        return int(self._load().get(hex(addr), 0))

    def read_all(self):
        return {key: int(value) for key, value in self._load().items()}

    def write(self, addr, value):
        data = self._load()
        data[hex(addr)] = int(value)
        with open(self.path, "w") as f:
            json.dump(data, f, sort_keys=True)


def _terminate(signum, _frame):
    # Turn SIGTERM/SIGINT into an exception so the finally block restores.
    raise SystemExit(128 + signum)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--target", required=True, help="JSON register file")
    p.add_argument("--touch", required=True, help="comma-separated addresses")
    p.add_argument("--body", required=True, help="executable body, or a .py file")
    p.add_argument("--interpreter", default=None,
                   help="command prefix, e.g. 'tclsh' or 'bash'")
    p.add_argument("--timeout", type=float, default=2.0)
    args = p.parse_args()

    touch = [int(x, 0) for x in args.touch.split(",")]
    target = JsonTarget(args.target)

    signal.signal(signal.SIGTERM, _terminate)
    signal.signal(signal.SIGINT, _terminate)

    before = {hex(a): target.read(a) for a in touch}
    before_all = target.read_all()

    fd, observed_path = tempfile.mkstemp(prefix="borrow-observed-")
    os.close(fd)

    env = os.environ.copy()
    env["BORROW_TARGET"] = args.target
    env["BORROW_OUT"] = observed_path

    if args.interpreter:
        cmd = shlex.split(args.interpreter) + [args.body]
    elif os.access(args.body, os.X_OK):
        cmd = [args.body]
    else:
        cmd = [sys.executable, args.body]

    # A new session means a body that forks cannot leave the probe held by an
    # orphan after the envelope kills the window.
    proc = subprocess.Popen(cmd, env=env, start_new_session=True)

    def kill_group():
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass

    timed_out = False
    rc = None

    try:
        try:
            rc = proc.wait(timeout=args.timeout)
        except subprocess.TimeoutExpired:
            timed_out = True
            kill_group()
            rc = proc.wait()
    finally:
        # The window closes here, on success, failure, timeout and signal.
        if proc.poll() is None:
            kill_group()
            proc.wait()

        try:
            mid_all = target.read_all()
        except Exception:
            mid_all = {}

        restore_errors = []
        for addr in reversed(touch):
            try:
                target.write(addr, int(before[hex(addr)]))
            except Exception as exc:  # keep restoring the rest
                restore_errors.append(f"{hex(addr)}: {exc}")

        after = {}
        for addr in touch:
            try:
                after[hex(addr)] = target.read(addr)
            except Exception as exc:
                after[hex(addr)] = f"read failed: {exc}"

        try:
            after_all = target.read_all()
        except Exception:
            after_all = {}

        # The declared set is the restore set. Anything else the body changed
        # is reported, even if it later wrote the old value back.
        undeclared = []
        for key, value in before_all.items():
            if key in mid_all and mid_all[key] != value and int(key, 0) not in touch:
                undeclared.append(key)
        for key in mid_all:
            if key not in before_all and int(key, 0) not in touch:
                undeclared.append(key)

        observed = None
        if os.path.exists(observed_path):
            with open(observed_path) as f:
                observed = f.read().strip() or None
            os.unlink(observed_path)

        restored = after == before and not restore_errors and after_all == before_all
        record = {
            "before": before,
            "observed": observed,
            "after": after,
            "restored": restored,
            "undeclared_writes": sorted(set(undeclared)),
            "body_exit": rc,
            "timed_out": timed_out,
            "restore_errors": restore_errors,
        }
        print(json.dumps(record, sort_keys=True))

        if not restored or undeclared:
            return 3
        if timed_out:
            return 124
        return 0 if rc == 0 else (rc if rc > 0 else 128 - rc)


if __name__ == "__main__":
    sys.exit(main())
