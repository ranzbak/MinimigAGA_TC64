`timescale 1ns / 1ns
/********************************************/
/* minimig_mist_top.v                       */
/* MiST Board Top File                      */
/*                                          */
/* 2012-2015, rok.krajnc@gmail.com          */
/********************************************/
`include "minimig_defines.vh"


module minimig_openaars_top #(
  // Stage A of the DDR3 bring-up (findings/ddr3/implementation-plan.md section 2)
  // wires the island's BIST and PHY tap controls to a VIO so the memory can be
  // exercised from the hardware manager with no CPU involvement.  Now that the
  // Zorro-III fast RAM drives the request port (task 4) it is off by default:
  // no VIO, no debug hub, and the BIST mux leaves the port to the fast RAM.
  parameter DDR3_BIST_VIO = 0,
  // OSD host CPU: the VexRiscv RV32IMC (rtl/host/rv_hostcpu.v).  RISC-V debug
  // tunnel (BSCANE2, rtl/host/xilinx/rv_bscane2.v): 0 in every
  // production build; hostcpu.tcl does not add the debug cores' sources.
  parameter HOSTCPU_RVDEBUG = 0,
  // Zorro-III fast RAM on the DDR3 island (rtl/ddr3/ddr3_fastram.v).  With 0
  // the Zorro-III boards fall back onto the SDRAM exactly as before; the island
  // is still built, it just has no requester.
  parameter HAVEDDR3 = 1,
  parameter Z3RAM3_FORCE_OFF = 0, // diagnostic-only: see minimig_virtual_top.v
  // Size of the third Zorro-III board -- the DDR3 fast RAM board when
  // HAVEDDR3 -- as log2 of its byte size: 24 = 16 MB .. 28 = 256 MB (the DDR3
  // path's width).  The autoconfig ROM follows it; see
  // findings/ddr3/z3ram3-on-ddr3-plan.md.
  parameter Z3RAM3_SIZE_LOG2 = 28,
  parameter AP040_HAS_MMU = 1,
  parameter AP040_HAS_FPU = 1,
  parameter AP040_ENABLE_CACHE = 1,
  // Posted stores in the AP68040's data cache.  1 is the design; 0 makes
  // every store synchronous, which is the A/B leg for "is a CPU write to
  // chip RAM visible to chipset DMA in time" (the D3 coherency defect,
  // findings/ap68040/sdd-d3/d3-snoop-coherency.md).
  parameter AP040_POST_STORES = 1,
  // 1: the pipelined core runs free of the bus wait (findings/unfreeze/plan.md)
  parameter AP040_FREE_CORE = 0,
  // the pipelined core's store buffer (findings/storebuf/plan.md; TG68K.vhd)
  parameter AP040_STORE_BUF = 0,
  // store-to-load forwarding and the return-address stack (findings/catchup/plan.md)
  parameter AP040_FWD = 0,
  parameter AP040_RAS = 0,
  // address-precise fast reads and misaligned-transfer splitting (findings/catchup/plan.md)
  parameter AP040_PRECISE = 0,
  parameter AP040_MISPLIT = 0,
  // store buffer stage 4: stores posted with translation on (findings/storebuf/plan.md)
  parameter AP040_SB_MMU = 0,
  // copyback data cache, DDR3 board only (findings/copyback/plan.md)
  parameter AP040_COPYBACK = 0,
  // IF's branch target buffer (findings/btb/plan.md)
  parameter AP040_BTB = 0,
  // late-operand load dispatch (findings/loadstore/plan.md step 1)
  parameter AP040_LDX = 0,
  // forward conditional branches guessed not taken (findings/loadstore/plan.md section 11)
  parameter AP040_BTFN = 0,
  // misaligned accesses served from the data cache (findings/loadstore/plan.md step 3)
  parameter AP040_DFP_MIS = 0,
  // write-allocate on a copyback store miss (copyback plan S3)
  parameter AP040_WALLOC = 0,
  // Artix-7 resource mapping in the CPU (distributed RAM for the cache tables)
  parameter AP040_XC7 = 0,
  // with the MMU on, stores to chip RAM (POST_CHIP = 1) and to cache-inhibited
  // pages (POST_CI: 1 CM = 11, 2 CM = 10 too) posted as well (findings/postchip)
  parameter AP040_POST_CHIP = 0,
  parameter AP040_POST_CI = 0,
  // critical-word-first data-cache line fills with early restart
  parameter AP040_CWF = 0,
  // 1: the AP68040 `faster` core (lib/AP68040-faster) behind its 68040 bus
  // bridge, in place of the pipelined one; built with CPU_CLK_DIVIDE = 20
  parameter AP040_FASTER = 0,
  // the faster core's dual issue and DC1 ATC port (TG68K.vhd ap040_fast_*)
  parameter AP040_FAST_DUAL = 1,
  parameter AP040_FAST_DC1ATC = 1,
  parameter AP040_FAST_BTIC = 1,
  // the faster core caches code from chip/slow RAM and the ROM, coherent
  // with the CPU's own writes and chipset DMA (findings/aga-perf/fix.md);
  // 0: only fast RAM is cached, as before (the A/B switch)
  parameter AP040_FAST_ICHIP = 1,
  // AP68040 island clock divider: 30 = clk_114/3 (stage D3),
  // 40 = clk_114/4 (pre-D3 rate, D3 architecture otherwise intact),
  // 20 = clk_114/2 = 56.72 MHz (the faster core, AP040_FASTER = 1).
  parameter CPU_CLK_DIVIDE = 30,
  // SDRAM clock lead (phase = -lead), tenths of a degree (amiga_clk_xilinx.v); build_ap040.tcl sets it per BOARD
  parameter integer SDRAM_CLK_LEAD_X10 = 1215,
  // 32-bit CPU cycles on the chip bus (findings/chip32/plan.md); 0 = two word cycles
  parameter CHIP32 = 1,
  // Bring-up only: ILA on the AP68040's fault outputs (build_ap040.tcl).
  parameter CPU040_DEBUG_ILA = 0,
  // Debug build only (tools/vivado/build_ila.tcl): put ila_fastram on the
  // clk_114 side of the Zorro-III fast RAM so a real Workbench boot can be
  // captured.  Passed straight down to minimig_virtual_top; 0 everywhere else.
  parameter DDR3_FASTRAM_ILA = 0
) (
  // Crystal clock input
  input wire clk_50,
  // input wire clk_100_p,
  // input wire clk_100_n,
  // RS232
  output wire uart0_txd, // rs232 txd
  input  wire uart0_rxd, // rs232 rxd
  input  wire uart0_cts, // rs232 cts Clear to send
  output wire uart0_rts, // rs232 rts Request to send
  output wire uart1_txd, // rs232 txd
  input  wire uart1_rxd, // rs232 rxd
  // SD card (SPI)
  output wire sd_m_clk,
  output wire sd_m_cmd,
  input  wire sd_m_d0,
  output wire sd_m_d1,
  output wire sd_m_d2,
  output wire sd_m_d3,
  input  wire sd_m_cdet,
  // RTC SPI
  input  wire rtc_int_n, // Interrupt from RTC
  output wire rtc_spi_ce, // SPI chip select
  output wire rtc_spi_clk, // SPI clock
  output wire rtc_spi_cmd, // CMD or MOSI
  input  wire rtc_spi_data0, // DAT0 or MISO
  input  wire rtc_clkout, // PCF2123 programmable clock output
  // SDRAM
  output wire dr_clk,
  output wire dr_cke,
  output wire dr_cs_n,
  output wire [12:0] dr_a,
  output wire [1:0] dr_ba,
  output wire dr_ras_n,
  output wire dr_cas_n,
  output wire [1:0] dr_dqm,
  inout  wire [15:0] dr_d,
  output wire dr_we_n,
  // ADV7511 video chip
  output wire dv_clk,
  output wire dv_clk_gnd,   // header pin 30, next to dv_clk (pin 29); held low
  // I2C interconnect ADV7511, MAX9850
  inout  wire io_sda,
  inout  wire io_scl,
  input  wire dv_int,
  output wire dv_de,
  output wire dv_hsync,
  output wire dv_vsync,
  output wire dv_cecclk,
  output wire [11:0] dv_d,
  // Joystick ports via MCP32S17
  output wire js_mosi,
  inout  wire js_miso,
  output wire js_cs,
  output wire js_sck,
  input  wire js_inta,
  // PS2 keyboard
  inout  wire ps2_clk1,
  inout  wire ps2_data1,
  // PS2 mouse
  inout  wire ps2_clk2,
  inout  wire ps2_data2,
  // MAX 9850 i2s headphone out
  output wire max_sclk,
  output wire max_lrclk,
  output wire max_i2s,
  // LEDS
  output wire led_core,
  output wire led_hdisk,
  output wire led_user,
  output wire led_power,
  output wire led_fdisk,
  // Board button input
  // (* mark_debug = "true" *)
  input wire button_reset_n_in,
  input wire button_osd_in,
  // DDR3 (QMTech core board, 256 MB MT41K128M16, all bank 16).
  // Names and pin assignment: fpga/openaars/aars_v5.0/xc7a100t/ddr3.xdc.
  // 47 pins: the module straps CS# low, so there is no ddr3_cs_n port here.
  output wire [13:0] ddr3_addr,
  output wire [2:0]  ddr3_ba,
  output wire        ddr3_ras_n,
  output wire        ddr3_cas_n,
  output wire        ddr3_we_n,
  output wire        ddr3_cke,
  output wire        ddr3_odt,
  output wire        ddr3_reset_n,
  output wire        ddr3_ck_p,
  output wire        ddr3_ck_n,
  output wire [1:0]  ddr3_dm,
  inout  wire [15:0] ddr3_dq,
  inout  wire [1:0]  ddr3_dqs_p,
  inout  wire [1:0]  ddr3_dqs_n
);

