# Intake

Ask first, verify second. The toolchain, the probe and the ports are environment facts:
they live on this machine, not in the repository. Reading code will never reveal them, and
guessing is expensive — a wrong build command produces an error that tells you nothing
about the project.

Intake is one message, not an interrogation. Detect what you can, propose an answer for
everything, and let the human correct you. **SHOULD** — a blank questionnaire wastes the
human's time and invites vague answers.

## Detect, propose, confirm, encode

```
detect   cheap local checks: preset files, compilers on PATH, connected probes, serial nodes
propose  one concrete answer per item, with the evidence you found
confirm  the human corrects the few that are wrong
encode   write it into the script or the code comment that will use it
```

Never present a blank checklist. "Which compiler?" is work for the human; "I found the
bundled toolchain at `/…/14.3.1+st.2` and a `Release` preset — use those?" is a decision.

## Checklist

| Item | Why the loop needs it | Detect | Ask |
|---|---|---|---|
| build command and preset | gate item 1 | preset files, `README`, CI config | which one is authoritative |
| toolchain absolute path | reproducible clean build | `which` compiler, vendor bundle dirs, IDE settings | is this the one, and does it override a system compiler? |
| output artifact (ELF) path | symbolising PC and variables | build tree | must be kept with the flashed image |
| flash command and verify step | gate item 2 | vendor tool, open probe | exact command, and how it reports success |
| probe type and serial | gate items 2–5 | `lsusb`, probe CLI list | which probe is mine; is an IDE holding it? |
| probe serial and device node on Linux | gate items 2–5 | `lsusb -v -d VID:PID \| grep iSerial`, `ls -l /dev/bus/usb/BBB/DDD`, `lsusb -t` | is this a local device or USB/IP, and can this user open it? |
| debug-port recovery path | gate 2 and 5 | none | boot-mode pin, connect-under-reset, or mass erase? |
| target config / device string | probe needs it to attach | probe CLI | exact target name for this part |
| register description file | naming registers | project or vendor dir | path, or "none" |
| serial console: port, baud, framing | the cheapest text channel | `/dev/ttyACM*`, `/dev/ttyUSB*` | which port, what baud, is it the same cable as the probe? |
| part number, silicon revision, package | gate item 6 | silkscreen, probe ID | confirm, do not infer from a similar part |
| documents: reference manual, errata, datasheet | gate item 6 | none | revisions, and where they are |
| power state right now | avoids measuring the wrong condition | none | which rails are on, what is connected |
| safety envelope | bounds every stimulus | none | max voltage/current, forbidden pins, the quiesce action |
| repository and branch policy | gate item 4 | `git status` | remote, default branch, anything uncommitted |
| permission for this session | may I reset, flash, drive? | none | what is allowed right now |

Take the values **this build actually runs at** — baud, framing, timer periods — from the code
that sets them, not from a document that describes them. That is an implementation fact.
What the hardware *permits* is a spec fact and comes from the manual
(`references/spec.md`); do not confuse the two, and when they disagree, say which one you
are quoting.

If `lsusb` sees the probe but the debug tool says no probe, the transport question is not
answered. Check the device-node permission and whether the device sits on `vhci_hcd`
(USB/IP) before touching the target.

## Record as an executable, not as a document

Nothing in the toolchain needs a file beside it. Put each answer where it acts:

| Answer | Home |
|---|---|
| build command, preset, toolchain path | `build.sh`, or the preset itself |
| flash command, verify step, artifact path | `flash.sh` |
| probe serial, interface, speed, target config | defaults inside `flash.sh` and `attach.sh` |
| console port and baud | default inside the read script |
| part, silicon revision, document revisions | header comment of the board configuration file |
| safety envelope, forbidden pins, quiesce action | header comment of the code that enforces the limits |
| permission for this session | the conversation — never a file |

The script is used, so it cannot drift; a table beside it is read once and then trusted. If an
answer has no home in a script or a comment, it is probably not needed.

Authorisation is deliberately absent from this list. It is granted in conversation, holds for
the session, and is asked again after a compaction. A stored permission is a permission nobody
can audit.

## On resume

Do not re-read a document; run the pre-flight. If the environment changed, it fails loudly and
names which item changed — which is more than a written record can do.

Do not re-ask the stable items. Being asked the same question every session is how a checklist
gets ignored. Re-ask only what the pre-flight or the human says has changed.

## Pre-flight, before every measurement batch

Not every session, every batch. Re-read the probe serial and the console path and compare
with the record. One command, and it is the difference between measuring this board and
measuring whatever attached.

```
probe serial == recorded ?  console path == recorded ?  target voltage as expected ?
```

On a virtualised or remote host (USB pass-through, VM, hub) expect the device to detach and
return with a different bus path, and expect the console index to move. Pin by serial and
by-id, never by index. Details and remedies: `references/transport.md`.

## When the human does not know

Mark it unknown and name the gate item it blocks:

```
unknown: silicon revision → gate 6 limited; register-level work blocked
unknown: flash verify step → gate 2 unverified; proceeding read-only
```

Do not fill an unknown with a plausible default. Proceed only as far as the confirmed
items allow, and say which one is limiting.
