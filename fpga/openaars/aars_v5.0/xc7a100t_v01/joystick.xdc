# OpenAARS v5 IO board on the QMTech XC7A75T/100T/200T core board of schematic
# V01 2021-01-09 (doc/QMTECH_XC7A75T_100T_200T-CORE-BOARD-V01-20210109.pdf,
# silkscreen "Artix-7 XC7A100T_200T Core Board", 4 LEDs): aars_v5.0/xc7a100t/joystick.xdc
# with each core-header pin moved to the V01 ball on the same IO-board pad
# (older core: the v5 KiCad core symbol, which matches aars_v5.0/xc7a100t;
# V01: the schematic's header table as printed, proven on OpenAARS v4
# 2026-12-13).
# Not yet tried on a board.  tools/vivado/build_ap040.tcl uses it instead of the
# v5 file when BOARD=qmtech-v01.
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
set_property -dict {PACKAGE_PIN B5 IOSTANDARD LVTTL} [get_ports js_mosi]
set_property -dict {PACKAGE_PIN A4 IOSTANDARD LVTTL} [get_ports js_miso]
set_property -dict {PACKAGE_PIN B4 IOSTANDARD LVTTL} [get_ports js_cs]
set_property -dict {PACKAGE_PIN A5 IOSTANDARD LVTTL} [get_ports js_sck]
# Interrupt
set_property -dict {PACKAGE_PIN A3 IOSTANDARD LVTTL} [get_ports js_inta]

# Constrain timing on the Joystick port
set_false_path -from [get_ports js_inta]
set_false_path -from [get_ports js_miso]




