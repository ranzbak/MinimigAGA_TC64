// sync_buttons.v
// 2021, paul@printf.nl

`default_nettype none
`timescale 10ps/10ps

module sync_buttons (
    input wire clk,
    input wire sys_reset_n_in,
    input wire button_osd_in,
    output wire osd_button,
    output wire reset_button_n
);
(* ASYNC_REG = "TRUE" *) reg [1:0] sys_reset_s;
(* ASYNC_REG = "TRUE" *) reg [1:0] button_osd_s;

// Setup next step
wire [1:0] sys_reset_next = {sys_reset_s[0], sys_reset_n_in};
wire [1:0] button_osd_next = {button_osd_s[0], button_osd_in};

// Apply next sync step
always @(posedge clk) begin
    sys_reset_s <= sys_reset_next;
    button_osd_s <= button_osd_next;
end

// assign output signals
assign osd_button = button_osd_s[1];
assign reset_button_n = sys_reset_s[1];
endmodule

// reset_button -- the board's reset button (Paul 2026-12-15).  It no longer
// resets the design: a hard reset cut the SD card, Gayle and the CPUs off in
// the middle of a transfer and could leave a grey screen only an FPGA reload
// cleared.
//   - btn_n: the press, debounced (low once held DEBOUNCE cycles, high from
//     the first release sample).  It goes to the firmware (cfide PLATFORM
//     bit 3), which does the menu's Reboot on the release.
//   - held LONG cycles (~3 s): long_held, the power LED blinks (blink); on
//     the release the FPGA reloads itself from flash: IPROG through ICAPE2
//     (UG470 table 7-1, each byte bit-swapped for ICAPE2's I port).
// button_n must already be synchronised to clk.
module reset_button #(
    parameter integer DEBOUNCE  = 524288,    // ~18 ms at 28.4 MHz
    parameter integer LONG      = 85000000,  // ~3 s
    parameter integer BLINK_BIT = 22         // ~3.4 Hz
)(
    input  wire        clk,
    input  wire        button_n,
    output reg         btn_n = 1'b1,
    output reg         long_held = 1'b0,
    output wire        blink,
    output reg         icap_csib = 1'b1,     // ICAPE2 CSIB (RDWRB tied low)
    output reg  [31:0] icap_i = 32'hFFFFFFFF
);
reg [27:0] cnt = 28'd0;
reg  [3:0] step = 4'd0;                      // 0 idle, 1..8 the words, 9 done

assign blink = long_held & cnt[BLINK_BIT];

always @(posedge clk) begin
    if (button_n) begin
        cnt <= 28'd0;
        btn_n <= 1'b1;
        long_held <= 1'b0;
        if (long_held && step == 4'd0)
            step <= 4'd1;
    end else begin
        cnt <= cnt + 28'd1;
        if (cnt == DEBOUNCE - 1)
            btn_n <= 1'b0;
        if (cnt == LONG - 1)
            long_held <= 1'b1;
    end

    if (step != 4'd0 && step != 4'd9)
        step <= step + 4'd1;
    icap_csib <= !(step != 4'd0 && step != 4'd9);
    case (step)
        4'd2: icap_i <= 32'h5599AA66;            // sync      AA995566
        4'd3: icap_i <= 32'h04000000;            // NOOP      20000000
        4'd4: icap_i <= 32'h0C400080;            // WBSTAR    30020001
        4'd5: icap_i <= 32'h00000000;            //  = 0, the flash's start
        4'd6: icap_i <= 32'h0C000180;            // CMD       30008001
        4'd7: icap_i <= 32'h000000F0;            //  IPROG    0000000F
        4'd8: icap_i <= 32'h04000000;            // NOOP      20000000
        default: icap_i <= 32'hFFFFFFFF;         // dummy
    endcase
end
endmodule
