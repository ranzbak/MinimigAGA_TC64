# OpenAARS v4 IO board on the QMTech core board of schematic V01 2021-01-09
# (doc/QMTECH_XC7A75T_100T_200T-CORE-BOARD-V01-20210109.pdf): aars_v5.0/xc7a100t/ps2.xdc
# with the v4 board's header wiring (v4 KiCad netlist, qmtech-minimig-v4,
# core socket U4).  Core pins: the V01 board is wired like the older core
# (2026-12-11: the default build boots on it); its schematic's header table is
# wrong for some rows (SDRAM, U2 pins 53-56), so pins come from the older
# core's constraints where they exist.  Not yet tried on the v4 board.  tools/vivado/build_ap040.tcl uses it instead of the
# v5 file when BOARD=qmtech-v01-aars-v4.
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