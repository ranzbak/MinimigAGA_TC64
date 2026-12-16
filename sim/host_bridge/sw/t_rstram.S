/* t_rstram: a reset in the middle of an SDRAM access.  The bench
 * (tb_host_bridge.v, TEST=t_rstram) pulls nReset low on the 3rd ram_req of
 * the run, while that access is open, and lets the program start again.  The
 * second run must get through 32 SDRAM store/load pairs: after the reset the
 * bridge's request to hostcache must be gone, or hostcache serves the stale
 * request, waits for it to drop, and the first new SDRAM access waits for an
 * ack forever (board 2026-12-16: a reset during disk activity hung the boot
 * ROM at its first SDRAM write).  Exit code: 0 or the failing pair. */
#include "hb.h"
#include "check.h"

    .text
    .globl main
main:
    li      s0, 0
    li      s1, 0x3000              /* SDRAM, as t_lanes */
    li      s2, 32
    li      t1, 0x5A000000
1:  addi    s0, s0, 1
    add     t2, t1, s0
    sw      t2, 0(s1)
    lw      t0, 0(s1)
    bne     t0, t2, fail
    addi    s1, s1, 64              /* a new cacheline: every load misses */
    bne     s0, s2, 1b
    li      a0, 0
    ret
fail:
    mv      a0, s0
    ret
