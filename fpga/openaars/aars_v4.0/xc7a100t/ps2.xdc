# OpenAARS v4 IO board, silkscreen "V4.0" (KiCad qmtech-minimig tag 4.0-lite,
# 2020-10-30 .. 2020-12-21; NOT the V4.1 of 2022, which moved the buttons, card
# detect and RTC; the repo branch named v4.0 is the v5 board), on the older QMTech
# XC7A100T DDR3 core board (silkscreen "Artix-7 XC7A100T Core Board", LED J19):
# aars_v4.0/xc7a100t_v01/ps2.xdc
# with each core-header pin moved to the older core's ball on the same IO-board pad
# (older core: the v5 KiCad core symbol, which matches aars_v5.0/xc7a100t;
# V01: the schematic's header table as printed, proven on OpenAARS v4
# 2026-12-13).
# Not yet tried on a board.  tools/vivado/build_ap040.tcl uses it instead of the
# v5 file when BOARD=qmtech-aars-v4.
#
# Paul Honig 2020
#
# I/O Board
# Open AARS board V2
#
# Core board
# QMTech Artix-7XC7A100T Core Board

# PS/2 port 1 (keyboard)
set_property PACKAGE_PIN D26 [get_ports ps2_clk1]
set_property PACKAGE_PIN D25 [get_ports ps2_data1]

# PS/2 port 2 (Mouse)
set_property PACKAGE_PIN E26 [get_ports ps2_clk2]
set_property PACKAGE_PIN E25 [get_ports ps2_data2]

# Set the port properties for all PS2 pins
set_property IOSTANDARD LVTTL [get_ports ps2_clk1]
set_property IOSTANDARD LVTTL [get_ports ps2_clk2]
set_property IOSTANDARD LVTTL [get_ports ps2_data1]
set_property IOSTANDARD LVTTL [get_ports ps2_data2]
set_property SLEW SLOW [get_ports ps2_clk1]
set_property SLEW SLOW [get_ports ps2_clk2]
set_property SLEW SLOW [get_ports ps2_data1]
set_property SLEW SLOW [get_ports ps2_data2]
set_property PULLTYPE PULLUP [get_ports ps2_clk1]
set_property PULLTYPE PULLUP [get_ports ps2_clk2]
set_property PULLTYPE PULLUP [get_ports ps2_data1]
set_property PULLTYPE PULLUP [get_ports ps2_data2]


# Set timing constraints
set_false_path -from [get_ports ps2_*]
set_false_path -to [get_ports ps2_*]