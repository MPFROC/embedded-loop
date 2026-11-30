# Findings

2026-11-30  SWD: CubeMX `__HAL_AFIO_REMAP_SWJ_NOJTAG()` (SWJ_CFG=010) drops the
            SW-DP on this F103 clone after reset. BOOT0=1 + mass erase recovers.
            Any measurement before the SWJ override is from a target that could
            not be re-attached.
2026-11-30  ADC1 clock-gated: APB2ENR.ADC1EN=0, SR=0, DR=0. A 0 here is "no
            clock", not 0 V. Clock-gated ADC data before this date is invalid.
2026-11-30  F1 ADC: the first conversion after power-up is consistently low on
            this board (1502 vs 1868 on the 9b32ede build; 1581 vs 1820 on
            6d09bef). Discard the first conversion. EOC is cleared by reading
            DR (SR 0x12 -> 0x10).
