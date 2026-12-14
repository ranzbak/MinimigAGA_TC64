# OpenAARS v4 IO board, silkscreen "V4.0" (KiCad qmtech-minimig tag 4.0-lite,
# 2020-10-30 .. 2020-12-21; NOT the V4.1 of 2022, which moved the buttons, card
# detect and RTC; the repo branch named v4.0 is the v5 board), on the older QMTech
# XC7A100T DDR3 core board (silkscreen "Artix-7 XC7A100T Core Board", LED J19):
# aars_v4.0/xc7a100t_v01/buttons.xdc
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



