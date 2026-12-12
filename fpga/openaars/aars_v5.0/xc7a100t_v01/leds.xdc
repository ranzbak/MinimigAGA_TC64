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
set_property -dict {PACKAGE_PIN H22 IOSTANDARD LVTTL} [get_ports led_hdisk]
set_property -dict {PACKAGE_PIN K21 IOSTANDARD LVTTL} [get_ports led_user]
set_property -dict {PACKAGE_PIN K26 IOSTANDARD LVTTL} [get_ports led_power]
set_property -dict {PACKAGE_PIN K25 IOSTANDARD LVTTL} [get_ports led_fdisk]

# We don't care for the LED timing
set_false_path -to [get_ports led_core]
set_false_path -to [get_ports led_hdisk]
set_false_path -to [get_ports led_user]
set_false_path -to [get_ports led_power]
set_false_path -to [get_ports led_fdisk]