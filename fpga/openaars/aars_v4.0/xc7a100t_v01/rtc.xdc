# OpenAARS v4 IO board, silkscreen "V4.0" (KiCad qmtech-minimig tag 4.0-lite,
# 2020-10-30 .. 2020-12-21; NOT the V4.1 of 2022, which moved the buttons, card
# detect and RTC; the repo branch named v4.0 is the v5 board), on the QMTech core
# board of schematic V01 2021-01-09
# (doc/QMTECH_XC7A75T_100T_200T-CORE-BOARD-V01-20210109.pdf): aars_v5.0/xc7a100t/rtc.xdc
# with the v4 board's header wiring (v4 KiCad netlist, qmtech-minimig-v4,
# core socket U4).  Core pins: the V01 schematic's header table as
# printed (proven on the board 2026-12-13).  tools/vivado/build_ap040.tcl uses it instead of the
# v5 file when BOARD=qmtech-v01-aars-v4.
#
# The v4 PCF2123 shares the SD card's SPI lines, so the RTC ports stay on the
# v5 pins (PMOD header on v4, unconnected) and its CE (Y22) is left unused:
# Vivado's default unused-pin pull-down keeps the RTC off the SD bus.  The
# pull-ups make the absent RTC read as all ones.

#
# Paul Honig 2023
#
# I/O Board
# Open AARS board V5
#
# Core board
# QMTech Artix-7XC7A100T Core Board


# Real time clock SPI pins
# PCF2123TS SPI RTC IC
set_property -dict {PACKAGE_PIN R1} [get_ports rtc_int_n]
set_property -dict {PACKAGE_PIN P1} [get_ports rtc_spi_ce]
set_property -dict {PACKAGE_PIN U1} [get_ports rtc_spi_clk]
set_property -dict {PACKAGE_PIN T2} [get_ports rtc_spi_cmd]
set_property -dict {PACKAGE_PIN R2} [get_ports rtc_spi_data0]
# Can be configured to be 32.768, 16.384, 8.192 kHz
set_property -dict {PACKAGE_PIN U2} [get_ports rtc_clkout]


set_property IOSTANDARD LVTTL [get_ports rtc_clkout]
set_property IOSTANDARD LVTTL [get_ports rtc_int_n]
set_property IOSTANDARD LVTTL [get_ports rtc_spi_ce]
set_property IOSTANDARD LVTTL [get_ports rtc_spi_clk]
set_property IOSTANDARD LVTTL [get_ports rtc_spi_cmd]
set_property IOSTANDARD LVTTL [get_ports rtc_spi_data0]
set_property SLEW SLOW [get_ports rtc_spi_ce]
set_property SLEW SLOW [get_ports rtc_spi_clk]
set_property SLEW SLOW [get_ports rtc_spi_cmd]

# For this low speed SPI interface we don't care about timing.
set_false_path -to [get_ports rtc_*]
set_false_path -from [get_ports rtc_*]
set_property PULLTYPE PULLUP [get_ports {rtc_int_n rtc_spi_data0}]
