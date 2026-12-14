# Write a bitstream to the core board's configuration flash over JTAG, verify
# it, and boot the FPGA from it:
#   BOARD=<as for the build> tools/vivado/viv -mode batch -nolog -nojournal \
#       -source tools/vivado/flash.tcl -tclargs <bitstream> [<Vivado flash part> <size in MB>]
# The flash part comes from BOARD (doc/building.md, "Choose the board"); give
# part and size only for a board with another flash chip.  The .mcs is
# written next to the bitstream.
set board [expr {[info exists ::env(BOARD)] && $::env(BOARD) ne "" ? $::env(BOARD) : "qmtech"}]
# both confirmed on the boards (2026-12-14)
set board_flash {
    qmtech             {mt25ql128-spi-x1_x2_x4 16}
    qmtech-aars-v4     {mt25ql128-spi-x1_x2_x4 16}
    qmtech-v01         {n25q64-3.3v-spi-x1_x2_x4 8}
    qmtech-v01-aars-v4 {n25q64-3.3v-spi-x1_x2_x4 8}
}
switch [llength $argv] {
    1 {
        if {![dict exists $board_flash $board]} {
            error "flash.tcl: BOARD='$board': must be one of [dict keys $board_flash], or pass part and size"
        }
        set bit [lindex $argv 0]
        lassign [dict get $board_flash $board] part size
    }
    3 { lassign $argv bit part size }
    default { error "usage: flash.tcl <bitstream> \[<Vivado flash part> <flash size in MB>\]" }
}
puts "=== flash.tcl: BOARD $board, flash $part, $size MB ==="
if {![file exists $bit]} { error "no bitstream $bit" }
set mcs [file rootname $bit].mcs
write_cfgmem -force -format mcs -size $size -interface SPIx4 \
    -loadbit "up 0x00000000 $bit" -file $mcs
set cfgpart [lindex [get_cfgmem_parts $part] 0]
if {$cfgpart eq ""} { error "no flash part '$part' in this Vivado" }
open_hw_manager
connect_hw_server -allow_non_jtag
open_hw_target
set dev [lindex [get_hw_devices xc7a100t*] 0]
current_hw_device $dev
refresh_hw_device -update_hw_probes false $dev
create_hw_cfgmem -hw_device $dev $cfgpart
set mem [get_property PROGRAM.HW_CFGMEM $dev]
set_property PROGRAM.FILES [list $mcs] $mem
set_property PROGRAM.ADDRESS_RANGE use_file $mem
set_property PROGRAM.UNUSED_PIN_TERMINATION pull-none $mem
set_property PROGRAM.BLANK_CHECK 0 $mem
set_property PROGRAM.ERASE 1 $mem
set_property PROGRAM.CFG_PROGRAM 1 $mem
set_property PROGRAM.VERIFY 1 $mem
set_property PROGRAM.CHECKSUM 0 $mem
# the flash is written through Vivado's own SPI loader bitstream in the FPGA
create_hw_bitstream -hw_device $dev [get_property PROGRAM.HW_CFGMEM_BITFILE $dev]
program_hw_devices $dev
refresh_hw_device $dev
program_hw_cfgmem -hw_cfgmem $mem
puts "=== FLASHED and verified: $mcs ($part) ==="
boot_hw_device $dev
close_hw_manager
