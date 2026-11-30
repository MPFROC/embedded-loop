# Transport: the link between the tool and the target

The triage order starts here, not at "is it plugged in". Before the target can be wrong,
the path from the tool to the target has to be stable and identified. This is the layer that
breaks most often and the most dangerous one to misdiagnose, because a transport fault looks
exactly like a target fault.

## This layer exists on every host

Do not read this file as a description of one setup. The layer is universal; only the
failure mode and the owner change. Establish which arrangement you are on before proposing
a fix, because the remedy belongs to a different machine in each row.

| Arrangement | Typical failure | Owner |
|---|---|---|
| native Linux | group membership, device-node permissions, a stale udev rule, a port held by another process | the local user, sometimes root |
| Windows with WSL | the device is not passed through, or returns on a different bus path after re-plug or suspend | the Windows side, via pass-through tooling |
| virtual machine | the host's USB filter table drops the device, or passes a different one | whoever owns the hypervisor |
| remote or network probe | the remote server is not running, the port is firewalled, the session is stale | whoever owns the remote host |
| native Windows or macOS | driver binding, permission prompts, a vendor tool holding the probe | the local user |

Native Linux is the quietest of these: once the udev rule and the group are right, the device
does not move. That makes it easier to run, and it makes a permission problem harder to
recognise, because nothing ever worked intermittently — it simply never worked.

Two consequences that hold everywhere:

- never key a rule or a path to a bus location or an index; key it to vendor, product and
  serial;
- always keep the "which machine owns this fix" mapping in the attach script itself, not in a
  document beside it.

## The two questions, in this order

```
1. Can the host see the probe?
   no  → L0 transport. A human fixes it. Stop measuring.
   yes ↓
2. Can the probe see the chip?  (IDCODE, target voltage, halt)
   no  → L1 link: wiring, power, reset line, SWD pins. A human fixes it,
         you localise it.
   yes ↓
3. L2 and below: rails, configuration, library, code, specification.
```

Never let question 1 and question 2 share an answer. "Cannot connect" is not a diagnosis.

## When the probe is present but the tool says it is not

On Linux the two commonest false negatives are a permission problem and a USB/IP
session. Both are transport, and both look like "no probe".

```
lsusb -d 1366:0105                      # J-Link example; use your VID:PID
lsusb -v -d 1366:0105 | grep iSerial    # the serial, for the intake record
lsusb -t                                # vhci_hcd means USB/IP, not a local port
ls -l /dev/bus/usb/BBB/DDD              # root-only node: the tool cannot open it
pgrep -a udev; ls /run/udev/control     # no udev: the rule you wrote is inert
```

- `pyocd list` prints "No available debug probes" both when no probe is attached and
  when the device node is root-only. It is not an answer to question 1.
- If `lsusb -t` shows `vhci_hcd`, the device is remote. A rule on this host cannot
  fix a stale session; re-attach on the host that owns the USB/IP server, then
  re-read the serial and the device node.
- A udev rule is a file, not a fix. Verify it by opening the device, not by checking
  that the file exists. On a host without udev, use a one-time ownership/permission
  fix for the session and record it as an intervention.
- Probe serial selection is driver-specific. OpenOCD's J-Link driver takes
  `jlink serial <serial>`; `adapter serial` is not implemented by every driver.
  The invariant is the one that matters: a wrong serial must fail, and the serial
  must be the one recorded at intake.

## L0 signals

Any of these means transport, not firmware:

- the probe does not appear in the host's USB enumeration;
- the device node or bus path changed since intake;
- permission denied on the device, or the group/udev rule no longer matches;
- the probe is visible but held by another process (an IDE, a vendor tool, a previous
  session that did not exit);
- two probes present and the serial number is not the one recorded;
- attach succeeds, then the device disappears mid-session;
- errors that name the USB layer, not the target: no device, bulk write failed, pipe
  error, LIBUSB error codes, "no device found".

Re-attachment is routine wherever the device is not directly and permanently wired to the
running kernel: USB/IP pass-through, a VM, a hub that re-enumerates, a dock. Treat it as an
expected hazard of that environment rather than a mystery: verify identity before each
measurement batch, and expect it to happen more than once a session.

On a native host the same layer fails differently and, in a way, more annoyingly: not
intermittently, but permanently — a device that never appears because of a group, a rule, or
a driver binding. Nothing that "used to work" is broken, so the usual "it worked earlier"
instinct is actively misleading.

## Identity is the anchor

Recorded at intake: probe type, serial number, interface, speed, target config.

**MUST**: pin by serial and vendor/product, not by bus path or device node — bus paths and
`tty` indices are not stable across re-attach.

**MUST**: if the serial changed, this session's measurement chain is broken. Stop. Do not
continue with the new probe, and do not merge the results.

**SHOULD**: prefer a stable console path (by-id, by-path) over an index, and re-read the
serial before a measurement batch and after any re-attach.

## Retry policy

Retrying is allowed only when it is safe, and it is usually not:

| Allowed | Not allowed |
|---|---|
| re-attach the same serial, then re-read IDCODE | retry the whole experiment |
| retry a read that is idempotent | retry a write, a flash, or a stimulus |
| retry after the human confirms the attach | retry on silence |
| report the retries | hide the retries from the record |

A retry that succeeds against a different serial is a wrong result, not a lucky one.

## A flash can end in a probe that no longer answers

`program ... verify` and `reset` are separate operations. A reset step that returns
`DP initialisation failed`, followed by `cannot read IDR` on the next attach, is not a
failed flash: verify passed. Re-attach and read DPIDR before concluding the target is
dead.

