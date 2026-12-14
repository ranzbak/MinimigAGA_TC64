# OpenAARS v4 IO board, silkscreen "V4.0" (KiCad qmtech-minimig tag 4.0-lite,
# 2020-10-30 .. 2020-12-21; NOT the V4.1 of 2022, which moved the buttons, card
# detect and RTC; the repo branch named v4.0 is the v5 board), on the QMTech core
# board of schematic V01 2021-01-09
# (doc/QMTECH_XC7A75T_100T_200T-CORE-BOARD-V01-20210109.pdf): aars_v5.0/xc7a100t/i2s.xdc
# with the v4 board's header wiring (v4 KiCad netlist, qmtech-minimig-v4,
# core socket U4).  Core pins: the V01 schematic's header table as
# printed (proven on the board 2026-12-13).  tools/vivado/build_ap040.tcl uses it instead of the
# v5 file when BOARD=qmtech-v01-aars-v4.
# I2S audio interface MAX9850
set_property -dict {PACKAGE_PIN M1 IOSTANDARD LVTTL} [get_ports max_sclk]
set_property -dict {PACKAGE_PIN P6 IOSTANDARD LVTTL} [get_ports max_lrclk]
set_property -dict {PACKAGE_PIN N1 IOSTANDARD LVTTL} [get_ports max_i2s]

# I2S channel ADV7511
# No ADV7511 Sound on this board
# set_property -dict {PACKAGE_PIN J21  IOSTANDARD LVTTL} [ get_ports dv_sclk]
# set_property -dict {PACKAGE_PIN K21 IOSTANDARD LVTTL} [ get_ports {dv_i2s[0]}]
# set_property -dict {PACKAGE_PIN H22 IOSTANDARD LVTTL} [ get_ports {dv_i2s[0]}]
# set_property -dict {PACKAGE_PIN H21 IOSTANDARD LVTTL} [ get_ports {dv_i2s[1]}]

# Timing
# The I2S bit clock is a flip-flop divider inside i2s_tx (sclk_reg), driven from clk_114 with a
# data-dependent prescaler; /70 is the fastest it runs. The generated clock exists so that the
# logic clocked by it inside i2s_tx has a clock; the three pins carry no external timing
# requirement and are false-pathed in wizard.xdc together with the other slow serial outputs.
create_generated_clock -name my_i2s_transmitter/max_sclk_OBUF -source [get_pins openaars_virtual_top/amiga_clk/amiga_clk_i/clk_main/CLKOUT0] -divide_by 70 [get_pins my_i2s_transmitter/sclk_reg/Q]
