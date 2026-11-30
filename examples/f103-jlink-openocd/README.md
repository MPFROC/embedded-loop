# STM32F103C8T6 + J-Link over USB/IP

One field session, kept because the numbers are the argument. It is not a board support
package and it is not an interface.

## Bench

| Item | Value |
|---|---|
| Target | STM32F103C8T6, Cortex-M3 r2p1, 64 KB flash, 20 KB RAM |
| Probe | SEGGER J-Link OB-Mini Plus, serial `000063728956` |
| Target voltage | 3.300 V |
| Host path | J-Link attached through USB/IP (`vhci_hcd`), OpenOCD 0.11.0 |
| Project | CubeMX + CMake, Debug preset, USB CDC |
| Documents | RM0008 Rev 21, DS5319, PM0056, PM0075 |

## What happened

1. Clean build: `build.sh` → 30,892 B flash, 6,496 B RAM.
2. Flash: `flash.sh` → `Verified OK`.
3. The post-flash `reset` returned `DP initialisation failed`; the next attach could not
   read IDR. The J-Link still reported VTarget 3.300 V. Re-attaching the J-Link changed the
   device number but did not restore the DP.
4. `BOOT0=1` (system loader) restored the DP immediately: `DPIDR 0x1ba01477`, PC
   `0x1FFFF3B2`. The option bytes read `0xFFFF5AA5` (RDP `0xA5`, level 0), so it was not
   read protection.
5. Mass erase from the loader, then a single-variable fix: re-assert
   `__HAL_AFIO_REMAP_SWJ_ENABLE()` in `USER CODE MspInit 1`, after the generated
   `__HAL_AFIO_REMAP_SWJ_NOJTAG()`. The generated call sets `SWJ_CFG=010`; on this clone
   that drops the SW-DP. After the override, `AFIO_MAPR=0x00000000` and SWD survives reset.
6. README-visible consequence: flash is not reset. Verify first, then re-attach and read
   DPIDR. A firmware that disables its own debug port looks exactly like a dead probe.

## Identity

The image embeds `EL:<commit>:<dirty>` in `.rodata`, and a separate build-time string:

```
0x080076dc: 45 4c 3a 36 64 30 39 62 65 66 3a 30 00   EL:6d09bef:0
0x080076ec: 4e 6f 76 20 33 30 20 32 30 32 36 20 31 33 3a 34 35 3a 33 31 00
```

Build time is diagnostic, not identity: it changes on every rebuild. The identity is the
firmware commit plus the dirty flag.

## The ADC borrow

Question: what does the internal temperature sensor read? The firmware never uses ADC1, and
`RCC_CFGR` is init-only, so the seven touched registers are safe to borrow. The body is
`borrow-adc.tcl`; the deliberately failing body is `borrow-adc-fail.tcl`.

```
BORROW raw=1820 dummy=1581 vsense=1.467V temp=16.5C restored=1
EOC sr_before_dr=0x00000012 sr_after_dr=0x00000010
BEFORE cfgr=0x001d040a apb2=0x00000035 cr1=0x00000000 cr2=0x00000000 smpr2=0x00000000 sqr1=0x00000000 sqr3=0x00000000
AFTER  cfgr=0x001d040a apb2=0x00000035 cr1=0x00000000 cr2=0x00000000 smpr2=0x00000000 sqr1=0x00000000 sqr3=0x00000000
```

```
MEASURE FAILED: EOC timeout (SR=0x00000000)
BORROW raw=none dummy=-1 restored=1
```

What the run established:

- The clock-gated read is not a measurement: with `APB2ENR.ADC1EN=0`, `SR=0` and `DR=0`,
  while a real conversion later returned 1820 counts. The 0 was "no clock", not 0 V.
- The F1 ADC starts on the **second** write of `ADON` (RM0008 §11.3.1, §11.13.3).
  `SWSTART` alone timed out with `EOC=0`.
- The first conversion after power-up is consistently low on this board: 1502 vs 1868 on
  one build, 1581 vs 1820 on the next. Discard it and verify; do not assume a fixed offset.
- Reading `DR` clears EOC: `SR` went `0x12 → 0x10`.
- Restore is a readback: both the success and the timeout printed `restored=1`, and all
  seven registers matched before and after.
- After the restore `catch` fix, a re-run read raw=1897 / dummy=1617 and printed
  `restored=1`; the failure body still timed out with `restored=1`.
- The temperature is the weakest part: `DS5319` Table 51 gives V25 = 1.34–1.52 V and
  4.0–4.6 mV/°C. The two runs computed 7.5 °C and 16.5 °C at the same bench temperature.
  Report `raw`, the assumed Vdda and the constants, not an absolute °C.

## Other observations

- Halt freezes the loop: `g_loop_count` read `0xD0` twice across a 1.2 s halt, then `0xD3`
  after resume.
- A `.bss` counter read at the reset vector is uninitialized RAM: `0x7e9dd9b7` before
  startup, `0x10` after the loop ran.
- PC samples symbolized to `HAL_Delay`, `HAL_GetTick` and `USBD_LL_Transmit`.

## Files

- `build.sh`, `flash.sh`, `attach.sh` — the commands that ran, with the serial and target
  config as defaults. Adapt the paths; keep the serial.
- `identify.sh` — reads `g_build_identity` back and compares it with the firmware commit;
  pass `EL:<firmware-commit>:0` when HEAD is a bench-only commit after the build.
- `borrow-adc.tcl`, `borrow-adc-fail.tcl` — the bodies. Copy the envelope, not the
  register values.
- `findings.md` — the physical facts that can invalidate earlier measurements.

`attach.sh` asserts DPIDR and a 3.0–3.6 V target before it calls the link proven. The last
run printed:

```
link proven: serial=000063728956 dpidr=0x1ba01477 vtarget=3.300V
identity ok: EL:6d09bef:0
```

`jlink serial` is specific to OpenOCD's J-Link driver; another driver will use another
flag. The invariant is the one in `references/transport.md`: a wrong serial must fail.