////////////////////////////////////////
// internal signals                   //
////////////////////////////////////////

// DDR3 island (instantiated at the bottom of the file; declared here because
// minimig_virtual_top, which drives the request port, comes first)
wire         ddr3_clk100;
wire         ddr3_rst100;
wire         ddr3_init_done;
wire         ddr3_pll_locked;
wire         ddr3_req_valid;
wire [15:0]  ddr3_req_wr;
wire [31:0]  ddr3_req_addr;
wire [127:0] ddr3_req_wdata;
wire         ddr3_req_accept;
wire         ddr3_resp_valid;
wire [127:0] ddr3_resp_rdata;

// Clock
// wire        clk_in;
wire        clk_28;
wire        clk_114;
wire        clk_148;
wire        clk_fb_main;
wire        pll_locked_main;
wire        pll_locked_minimig;

// Reset
// (* mark_debug = "true" *)
wire        reset_n;
wire        amiga_key_stb;

// LED
wire        led_fpower;
wire        led_disk;
// the reset button (reset_button below)
wire        rb_btn_n, rb_long, rb_blink, icap_csib;
wire [31:0] icap_din;

// Serial
wire        ctrl_tx;
wire        ctrl_rx;
wire        amiga_tx;
wire        amiga_rx;
wire        amiga_rts;
wire        amiga_cts;

