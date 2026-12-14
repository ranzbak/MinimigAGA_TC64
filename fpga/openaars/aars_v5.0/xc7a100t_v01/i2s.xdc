# OpenAARS v5 IO board on the QMTech XC7A75T/100T/200T core board of schematic
# V01 2021-01-09 (doc/QMTECH_XC7A75T_100T_200T-CORE-BOARD-V01-20210109.pdf,
# silkscreen "Artix-7 XC7A100T_200T Core Board", 4 LEDs): aars_v5.0/xc7a100t/i2s.xdc
# with each core-header pin moved to the V01 ball on the same IO-board pad
# (older core: the v5 KiCad core symbol, which matches aars_v5.0/xc7a100t;
# V01: the schematic's header table as printed, proven on OpenAARS v4
# 2026-12-13).
# Not yet tried on a board.  tools/vivado/build_ap040.tcl uses it instead of the
# v5 file when BOARD=qmtech-v01.
# I2S audio interface MAX9850
set_property -dict {PACKAGE_PIN N1 IOSTANDARD LVTTL} [get_ports max_sclk]
set_property -dict {PACKAGE_PIN M1 IOSTANDARD LVTTL} [get_ports max_lrclk]
set_property -dict {PACKAGE_PIN P6 IOSTANDARD LVTTL} [get_ports max_i2s]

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
