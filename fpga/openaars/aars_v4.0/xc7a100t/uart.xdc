# OpenAARS v4 IO board, silkscreen "V4.0" (KiCad qmtech-minimig tag 4.0-lite,
# 2020-10-30 .. 2020-12-21; NOT the V4.1 of 2022, which moved the buttons, card
# detect and RTC; the repo branch named v4.0 is the v5 board), on the older QMTech
# XC7A100T DDR3 core board (silkscreen "Artix-7 XC7A100T Core Board", LED J19):
# aars_v4.0/xc7a100t_v01/uart.xdc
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

# UART 1 (the control CPU's console) goes to the v4 board's CP2102N.  UART 0
# (Amiga SER:) has no connector on v4 and is parked on floppy-port nets the
# core does not use: TXD on EXP_DKWDB and RTS on EXP_SIDE (FPGA outputs into
# resistor networks), RXD on EXP_SEL1 (pulled high by the network: idle) and
# CTS on EXP_CHNG (open-collector 74LS06 output, pulled down: clear to send).
# UART 0 interface
set_property -dict {PACKAGE_PIN E23 IOSTANDARD LVTTL} [get_ports uart0_txd]
set_property -dict {PACKAGE_PIN H22 IOSTANDARD LVTTL} [get_ports uart0_rxd]
set_property -dict {PACKAGE_PIN J25 IOSTANDARD LVTTL} [get_ports uart0_cts]
set_property -dict {PACKAGE_PIN G26 IOSTANDARD LVTTL} [get_ports uart0_rts]

# UART 1 interface, CP2102N, no RTS/CTS
set_property -dict {PACKAGE_PIN AC26 IOSTANDARD LVTTL} [get_ports uart1_txd]
set_property -dict {PACKAGE_PIN AB26 IOSTANDARD LVTTL} [get_ports uart1_rxd]
# set_property -dict {PACKAGE_PIN V23 IOSTANDARD LVTTL} [get_ports uart1_cts]
# set_property -dict {PACKAGE_PIN Y22 IOSTANDARD LVTTL} [get_ports uart1_rts]

# Don't care about the timing
set_false_path -from [get_ports {uart0_rxd uart0_cts uart1_rxd uart1_cts}]
set_false_path -to [get_ports {uart0_txd uart0_rts uart1_txd uart1_rts}]
set_property PULLTYPE PULLDOWN [get_ports uart0_cts]
set_property PULLTYPE PULLUP [get_ports uart1_rxd]