// Video interface
wire        vga_pixel;
wire        vga_selcs;
wire        vga_cs;
wire        vga_hs;
wire        vga_vs;
wire [7:0]  vga_r;
wire [7:0]  vga_g;
wire [7:0]  vga_b;
wire [7:0]  hoffset;
wire [7:0]  voffset;
wire [7:0]  hoffset_rtg;
wire [7:0]  voffset_rtg;

// RTG
wire        rtg_ena;
wire [13:0] crt_cfg;     // HDMI CRT emulation and scaler: OSD video config (CLK_28)
wire [106:0] osd_txt;    // OSD text layer write side (CLK_28, userio_osd.v)
wire        vid_hires;   // Denise BPLCON0 HIRES (CLK_28)
wire        vid_shres;   // Denise BPLCON0 SHRES (CLK_28)

// Audio
wire [15:0] audio_l;
wire [15:0] audio_r;
// wire [15:0] audio_l_mx;
// wire [15:0] audio_r_mx;

// PS2
wire        ps2_dat_i;
wire        ps2_clk_i;
wire        ps2_mdat_i;
wire        ps2_mclk_i;
wire        ps2_dat_o;
wire        ps2_clk_o;
wire        ps2_mdat_o;
wire        ps2_mclk_o;

// keyboard
// wire [7:0]  amiga_key;

// Joystick/mouse input
wire [6:0]  joya;
wire [6:0]  joyb;

// SD Card
wire        sd_miso;
wire        sd_mosi;
wire        sd_clk;
wire        sd_cs;

// I2C
wire        scl_i;
wire        scl_t;
wire        scl_o;
wire        sda_i;
wire        sda_t;
wire        sda_o;
wire        dv_scl_i;
wire        dv_scl_t;
wire        dv_scl_o;
wire        dv_sda_i;
wire        dv_sda_t;
wire        dv_sda_o;

// Display scaler: the PAL/NTSC picture's Video Pos, and the RTG screen's
wire [15:0] vpos_data;
wire [15:0] w_vpos_rtg;     // {vpos, hpos}, as vpos_data: pal_to_ddr's RTG pair

// Floppy /HD activity
wire  floppy_frd;
wire  floppy_fwr;
wire  hd_fwr;
wire  hd_frd;

////////////////////////////////////////
// toplevel assignments               //
////////////////////////////////////////

// Reset button
//assign reset_n = !reset_28; // Only release reset when PLL is stable

// LED
assign led_power = rb_long ? rb_blink : ~led_fpower;	// blinks once the reset button is held 3 s
assign led_fdisk  = ~led_disk;
assign led_user = sd_cs;
assign led_hdisk = ~(hd_frd | hd_fwr);
assign led_core  = ~(floppy_frd | floppy_fwr | hd_fwr | hd_frd);

// PS2 ports tristate
// keyboard
assign ps2_clk1  = ps2_clk_o ? 1'bZ : 1'b0;
assign ps2_clk_i = ps2_clk1;
assign ps2_data1 = ps2_dat_o ? 1'bZ : 1'b0;
assign ps2_dat_i = ps2_data1;

