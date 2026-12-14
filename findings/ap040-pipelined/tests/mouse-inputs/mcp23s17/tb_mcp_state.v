`timescale 1ps/1ps
// MCP23S17 model with the register state that survives an FPGA reload
// (BANK, IPOL, GPPU, ...: only the chip's own power-on reset clears them) +
// the board's mcp23s17_input.  +CASE=n picks the chip state the FPGA finds:
//   0 power-on defaults
//   1 IOCON = 0xFF (BANK=1, SEQOP=1, HAEN=1, ...), registers otherwise default
//   2 IPOLA = 0x70 (left, right, fire2 of port A inverted)
//   3 IOCON = 0x80 (BANK=1 only)
//   4 GPPUA = 0 and BANK=1 (pull-ups off, floating pins read 0)
//   5 IODIRA = 0E (GPA0, GPA4-7 outputs driving 0): the v4 board 2026-12-14
// Nothing is plugged in: every pin is open (reads 1 with its pull-up, FLOATV
// without).  Pass: joya == joyb == 6'b111111 after the init, and again after
// a reset button press in the middle of a transfer.
module tb_mcp_state;
parameter integer TV_PS = 60000;
parameter FLOATV = 1'b0;
reg clk = 0; always #17621 clk = ~clk;   // 28.375 MHz
reg rst = 1;
wire mosi, cs, sck, miso;
wire [5:0] joya, joyb;
defparam dut.REINIT_BITS = 6;   // re-init every 64 read pairs in the bench
mcp23s17_input dut(.clk(clk), .rst(rst), .inta(1'b1), .mosi(mosi), .miso(miso), .cs(cs), .sck(sck), .ready(), .joya(joya), .joyb(joyb));

// ---- the MCP23S17: physical registers in BANK=0 order, index 0..21 ----
reg [7:0] r [0:21];
reg [7:0] press_a = 0;   // pins held low by a button
wire bank = r[10][7];
// address -> physical index, -1 = unimplemented
function integer phys; input [7:0] a; begin
  if (!bank) phys = (a <= 8'h15) ? a : -1;
  else if (a[3:0] <= 4'hA && a[7:5] == 0) phys = a[3:0] * 2 + a[4];
  else phys = -1;
end endfunction
function [7:0] pins; input port; integer i; begin
  for (i = 0; i < 8; i = i + 1) pins[i] = !r[port][i] ? r[20 + port][i] : (port == 0 && press_a[i]) ? 1'b0 : r[12 + port][i] ? 1'b1 : FLOATV;  // IODIR 0: OLAT drives; GPPU
end endfunction
function [7:0] rdreg; input [7:0] a; integer p; begin
  p = phys(a);
  if (p == 18 || p == 19) rdreg = pins(p - 18) ^ r[2 + p - 18];   // GPIO ^ IPOL
  else if (p < 0) rdreg = 8'h00;
  else rdreg = r[p];
end endfunction
task wrreg; input [7:0] a; input [7:0] v; integer p; begin
  p = phys(a);
  if (p == 10 || p == 11) begin r[10] = v; r[11] = v; end   // IOCON at both
  else if (p >= 0 && p != 14 && p != 15 && p != 16 && p != 17 && p != 18 && p != 19) r[p] = v;
end endtask

integer bitn, k; reg [7:0] sh, adr; reg rd; reg so = 1'b1; reg drive = 0;
assign miso = drive ? so : 1'b1;
always @(negedge cs) begin bitn = 0; sh = 0; drive = 0; end
always @(posedge cs) drive = 0;
reg [7:0] ob; integer obit;
always @(posedge sck) if (!cs) begin
  sh = {sh[6:0], mosi}; bitn = bitn + 1;
  if (bitn % 8 == 0) begin
    if (bitn == 8) rd = sh[0];
    else if (bitn == 16) adr = sh;
    else begin
      if (!rd) wrreg(adr, sh);
      if (!r[10][5]) adr = adr + 1;   // SEQOP = 0: the pointer moves on
    end
  end
end
always @(negedge sck) if (!cs && rd && bitn >= 16) begin
  if (bitn % 8 == 0) begin ob = rdreg(adr); obit = 7; end
  drive <= #(TV_PS) 1'b1;
  so <= #(TV_PS) ob[obit];
  obit = obit - 1;
end

integer cse;
initial begin
  for (k = 0; k < 22; k = k + 1) r[k] = 8'h00;
  r[0] = 8'hFF; r[1] = 8'hFF;              // IODIR power-on: inputs
  if (!$value$plusargs("CASE=%d", cse)) cse = 0;
  case (cse)
    1: begin r[10] = 8'hFF; r[11] = 8'hFF; end
    2: r[2] = 8'h70;
    3: begin r[10] = 8'h80; r[11] = 8'h80; end
    4: begin r[10] = 8'h80; r[11] = 8'h80; r[12] = 0; r[13] = 0; end
    5: begin r[0] = 8'h0E; r[10] = 8'h52; r[11] = 8'h52; r[12] = 8'hFF; r[13] = 8'hFF; end   // the board: IODIRA 0E, rest as the old init leaves it
  endcase
end

integer fails = 0;
task check; input [255:0] what; begin
  if (joya !== 6'b111111 || joyb !== 6'b111111) begin
    fails = fails + 1;
    $display("FAIL case %0d %0s: joya=%b joyb=%b IOCON=%02x IPOLA=%02x GPPUA=%02x IODIRA=%02x", cse, what, joya, joyb, r[10], r[2], r[12], r[0]);
  end else
    $display("ok   case %0d %0s: joya=%b joyb=%b IOCON=%02x IPOLA=%02x GPPUA=%02x IODIRA=%02x", cse, what, joya, joyb, r[10], r[2], r[12], r[0]);
end endtask
integer t;
initial begin
  #(200000) rst = 0;
  #(3000000000);                // 3 ms: the init and many reads
  check("after init");
  // the reset button in the middle of a write or a read, 20 times
  for (t = 0; t < 20; t = t + 1) begin
    #(37000000 + t * 3100000) rst = 1;
    #(300000) rst = 0;
  end
  #(3000000000);
  check("after resets");
  $display("rb_first=%016x rb_last=%016x", dut.rb_first, dut.rb_last);
  press_a = 8'h40;              // pin 9 of port A (right button) pressed
  #(1000000000);
  if (joya !== 6'b011111) begin fails = fails + 1; $display("FAIL case %0d press: joya=%b", cse, joya); end
  else $display("ok   case %0d press: joya=%b", cse, joya);
  press_a = 0;
  r[2] = 8'h70;                 // the chip loses IPOLA at run time
  #(6000000000);                // > 2^REINIT_BITS read pairs (bench: 6 bits)
  check("after run-time IPOLA loss");
  $display("RESULT case %0d: %0s", cse, fails ? "FAIL" : "PASS");
  $finish;
end
endmodule
