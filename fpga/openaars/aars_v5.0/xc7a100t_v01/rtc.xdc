# OpenAARS v5 IO board on the QMTech XC7A75T/100T/200T core board of schematic
# V01 2021-01-09 (doc/QMTECH_XC7A75T_100T_200T-CORE-BOARD-V01-20210109.pdf,
# silkscreen "Artix-7 XC7A100T_200T Core Board", 4 LEDs): aars_v5.0/xc7a100t/rtc.xdc
# with each core-header pin moved to the V01 ball on the same IO-board pad
# (older core: the v5 KiCad core symbol, which matches aars_v5.0/xc7a100t;
# V01: the schematic's header table as printed, proven on OpenAARS v4
# 2026-12-13).
# Not yet tried on a board.  tools/vivado/build_ap040.tcl uses it instead of the
# v5 file when BOARD=qmtech-v01.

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