// Mouse
assign ps2_clk2   = ps2_mclk_o ? 1'bZ : 1'b0;
assign ps2_mclk_i = ps2_clk2;
assign ps2_data2  = ps2_mdat_o ? 1'bZ : 1'b0;
assign ps2_mdat_i = ps2_data2;

// SDCard
assign sd_m_clk   = sd_clk;
assign sd_m_cmd   = sd_mosi;
assign sd_miso    = sd_m_d0;
assign sd_m_d1  = 1'b1;
assign sd_m_d2  = 1'b1;
assign sd_m_d3  = sd_cs;


// HDMI CEC clock
assign dv_cecclk  = clk_28;

// Header pin 30 (FPGA L22) sits next to the ADV7511 pixel clock (pin 29) on
// the 2.54 mm header and is a no-connect on the IO board.  Driven low it
// gives the clock a return path one pin away instead of a floating stub.
assign dv_clk_gnd = 1'b0;

// Sync button input to lowest clock
wire button_osd_n;
wire button_reset_n;
sync_buttons sync_buttons_i (
  .clk(clk_28),
  .sys_reset_n_in(button_reset_n_in),
  .button_osd_in(button_osd_in),
  .osd_button(button_osd_n),
  .reset_button_n(button_reset_n)
);

// The reset button: a press is a firmware Reboot, a 3 s hold reloads the
// FPGA from flash (sync_buttons.v reset_button); it no longer drives gen_reset.
// Remote buttons over JTAG (BSCANE2 USER3, a 2-bit DR; Paul 2026-12-15):
// bit 0 holds the reset button down (short press / 3 s hold by how long it
// is held), bit 1 drives the old hard reset (gen_reset) for tests.  The
// RISC-V debug tunnel uses USER4, the debug hub USER1.
// tools/vivado/remote_button.tcl drives it.
wire       jt_sel, jt_shift, jt_update, jt_capture, jt_tdi, jt_tck;
reg  [1:0] jt_sr = 2'b00, jt_q = 2'b00;
(* ASYNC_REG = "TRUE" *) reg [1:0] remote_s1 = 2'b00, remote_s2 = 2'b00;
BSCANE2 #(.JTAG_CHAIN(3)) remote_bscan (
  .SEL(jt_sel), .SHIFT(jt_shift), .UPDATE(jt_update), .CAPTURE(jt_capture),
  .TDI(jt_tdi), .TCK(jt_tck), .TDO(jt_sr[0]),
  .DRCK(), .RESET(), .RUNTEST(), .TMS()
);
always @(posedge jt_tck) begin
  if (jt_sel && jt_capture) jt_sr <= jt_q;
  else if (jt_sel && jt_shift) jt_sr <= {jt_tdi, jt_sr[1]};
  if (jt_sel && jt_update) jt_q <= jt_sr;
end
always @(posedge clk_28) begin
  remote_s1 <= jt_q;
  remote_s2 <= remote_s1;
end

reset_button reset_button_i (
  .clk(clk_28),
  .button_n(button_reset_n & ~remote_s2[0]),
  .btn_n(rb_btn_n),
  .long_held(rb_long),
  .blink(rb_blink),
  .icap_csib(icap_csib),
  .icap_i(icap_din)
);

ICAPE2 #(.ICAP_WIDTH("X32")) icap_reload (
  .CLK(clk_28), .CSIB(icap_csib), .RDWRB(1'b0), .I(icap_din), .O()
);

// UART Either Debug
assign amiga_rx = uart0_rxd;
assign uart0_txd = amiga_tx;

// UART Either Amiga
assign amiga_cts = uart0_cts;
assign uart0_rts = amiga_rts;
assign ctrl_rx = uart1_rxd;
assign uart1_txd = ctrl_tx;

////////////////////////////////////////
// HDMI Clock 74.25MHz                //
////////////////////////////////////////

// wire clk_100_l;
// wire clk_100_g;

// IBUFDS clk_100_ds (
//   .I(clk_100_p),
//   .IB(clk_100_n),
//   .O(clk_100_l)
// );

// BUFG clk_100_bufg (
//   .I(clk_100_l),
//   .O(clk_100_g)
// );

// // Test if the clock works
// reg led_user_r;

// always @(posedge clk_100_g) begin
//   if (reset_button_n == 1'b0) begin
//     led_user_r <= 1'b0;
//   end else begin
//     led_user_r <= 1'b1;
//   end
// end

// assign led_user = led_user_r;


