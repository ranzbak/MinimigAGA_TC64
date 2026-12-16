# remote_button.tcl -- press the OpenAARS reset button over JTAG
# (minimig_openaars_top.v remote_bscan: BSCANE2 USER3, a 2-bit register;
# bit 0 holds the reset button down, bit 1 the old hard reset, gen_reset).
#
#   tools/vivado/viv -mode batch -nolog -nojournal -source tools/vivado/remote_button.tcl \
#       -tclargs <value> [<ms> <value> ...]
#
# e.g. "1 300 0" a short press, "1 4000 0" a 3 s hold, "2 100 0" a hard reset.
# The register keeps its value between runs.  The IDCODE is checked before
# USER3 is selected: a raw IR scan with a wrong length or value can hit
# JPROGRAM and blank the FPGA (vivado-lab-gotchas).

set IRLEN 6
set IR_IDCODE 09
set IR_USER3  22
# xc7a100t, the version nibble masked
set IDCODE_MASK 0FFFFFFF
set IDCODE_WANT 03631093

if {[llength $argv] < 1 || [llength $argv] % 2 != 1} {
    error "remote_button.tcl: -tclargs <value> \[<ms> <value> ...\]"
}
open_hw_manager
connect_hw_server
open_hw_target -jtag_mode on
run_state_hw_jtag RESET
run_state_hw_jtag IDLE

scan_ir_hw_jtag $IRLEN -tdi $IR_IDCODE
set id [scan_dr_hw_jtag 32 -tdi 00000000]
puts "=== IDCODE scan: '$id'"
if {![string is xdigit -strict $id] || [format %08X [expr {[scan $id %x] & [scan $IDCODE_MASK %x]}]] ne $IDCODE_WANT} {
    close_hw_target
    error "remote_button.tcl: IDCODE $id is not an xc7a100t alone on the chain: nothing sent"
}

proc remote_set {v} {
    global IRLEN IR_USER3
    if {$v < 0 || $v > 3} { error "remote_button.tcl: value $v: 0..3" }
    scan_ir_hw_jtag $IRLEN -tdi $IR_USER3
    set old [scan_dr_hw_jtag 2 -tdi [format %X $v]]
    run_state_hw_jtag IDLE
    puts "=== remote [clock format [clock seconds] -format %T]: $old -> $v"
}

remote_set [lindex $argv 0]
foreach {ms v} [lrange $argv 1 end] {
    after $ms
    remote_set $v
}
run_state_hw_jtag RESET
close_hw_target
