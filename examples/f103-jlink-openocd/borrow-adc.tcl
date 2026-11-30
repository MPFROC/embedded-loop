# E-003: borrow ADC1 to read the internal temperature sensor.
# Envelope: read every touched register, restore on every path, read back.
# The firmware never uses ADC1 or RCC_CFGR at runtime, so this is init-only state.

set RCC_CFGR     0x40021004
set RCC_APB2ENR  0x40021018
set ADC1_SR      0x40012400
set ADC1_CR1     0x40012404
set ADC1_CR2     0x40012408
set ADC1_SMPR2   0x40012410
set ADC1_SQR1    0x4001242C
set ADC1_SQR3    0x40012434
set ADC1_DR      0x4001244C

proc rd32 {addr} {
    mem2array a 32 $addr 1
    return $a(0)
}
proc wr32 {addr val} {
    mww $addr $val
}
proc hex32 {v} {
    return [format "0x%08x" $v]
}

set before_cfgr  [rd32 $RCC_CFGR]
set before_apb2  [rd32 $RCC_APB2ENR]
set before_cr1   [rd32 $ADC1_CR1]
set before_cr2   [rd32 $ADC1_CR2]
set before_smpr2 [rd32 $ADC1_SMPR2]
set before_sqr1  [rd32 $ADC1_SQR1]
set before_sqr3  [rd32 $ADC1_SQR3]

set err ""
set raw -1
set dummy -1
set sr_before -1
set sr_after -1

if {[catch {
    # ADC1 clock on, ADCPRE = PCLK2/6 = 12 MHz (max 14 MHz)
    wr32 $RCC_APB2ENR [expr {$before_apb2 | (1 << 9)}]
    wr32 $RCC_CFGR [expr {($before_cfgr & ~(3 << 14)) | (2 << 14)}]

    # one regular conversion, channel 16 (temperature), 239.5 cycles
    wr32 $ADC1_CR1 0
    wr32 $ADC1_SMPR2 [expr {($before_smpr2 & ~(7 << 18)) | (7 << 18)}]
    wr32 $ADC1_SQR1 0
    wr32 $ADC1_SQR3 16
    wr32 $ADC1_CR2 [expr {(1 << 23) | (1 << 0)}]   ;# TSVREFE | ADON
    sleep 1                                         ;# tSTAB

    # dummy conversion, discarded: a second write of ADON starts it
    wr32 $ADC1_CR2 [expr {(1 << 23) | (1 << 0)}]
    set sr 0
    for {set i 0} {$i < 100} {incr i} {
        set sr [rd32 $ADC1_SR]
        if {$sr & 2} { break }
        sleep 1
    }
    if {!($sr & 2)} { error "EOC timeout (SR=[hex32 $sr])" }
    set dummy [rd32 $ADC1_DR]

    # real conversion: second ADON write, TSVREFE already set
    wr32 $ADC1_CR2 [expr {(1 << 23) | (1 << 0)}]
    set sr 0
    for {set i 0} {$i < 100} {incr i} {
        set sr [rd32 $ADC1_SR]
        if {$sr & 2} { break }
        sleep 1
    }
    if {!($sr & 2)} { error "EOC timeout (SR=[hex32 $sr])" }
    set sr_before [rd32 $ADC1_SR]
    set raw [rd32 $ADC1_DR]
    set sr_after [rd32 $ADC1_SR]
} err]} {
    echo "MEASURE FAILED: $err"
}

# restore on every path, then verify
wr32 $ADC1_CR2    $before_cr2
wr32 $ADC1_SQR3   $before_sqr3
wr32 $ADC1_SQR1   $before_sqr1
wr32 $ADC1_SMPR2  $before_smpr2
wr32 $ADC1_CR1    $before_cr1
wr32 $RCC_CFGR    $before_cfgr
wr32 $RCC_APB2ENR $before_apb2

set after_cr2    [rd32 $ADC1_CR2]
set after_sqr3   [rd32 $ADC1_SQR3]
set after_sqr1   [rd32 $ADC1_SQR1]
set after_smpr2  [rd32 $ADC1_SMPR2]
set after_cr1    [rd32 $ADC1_CR1]
set after_cfgr   [rd32 $RCC_CFGR]
set after_apb2   [rd32 $RCC_APB2ENR]

set restored [expr {
    $after_cr2 == $before_cr2 && $after_sqr3 == $before_sqr3 &&
    $after_sqr1 == $before_sqr1 && $after_smpr2 == $before_smpr2 &&
    $after_cr1 == $before_cr1 && $after_cfgr == $before_cfgr &&
    $after_apb2 == $before_apb2
}]

if {$raw >= 0} {
    set vdda 3.3
    set vsense [expr {double($raw) * $vdda / 4095.0}]
    set temp [expr {25.0 + (1.43 - $vsense) / 0.0043}]
    echo [format "BORROW raw=%d dummy=%d vsense=%.3fV temp=%.1fC restored=%s" $raw $dummy $vsense $temp $restored]
    echo [format "EOC sr_before_dr=%s sr_after_dr=%s" [hex32 $sr_before] [hex32 $sr_after]]
} else {
    echo [format "BORROW raw=none dummy=%d restored=%s" $dummy $restored]
}
echo [format "BEFORE cfgr=%s apb2=%s cr1=%s cr2=%s smpr2=%s sqr1=%s sqr3=%s" [hex32 $before_cfgr] [hex32 $before_apb2] [hex32 $before_cr1] [hex32 $before_cr2] [hex32 $before_smpr2] [hex32 $before_sqr1] [hex32 $before_sqr3]]
echo [format "AFTER  cfgr=%s apb2=%s cr1=%s cr2=%s smpr2=%s sqr1=%s sqr3=%s" [hex32 $after_cfgr] [hex32 $after_apb2] [hex32 $after_cr1] [hex32 $after_cr2] [hex32 $after_smpr2] [hex32 $after_sqr1] [hex32 $after_sqr3]]
