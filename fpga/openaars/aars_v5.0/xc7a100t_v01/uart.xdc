# OpenAARS v5 IO board on the QMTech XC7A75T/100T/200T core board of schematic
# V01 2021-01-09 (doc/QMTECH_XC7A75T_100T_200T-CORE-BOARD-V01-20210109.pdf,
# silkscreen "Artix-7 XC7A100T_200T Core Board", 4 LEDs): aars_v5.0/xc7a100t/uart.xdc
# with each core-header pin moved to the V01 ball on the same IO-board pad
# (older core: the v5 KiCad core symbol, which matches aars_v5.0/xc7a100t;
# V01: the schematic's header table as printed, proven on OpenAARS v4
# 2026-12-13).
# Not yet tried on a board.  tools/vivado/build_ap040.tcl uses it instead of the
# v5 file when BOARD=qmtech-v01.
#
# Paul Honig 2020
#
# I/O Board
# Open AARS board V4
#
# Core board
# QMTech Artix-7XC7A100T Core Board

# UART 0 interface
set_property -dict {PACKAGE_PIN W21 IOSTANDARD LVTTL} [get_ports uart0_txd]
set_property -dict {PACKAGE_PIN W25 IOSTANDARD LVTTL} [get_ports uart0_rxd]
set_property -dict {PACKAGE_PIN AB24 IOSTANDARD LVTTL} [get_ports uart0_cts]
set_property -dict {PACKAGE_PIN Y26 IOSTANDARD LVTTL} [get_ports uart0_rts]

# UART 1 interface, model has no RTS/CTS
set_property -dict {PACKAGE_PIN Y25 IOSTANDARD LVTTL} [get_ports uart1_txd]
set_property -dict {PACKAGE_PIN Y21 IOSTANDARD LVTTL} [get_ports uart1_rxd]
# set_property -dict {PACKAGE_PIN V23 IOSTANDARD LVTTL} [get_ports uart1_cts]
# set_property -dict {PACKAGE_PIN Y22 IOSTANDARD LVTTL} [get_ports uart1_rts]

# Don't care about the timing
set_false_path -from [get_ports {uart0_rxd uart0_cts uart1_rxd uart1_cts}]
set_false_path -to [get_ports {uart0_txd uart0_rts uart1_txd uart1_rts}]