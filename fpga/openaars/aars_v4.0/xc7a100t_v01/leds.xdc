# OpenAARS v4 IO board, silkscreen "V4.0" (KiCad qmtech-minimig tag 4.0-lite,
# 2020-10-30 .. 2020-12-21; NOT the V4.1 of 2022, which moved the buttons, card
# detect and RTC; the repo branch named v4.0 is the v5 board), on the QMTech core
# board of schematic V01 2021-01-09
# (doc/QMTECH_XC7A75T_100T_200T-CORE-BOARD-V01-20210109.pdf): aars_v5.0/xc7a100t/leds.xdc
# with the v4 board's header wiring (v4 KiCad netlist, qmtech-minimig-v4,
# core socket U4).  Core pins: the V01 schematic's header table as
# printed (proven on the board 2026-12-13).  tools/vivado/build_ap040.tcl uses it instead of the
# v5 file when BOARD=qmtech-v01-aars-v4.
#
# Paul Honig 2020
#
# I/O Board
# Open AARS board V2
#
# Core board
# QMTech XC7A75T/100T/200T core board, schematic V01 2021-01-09
# (doc/QMTECH_XC7A75T_100T_200T-CORE-BOARD-V01-20210109.pdf). Same pins as
# xc7a100t/leds.xdc except the core-board LED: J19 is not connected on this board, its
# LEDs are on T23 and R23. tools/vivado/build_ap040.tcl uses this file
# instead of xc7a100t/leds.xdc when BOARD=qmtech-v01.

# Core board LED
set_property -dict {PACKAGE_PIN T23 IOSTANDARD LVTTL} [get_ports led_core]

# LEDS
set_property -dict {PACKAGE_PIN J21 IOSTANDARD LVTTL} [get_ports led_hdisk]
set_property -dict {PACKAGE_PIN K21 IOSTANDARD LVTTL} [get_ports led_user]
set_property -dict {PACKAGE_PIN K26 IOSTANDARD LVTTL} [get_ports led_power]
set_property -dict {PACKAGE_PIN K25 IOSTANDARD LVTTL} [get_ports led_fdisk]

# We don't care for the LED timing
set_false_path -to [get_ports led_core]
set_false_path -to [get_ports led_hdisk]
set_false_path -to [get_ports led_user]
set_false_path -to [get_ports led_power]
set_false_path -to [get_ports led_fdisk]