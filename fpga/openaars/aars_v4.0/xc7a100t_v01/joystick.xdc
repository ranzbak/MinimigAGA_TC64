# OpenAARS v4 IO board on the QMTech core board of schematic V01 2021-01-09
# (doc/QMTECH_XC7A75T_100T_200T-CORE-BOARD-V01-20210109.pdf): aars_v5.0/xc7a100t/joystick.xdc
# with the v4 board's header wiring (v4 KiCad netlist, qmtech-minimig-v4,
# core socket U4).  Core pins: the V01 board is wired like the older core
# (2026-12-11: the default build boots on it); its schematic's header table is
# wrong for some rows (SDRAM, U2 pins 53-56), so pins come from the older
# core's constraints where they exist.  Not yet tried on the v4 board.  tools/vivado/build_ap040.tcl uses it instead of the
# v5 file when BOARD=qmtech-v01-aars-v4.
# Paul Honig 2020
#
# I/O Board
# Open AARS board V2
#
# Core board
# QMTech Artix-7XC7A100T Core Board
#
# Joystick layout [5:0]
# fire2[5],
# fire[4],
# up[3],
# down[2],
# left[1],
# right[0]

# Joystick SPI interface to the MCP23S17 I/O extender
set_property -dict {PACKAGE_PIN A5 IOSTANDARD LVTTL} [get_ports js_mosi]
set_property -dict {PACKAGE_PIN B4 IOSTANDARD LVTTL} [get_ports js_miso]
set_property -dict {PACKAGE_PIN A4 IOSTANDARD LVTTL} [get_ports js_cs]
set_property -dict {PACKAGE_PIN C4 IOSTANDARD LVTTL} [get_ports js_sck]
# Interrupt
set_property -dict {PACKAGE_PIN A2 IOSTANDARD LVTTL} [get_ports js_inta]

# Constrain timing on the Joystick port
set_false_path -from [get_ports js_inta]
set_false_path -from [get_ports js_miso]