If the probe worked before the flash and not after, and the part has a boot mode pin,
boot the system loader (BOOT0=1 on STM32F1) and try again. If the DP answers there, the
firmware disabled the debug port; the recovery is a mass erase from the loader, not
another reset. A generated `NOJTAG`/`SWJ_CFG=010` write can do this on a clone even
though the family manual says it keeps SWD.

No recovery path, no flash. The boot mode pin, connect-under-reset, or a mass erase is
a precondition, not a trick to find after the probe is gone.

## Authorization: who executes a host action

The decision belongs to the human. The execution does not have to.

| Mode | Who executes | Who decides | Lifetime |
|---|---|---|---|
| not authorised | human | human | — |
| per-action | you, this one action | human | this action only |
| session | you | human | until the session ends; ask again after a compaction |

Authorisation lives in the conversation, not on disk. Losing it costs one question; storing it
wrong costs a measurement on the wrong target.

When you are authorised to execute, run it as a named delegation:

1. state the exact command and the machine it runs on, before running it;
2. run the smallest action that fixes the failed layer — attach the device, not "reset the
   host";
3. verify: serial matches the intake record, IDCODE reads, target voltage as expected;
4. report the action and the outcome in the conversation; the command output is the record;
5. if verification does not pass, stop and hand it back. Do not try a second variant.

Never delegated, even with session authorisation:

- accepting a different serial, or a device that merely attaches;
- changing host settings, rebooting the host, reinstalling drivers or rules;
- widening scope: a permanent fix is a separate decision from an attach;
- storing credentials anywhere in the repository. Record the permission, not the password.

## Agent duties regardless of mode

- detect which question failed and say so with evidence: enumeration output, serial, error text;
- stop the loop instead of degrading it;
- name the layer, the machine, and the exact remedy;
- verify afterwards, whoever executed it;
- record the occurrence, its frequency, and the workaround.

## Never, authorised or not

- accept a different serial and continue;
- switch the target config to whatever attaches;
- re-run a flash to "see if it helps";
- edit code because the target "stopped responding" before the link is proven healthy.

These are not permission problems. They are ways of measuring a different system.

## Remedy sheet to hand over

First establish which half is broken, because they need different privileges on different
machines:

| Symptom | Broken half | Needs |
|---|---|---|
| probe absent from enumeration | pass-through attach (host side) | host user rights, not root on the target side |
| probe present, open fails with permission denied | device node permissions | root or a udev rule on the host that owns the USB device |
| probe present, opens, wrong serial | attached to the wrong device | re-attach the right bus id, then re-verify |
| probe disappears mid-session | host power management or hub re-enumeration | host policy change, outside the session |

A root password on the Linux side does not fix the first row, and an attach does not fix the
second. Say which row applies before proposing a fix.

Then state the platform and the exact command, for example:

```
HOST: Windows + WSL, probe passed through with usbipd
SYMPTOM: probe not present in WSL after re-plug / reboot
CHECK: usbipd list            (Windows)   → is the device still shared, same busid?
       lsusb                  (WSL)       → is it attached to this distro?
FIX:   usbipd attach --wsl --busid <busid>
PERMANENT (pick one):
  - bind the udev rule to vendor:product + serial, not to the bus path
  - attach on session start and verify serial before the first measurement
  - stop the hub / host from selective-suspending the probe
VERIFY: serial matches intake, IDCODE reads, target voltage reads as expected
```

Give the remedy for the layer that failed, at the machine that owns it. A fix that requires
administrator rights on the host is a human action even when it is one line.

## A recurring hazard belongs in a script

An environment that re-attaches often is not a one-off, and documenting it does not fix it.
The next session will not read a note; it will run the same commands and hit the same wall.

Put the recovery where it acts:

```bash
#!/usr/bin/env bash
# attach.sh — makes the probe present and proves the link, or exits non-zero
set -euo pipefail
SERIAL="${JLINK_SERIAL:-0123456789}"          # the one recorded at intake
BUSID="${USBIPD_BUSID:-2-1}"
TARGET="${TARGET_CFG:-target/stm32g0x.cfg}"   # this exact part, not a family default
LOG="$(mktemp)"

# 1. is any probe present at all? (on a native host the device does not move)
if ! lsusb | grep -qi segger; then
    usbipd.exe attach --wsl --busid "$BUSID"
    sleep 1
fi

# 2. is it this probe, and can it see the chip?
#    OpenOCD's jlink driver uses `jlink serial`; `adapter serial` is not
#    implemented by every driver. A wrong serial must fail here.
if ! openocd -f interface/jlink.cfg -c "transport select swd" \
        -c "jlink serial $SERIAL" -f "$TARGET" \
        -c "init" -c "halt" -c "reg pc" -c "resume" -c "shutdown" >"$LOG" 2>&1; then
    echo "link not proven, see $LOG"; exit 1
fi
grep -q "pc: 0x" "$LOG" || { echo "link not proven, see $LOG"; exit 1; }
echo "link proven: $SERIAL"
```

Reading the serial back depends on what your probe CLI prints; compare it with the recorded
value whichever way the tool exposes it.

Three properties that make this better than a note:

- the recovery and the verification are the same command, so they cannot drift apart;
- a wrong probe is a hard failure, not a possibility the next session has to remember;
- the default serial lives inside the script, so nobody retypes it.

If the underlying host behaviour gets fixed properly, delete the retry branch. Until then the
tax is paid automatically instead of being rediscovered every session.
