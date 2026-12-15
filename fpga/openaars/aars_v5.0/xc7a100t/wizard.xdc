# Cross-cutting timing exceptions: things that belong to no single interface.
# Every exception here states the design fact that makes it legal.
# Interface-specific timing lives in the interface's own xdc (sdram.xdc, adv7511_video.xdc,
# i2s.xdc, sd_card.xdc, ...); CPU exceptions in cpu.xdc; clocks in clocks.xdc.

# Slow serial outputs (I2C, joystick SPI, I2S): no external timing requirement.  The SD
# card's CMD / DAT3 are in sd_card_engine.tcl: timed against the engine's SCK, or this
# same false path in a build without the engine.
set_false_path -to [get_ports {io_scl io_sda js_cs js_mosi js_sck max_i2s max_lrclk}]

###############################################################################
# Chipset (dll_28) <-> system (clk_114): phase-aligned 1:4 siblings from one MMCM.
#
# Every crossing is single-cycle (Vivado's default, no rule): a 28 MHz register is stable for
# 4 fast cycles, but a clk_114 consumer may read it in any of them, and only the consumer
# knows which.  Two rules below say where it is known.  There used to be a blanket 4-cycle
# rule both ways; it hid two latent faults (findings: 2026-12-15 audit):
#   - clk7_en into sdram_ctrl's phase resync, routed at 15 ns: the edge was never seen,
#     sdram_state free-ran and the 68040 died while the host port worked (white screen);
#   - the chipset address into sdram_ctrl's ph1, which has 2 cycles, not 4 (below).
# Every get_cells here is without -quiet: a pattern that stops matching must warn, not drop.

# Rule 1: chipset -> sdram_ctrl, 2 cycles.  The chipset loads its registers on the dll_28
# edge 2 fast cycles before sdram_ctrl's ph1, where it reads chipAddr, the byte enables,
# chip_dma and chipRW and loads the slot registers from them (sim/chip32 -DPH_MON, measured
# minimum 2).  Its later reads have more (snoop 4, chipWR 9, chipWR2 11); 2 covers all.
set sdram_ctrl_regs [get_cells -hier -filter {NAME =~ openaars_virtual_top/sdram/* && IS_SEQUENTIAL}]
set_multicycle_path -setup -end 2 -from [get_clocks dll_28] -to $sdram_ctrl_regs
set_multicycle_path -hold  -end 1 -from [get_clocks dll_28] -to $sdram_ctrl_regs

# Rule 2: 28 MHz signals that clk_114 reads on EVERY cycle stay single-cycle, also into
# sdram_ctrl (a -from cell exception outranks Rule 1's -from clock): clk7_en (the resync's
# edge detector, sdram_ctrl.v:412) and the system reset nresetLoc (all flops leave reset on
# the same cycle).
set every_cycle [get_cells {openaars_virtual_top/amiga_clk/clk7_en_reg_reg myReset/nresetLoc_reg}]
set_multicycle_path -setup 1 -from $every_cycle -to [get_clocks clk_114]
set_multicycle_path -hold  0 -from $every_cycle -to [get_clocks clk_114]

###############################################################################
# Minimig / SDRAM domains <-> HDMI domain (clk_148).
#
# The domains are unrelated in phase; every crossing is a synchroniser or a toggle handshake.
# Bound the data paths to one destination period so the synchronisers are placed tightly, but
# do not mask them (a false path would let placement stretch them arbitrarily).
set_max_delay -datapath_only 6.734 -from [get_clocks {dll_28 clk_114 clk_sd_114}] -to [get_clocks clk_148]
set_max_delay -datapath_only 8.815 -from [get_clocks clk_148] -to [get_clocks {dll_28 clk_114 clk_sd_114}]
# These two also bound the HDMI CRT emulation's crossings (pal_to_ddr.sv, 2026-10-09): the
# static OSD video config from userio_osd (dll_28) into its 2-FF synchronisers (ASYNC_REG,
# then latched at the frame end), and the per-line resolution bit r_wres (clk_114) that
# pal_to_hd_upsample.v reads lines later, like r_wend.  Denise's HIRES/SHRES reach the
# upsampler's clk_114 register from dll_28, a phase-aligned sibling: timed, no synchroniser.
# The OSD Video Pos (pal_to_ddr.sv, 2026-10-09): HPOS from the host register (dll_28) into a
# 2-FF synchroniser in clk_148 (the first max_delay); VPOS into one in clk_114 (timed by the
# dll_28 -> clk_114 multicycles above), and each upsampler's restart choice r_vp_real and
# toggle r_vp_tgl (clk_114) into 2-FF synchronisers in clk_148 (the first max_delay).

###############################################################################
# Placement
create_pblock sdram_controller
add_cells_to_pblock [get_pblocks sdram_controller] [get_cells -quiet [list openaars_virtual_top/sdram]]
resize_pblock [get_pblocks sdram_controller] -add {SLICE_X52Y51:SLICE_X89Y99}
resize_pblock [get_pblocks sdram_controller] -add {DSP48_X1Y22:DSP48_X2Y39}
resize_pblock [get_pblocks sdram_controller] -add {RAMB18_X1Y22:RAMB18_X3Y39}
resize_pblock [get_pblocks sdram_controller] -add {RAMB36_X1Y11:RAMB36_X3Y19}