MMCME2_ADV #(
  .BANDWIDTH("OPTIMIZED"),
  // 50 x 13.75 / 4.625 = 148.6486 MHz, not 148.5: signal_generator's 750
  // CEA lines of 1980 pixels at half this clock last one 312-line PAL Amiga
  // frame (19.9790 ms, dll_28 28.359375 MHz) less 148 clocks, so the genlock
  // restart (i_frame_end) trims the last back-porch line by 74 px.  At 148.5
  // MHz the frame was 749 lines with a cut line.  (A Samsung UE32ES6140W TV
  // shows "no signal" with either; still open 2026-12-18.)  312, not 313: an image matched to
  // 313 lines gave 748-line frames and Paul's monitor said "no support"
  // (sim/hdmi_upsample tb_crt_frame +long, -DHP148).  The 74.32 MHz pixel
  // clock is +0.10% from CEA 720p50, inside its +-0.5%.  (2026-12-17:
  // 43.875 / 2 / 7.375 = 148.7288 for the old 1981-pixel lines.)
  .CLKFBOUT_MULT_F(13.75), // VCO 687.5 MHz
  .CLKFBOUT_PHASE(0.000), // No offset
  .CLKIN1_PERIOD(20), // 50      MHz (20 ns)
  .CLKOUT0_DIVIDE_F(4.625), // 148.6486 MHz
  .DIVCLK_DIVIDE(1),
  .REF_JITTER1(0.002),
  .REF_JITTER2(0.010)
) clk_hdmi (
  .PWRDWN(1'b0),
  .RST(1'b0),
  .CLKIN1(clk_50),
  .CLKFBIN(clk_fb_main),
  .CLKFBOUT(clk_fb_main),
  .CLKOUT0(clk_148), //  100 MHz HDMI base clock
  .LOCKED(pll_locked_main)
);

////////////////////////////////////////
// I2C bus logic                      //
////////////////////////////////////////
assign scl_i = io_scl;
assign dv_scl_i = io_scl;
assign io_scl = (scl_t == 1'b0 | dv_scl_t == 1'b0) ? 1'b0 : 1'bZ;
assign sda_i = io_sda;
assign dv_sda_i = io_sda;
assign io_sda = (sda_t == 1'b0 | dv_sda_t == 1'b0) ? 1'b0 : 1'bZ;

////////////////////////////////////////
// Modules                            //
////////////////////////////////////////

// Synchronize reset
gen_reset #(
  .resetCycles(524284)
) myReset (
  .clk(clk_28), // Needs to be crystal clock
  .enable(1'b1),
  .button(remote_s2[1]), // power-on, and the remote hard reset (tests); the button is reset_button's
  .initial_reset(),
  .reset(),
  .nreset(reset_n)
);


// SPI to joystick / mouse input
// Joystick bits(5-0) = fire2,fire,up,down,left,right mapped to GPIO header
// Joystick bits(5-0) = fire2,fire,up,down,left,right mapped to GPIO header
mcp23s17_input my_joystick_ports (
  .clk(clk_28),
  .rst(!reset_n),

  .inta(js_inta),

  .mosi(js_mosi),
  .miso(js_miso),
  .cs(js_cs),
  .sck(js_sck),

  .ready(),

  .joya(joya[5:0]),
  .joyb(joyb[5:0])
);
assign joya[6] = 1'b1;
assign joyb[6] = 1'b1;

// mix_channels my_mix_channels (
//   .clk(clk_114),
//   .rst_n(reset_n),

//   .en(1'b1),

//   .left_in(audio_l),
//   .right_in(audio_r),

//   .left_out(audio_l_mx),
//   .right_out(audio_r_mx)

// );

// i2s transmittor
i2s_tx my_i2s_transmitter (
  .clk(clk_114),
  .rst(!reset_n),

  .prescaler(16),
  .sclk(max_sclk),
  .lrclk(max_lrclk),
  .sdata(max_i2s),

  .left_chan(audio_l),
  .right_chan(audio_r)
);

// Module to configure the ADV7511 and Max9850
i2c_sender myi2c_sender (
  .clk(clk_28),
  .rst(!reset_n),
  .resend(1'b0),
  .read_regs(1'b0),
  // Not dv_int: the table goes out once, at reset, for the boot screen.  After
  // that the host firmware owns the ADV7511 (its hot-plug poll, Shift + '.',
  // the OSD HDMI page).  A re-send on every interrupt edge ran into the
  // firmware's own transfers on this shared, unarbitrated bus (io_scl/io_sda
  // below are a wired AND of both masters) -- and the firmware clears the
  // interrupt flags four times a second, so the edges came with its traffic.
  .dv_int(1'b0),
  .scl_i(dv_scl_i),
  .scl_t(dv_scl_t),
  .scl_o(dv_scl_o),
  .sda_i(dv_sda_i),
  .sda_t(dv_sda_t),
  .sda_o(dv_sda_o)
);

// Video signal to dual data rate
// To save pins on the FPGA
pal_to_ddr my_pal_to_ddr (
  .clk_148(clk_148),
  .clk_114(clk_114),
  .reset(~reset_n),
  // VGA input
  .vga_clk_pixel(vga_pixel),
  // Input PAL
  .i_pal_vsync(!vga_vs),
  .i_pal_hsync(!vga_hs),
  .i_pal_r(vga_r),
  .i_pal_g(vga_g),
  .i_pal_b(vga_b),
  // Video offset
  .i_hoffset(hoffset),
  .i_voffset(voffset),
  .i_hoffset_rtg(hoffset_rtg),
  .i_voffset_rtg(voffset_rtg),
  // RTG
  .i_rtg_enable(rtg_ena),
  // CRT emulation: OSD video config and Denise resolution (CLK_28 domain)
  .i_crt_cfg(crt_cfg),
  .i_pal_hires(vid_hires),
  .i_pal_shres(vid_shres),
  // OSD text layer: its write side (CLK_28)
  .i_osd_clk(clk_28),
  .i_osd_txt(osd_txt),
  //.i_pal_cs(vga_cs),
  // Output HDMI
  .o_clk_pixel(dv_clk),
  .o_de(dv_de),
  .o_vsync(dv_vsync),
  .o_hsync(dv_hsync),
  .o_data(dv_d)
);

// Instatiation of the Minimig Core
minimig_virtual_top
#(
  .hostcpu_rvdebug(HOSTCPU_RVDEBUG),
  .havertg(1'b1),
  .haveaudio(1'b1),
  .havec2p(1'b0),
  .havei2c(1'b1),
  .havevpos(1'b1),
  .havespirtc(1'b1),
  // the SD card on the SD card engine (sdcard_spi + its Gayle DMA), card
  // detect on sd_m_cdet (F23); fpga/openaars/aars_v5.0/xc7a100t/sd_card.xdc
  .SD_ENGINE(1),
  .haveddr3(HAVEDDR3),
  .Z3RAM3_FORCE_OFF(Z3RAM3_FORCE_OFF),
  .z3ram3_size_log2(Z3RAM3_SIZE_LOG2),
  .ap040_has_mmu(AP040_HAS_MMU),
  .ap040_has_fpu(AP040_HAS_FPU),
  .ap040_enable_cache(AP040_ENABLE_CACHE),
  .ap040_post_stores(AP040_POST_STORES),
  .ap040_free_core(AP040_FREE_CORE),
  .ap040_store_buf(AP040_STORE_BUF),
  .ap040_fwd(AP040_FWD),
  .ap040_ras(AP040_RAS),
  .ap040_precise(AP040_PRECISE),
  .ap040_misplit(AP040_MISPLIT),
  .ap040_sb_mmu(AP040_SB_MMU),
  .ap040_copyback(AP040_COPYBACK),
  .ap040_btb(AP040_BTB),
  .ap040_ldx(AP040_LDX),
  .ap040_btfn(AP040_BTFN),
  .ap040_dfp_mis(AP040_DFP_MIS),
  .ap040_walloc(AP040_WALLOC),
  .ap040_xc7(AP040_XC7),
  .ap040_post_chip(AP040_POST_CHIP),
  .ap040_post_ci(AP040_POST_CI),
  .ap040_cwf(AP040_CWF),
  .ap040_faster(AP040_FASTER),
  .ap040_fast_dual(AP040_FAST_DUAL),
  .ap040_fast_dc1atc(AP040_FAST_DC1ATC),
  .ap040_fast_btic(AP040_FAST_BTIC),
  .ap040_fast_ichip(AP040_FAST_ICHIP),
  .cpu_clk_divide(CPU_CLK_DIVIDE),
  .sdram_clk_lead_x10(SDRAM_CLK_LEAD_X10),
  .chip32(CHIP32),
  .CPU040_DEBUG_ILA(CPU040_DEBUG_ILA),
  .DDR3_FASTRAM_ILA(DDR3_FASTRAM_ILA)
) openaars_virtual_top (
  .CLK_IN(clk_50),
  .CLK_28(clk_28),
  .CLK_114(clk_114),
  .PLL_LOCKED(pll_locked_minimig),
  .RESET_N(reset_n),
  .LED_POWER(led_fpower),
  .LED_DISK(led_disk),
  .MENU_BUTTON(button_osd_n),
  .RESET_BUTTON_N(rb_btn_n),
  .CTRL_TX(ctrl_tx),
  .CTRL_RX(ctrl_rx),
  .AMIGA_TX(amiga_tx),
  .AMIGA_RX(amiga_rx),
  .AMIGA_RTS(amiga_rts),
  .AMIGA_CTS(amiga_cts),
  .VGA_PIXEL(vga_pixel),
  .VGA_SELCS(vga_selcs),
  .VGA_CS(vga_cs),
  .VGA_HS(vga_hs),
  .VGA_VS(vga_vs),
  .VGA_R(vga_r),
  .VGA_G(vga_g),
  .VGA_B(vga_b),
  .RTG_ENABLE(rtg_ena),
  .CRT_CFG(crt_cfg),
  .OSD_TXT(osd_txt),
  .VID_HIRES(vid_hires),
  .VID_SHRES(vid_shres),
  .SDRAM_DQ(dr_d),
  .SDRAM_A(dr_a),
  .SDRAM_DQML(dr_dqm[0]),
  .SDRAM_DQMH(dr_dqm[1]),
  .SDRAM_nWE(dr_we_n),
  .SDRAM_nCAS(dr_cas_n),
  .SDRAM_nRAS(dr_ras_n),
  .SDRAM_nCS(dr_cs_n),
  .SDRAM_BA(dr_ba),
  .SDRAM_CLK(dr_clk),
  .SDRAM_CKE(dr_cke),
  .AUDIO_L(audio_l),
  .AUDIO_R(audio_r),
  .PS2_DAT_I(ps2_dat_i),
  .PS2_CLK_I(ps2_clk_i),
  .PS2_MDAT_I(ps2_mdat_i),
  .PS2_MCLK_I(ps2_mclk_i),
  .PS2_DAT_O(ps2_dat_o),
  .PS2_CLK_O(ps2_clk_o),
  .PS2_MDAT_O(ps2_mdat_o),
  .PS2_MCLK_O(ps2_mclk_o),
  .AMIGA_RESET_N(reset_n),
  // .AMIGA_KEY(),
  .AMIGA_KEY_STB(amiga_key_stb),
  // .C64_KEYS(64'hFEDCBA9876543210), // What for ??
  .JOYA(joya),
  .JOYB(joyb),
  .JOYC(7'h7f),
  .JOYD(7'h7f),
// RTC SPI
  .RTC_INT_N(rtc_int_n), // Interrupt from RTC
  .RTC_SPI_CE(rtc_spi_ce), // SPI chip select
  .RTC_SPI_CLK(rtc_spi_clk), // SPI clock
  .RTC_SPI_CMD(rtc_spi_cmd), // CMD or tttI
  .RTC_SPI_DATA0(rtc_spi_data0), // DAT0 or MISO
  .RTC_CLKOUT(rtc_clkout), // PCF2123 programmable clock output
  // SDCARD
  .SD_MISO(sd_miso),
  .SD_MOSI(sd_mosi),
  .SD_CLK(sd_clk),
  .SD_CS(sd_cs),
  .SD_ACK(1'b1),
  .SD_CDET_N(sd_m_cdet),  // low = card inserted (10k pull-up, 100 nF on the board)
  .SCL_I(scl_i),
  .SCL_O(scl_o),
  .SCL_T(scl_t),
  .SDA_I(sda_i),
  .SDA_O(sda_o),
  .SDA_T(sda_t),
  // The ADV7511's INT is active low (open drain): inverted so the host sees
  // 1 = wants servicing.  Uninverted, the idle pin read as a request that
  // no flag explained (serial trace 2026-12-18).
  .I2C_INT(~dv_int),    // the host CPU services the ADV7511 when it raises INT
  .RTC_CS(),
  .VPOS_DATA(vpos_data),
  .VPOS_RTG_DATA(w_vpos_rtg),
  .floppy_frd(),
  .floppy_fwr(),
  .hd_fwr(hd_fwr),
  .hd_frd(hd_frd),
  // DDR3 fast RAM <-> island
  .DDR3_CLK_MEM(ddr3_clk100),
  .DDR3_INIT_DONE(ddr3_init_done),
  .DDR3_REQ_VALID(ddr3_req_valid),
  .DDR3_REQ_WR(ddr3_req_wr),
  .DDR3_REQ_ADDR(ddr3_req_addr),
  .DDR3_REQ_WDATA(ddr3_req_wdata),
  .DDR3_REQ_ACCEPT(ddr3_req_accept),
  .DDR3_RESP_VALID(ddr3_resp_valid),
  .DDR3_RESP_RDATA(ddr3_resp_rdata)
);

////////////////////////////////////////
// DDR3 island                        //
////////////////////////////////////////
// Self-contained: its own PLL off clk_50, its own reset from the board reset
// chain, the vendored DLL-off controller and 7-series PHY, and a BIST.
// The external 128-bit request port is driven by the Zorro-III fast RAM
// backend (rtl/ddr3/ddr3_fastram.v) inside minimig_virtual_top.  The BIST is
// only in the way while bist_busy is high, which needs DDR3_BIST_VIO = 1.
wire         bist_busy;
wire         bist_done;
wire [31:0]  bist_err_count;
wire [31:0]  bist_first_err_addr;
wire [31:0]  bist_first_err_xor;
wire [31:0]  bist_lines_done;

wire         bist_start;
wire [2:0]   bist_pattern;
wire [4:0]   bist_range_log2;
wire         bist_mode;
wire         phy_cfg_valid;
wire [1:0]   phy_dqs_inc;
wire [1:0]   phy_dqs_rst;
wire [1:0]   phy_dq_inc;
wire [1:0]   phy_dq_rst;
wire [2:0]   phy_rdlat;
wire [3:0]   phy_rdsel;

ddr3_top ddr3_island (
  .clk_50(clk_50),
  .reset_n(reset_n),          // board reset chain (gen_reset, active low)

  .clk100(ddr3_clk100),
  .rst100(ddr3_rst100),
  .init_done(ddr3_init_done),
  .pll_locked(ddr3_pll_locked),

  // External request port: the Zorro-III fast RAM cache backend
  .req_valid(ddr3_req_valid),
  .req_wr(ddr3_req_wr),
  .req_addr(ddr3_req_addr),
  .req_wdata(ddr3_req_wdata),
  .req_accept(ddr3_req_accept),
  .resp_valid(ddr3_resp_valid),
  .resp_rdata(ddr3_resp_rdata),

  .bist_start(bist_start),
  .bist_pattern(bist_pattern),
  .bist_range_log2(bist_range_log2),
  .bist_mode(bist_mode),
  .bist_busy(bist_busy),
  .bist_done(bist_done),
  .bist_err_count(bist_err_count),
  .bist_first_err_addr(bist_first_err_addr),
  .bist_first_err_xor(bist_first_err_xor),
  .bist_lines_done(bist_lines_done),

  .phy_cfg_valid(phy_cfg_valid),
  .phy_dqs_inc(phy_dqs_inc),
  .phy_dqs_rst(phy_dqs_rst),
  .phy_dq_inc(phy_dq_inc),
  .phy_dq_rst(phy_dq_rst),
  .phy_rdlat(phy_rdlat),
  .phy_rdsel(phy_rdsel),

  .ddr3_addr(ddr3_addr),
  .ddr3_ba(ddr3_ba),
  .ddr3_ras_n(ddr3_ras_n),
  .ddr3_cas_n(ddr3_cas_n),
  .ddr3_we_n(ddr3_we_n),
  .ddr3_cs_n(),                 // no package pin: strapped low on the module
  .ddr3_cke(ddr3_cke),
  .ddr3_odt(ddr3_odt),
  .ddr3_reset_n(ddr3_reset_n),
  .ddr3_ck_p(ddr3_ck_p),
  .ddr3_ck_n(ddr3_ck_n),
  .ddr3_dm(ddr3_dm),
  .ddr3_dq(ddr3_dq),
  .ddr3_dqs_p(ddr3_dqs_p),
  .ddr3_dqs_n(ddr3_dqs_n)
);

generate
if (DDR3_BIST_VIO) begin : g_ddr3_vio
  // Probe order is the ltx/hardware-manager order; see tools/vivado/build.tcl
  // where the IP is created.  probe_out9 (rdlat) is initialised to 5, the
  // TPHY_RDLAT the PHY is parameterised with.
  vio_ddr3 vio_ddr3_i (
    .clk(ddr3_clk100),
    .probe_in0(bist_busy),
    .probe_in1(bist_done),
    .probe_in2(bist_err_count),
    .probe_in3(bist_first_err_addr),
    .probe_in4(bist_first_err_xor),
    .probe_in5(bist_lines_done),
    .probe_in6(ddr3_init_done),
    .probe_in7(ddr3_pll_locked),
    .probe_out0(bist_start),
    .probe_out1(bist_pattern),
    .probe_out2(bist_range_log2),
    .probe_out3(bist_mode),
    .probe_out4(phy_cfg_valid),
    .probe_out5(phy_dqs_inc),
    .probe_out6(phy_dqs_rst),
    .probe_out7(phy_dq_inc),
    .probe_out8(phy_dq_rst),
    .probe_out9(phy_rdlat),
    .probe_out10(phy_rdsel)
  );
end
else begin : g_no_ddr3_vio
  assign bist_start      = 1'b0;
  assign bist_pattern    = 3'b0;
  assign bist_range_log2 = 5'd28;
  assign bist_mode       = 1'b0;
  assign phy_cfg_valid   = 1'b0;
  assign phy_dqs_inc     = 2'b0;
  assign phy_dqs_rst     = 2'b0;
  assign phy_dq_inc      = 2'b0;
  assign phy_dq_rst      = 2'b0;
  assign phy_rdlat       = 3'd5;
  assign phy_rdsel       = 4'd0;
end
endgenerate

// Assign video position data
assign hoffset = vpos_data[7:0];
assign voffset = vpos_data[15:8];
// the RTG screen's (cfide pos_rtg_q), split the same way
assign hoffset_rtg = w_vpos_rtg[7:0];
assign voffset_rtg = w_vpos_rtg[15:8];

endmodule
