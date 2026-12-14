# OpenAARS v4 IO board, silkscreen "V4.0" (KiCad qmtech-minimig tag 4.0-lite,
# 2020-10-30 .. 2020-12-21; NOT the V4.1 of 2022, which moved the buttons, card
# detect and RTC; the repo branch named v4.0 is the v5 board), on the QMTech core
# board of schematic V01 2021-01-09
# (doc/QMTECH_XC7A75T_100T_200T-CORE-BOARD-V01-20210109.pdf): aars_v5.0/xc7a100t/buttons.xdc
# with the v4 board's header wiring (v4 KiCad netlist, qmtech-minimig-v4,
# core socket U4).  Core pins: the V01 schematic's header table as
# printed (proven on the board 2026-12-13).  tools/vivado/build_ap040.tcl uses it instead of the
# v5 file when BOARD=qmtech-v01-aars-v4.
#
# Paul Honig 2020
#
# I/O Board
# Open AARS board V4
#
# Core board
# QMTech Artix-7XC7A100T Core Board

# buttons
# Silkscreen V4.0 (KiCad tag 4.0-lite): OSD on SW_OSD (pad U449), reset on
# SW_RESET (pad U452).  The V4.1 board moved them to U446 / U449.
set_property -dict {PACKAGE_PIN Y23 IOSTANDARD LVTTL} [get_ports button_osd_in]
set_property -dict {PACKAGE_PIN Y25 IOSTANDARD LVTTL} [get_ports button_reset_n_in]

# Time constraints
set_false_path -from [get_ports {button_osd_in button_reset_n_in}]



