// Pause (E1 14 77 E1 F0 14 F0 77) must not toggle Num Lock nor reach the
// Amiga as Ctrl; keys after it, and Num Lock itself, still work.
`timescale 1ns/1ps
module kbd_pause_tb;
reg clk = 0, clk7_en = 0, rst = 1, en = 0; reg [7:0] key = 0;
wire valid, ctrl, aleft, aright, caps, numlock, osd_strobe, freeze;
wire [7:0] akey, osd_ctrl; wire _lmb, _rmb; wire [5:0] _joy2, mou_emu, joy_emu;
integer fails = 0, nvalid = 0, n = 0;
always #5 clk = ~clk;
always @(posedge clk) begin n = n + 1; clk7_en <= (n % 4) == 0; end
always @(posedge clk) if (clk7_en && valid) nvalid = nvalid + 1;
ciaa_ps2keyboard_map dut(.clk(clk), .clk7_en(clk7_en), .reset(rst), .enable(en),
  .ps2key(key), .valid(valid), .akey(akey), .ctrl(ctrl), .aleft(aleft),
  .aright(aright), .caps(caps), .numlock(numlock), .osd_ctrl(osd_ctrl),
  .osd_strobe(osd_strobe), ._lmb(_lmb), ._rmb(_rmb), ._joy2(_joy2),
  .freeze(freeze), .mou_emu(mou_emu), .joy_emu(joy_emu));
task send(input [7:0] b); begin
  @(posedge clk7_en); key = b; @(posedge clk); en = 1; @(posedge clk7_en); @(posedge clk); en = 0;
  repeat (40) @(posedge clk); end endtask
task check(input c, input [8*48-1:0] what); if (!c) begin fails = fails + 1; $display("FAIL: %0s", what); end endtask
initial begin
  repeat (20) @(posedge clk); rst = 0; repeat (20) @(posedge clk);
  send(8'hE1); send(8'h14); send(8'h77); send(8'hE1); send(8'hF0); send(8'h14); send(8'hF0); send(8'h77);
  check(!numlock, "Pause leaves Num Lock alone");
  check(nvalid == 0, "Pause sends nothing to the Amiga");
  send(8'h1C); send(8'hF0); send(8'h1C);                // A down, up
  check(nvalid == 2, "A after Pause reaches the Amiga");
  send(8'h77); send(8'hF0); send(8'h77);                // Num Lock itself
  check(numlock, "Num Lock still toggles");
  send(8'hE0); send(8'h7E); send(8'hE0); send(8'hF0); send(8'hE0); send(8'h7E); // Ctrl+Break
  check(!freeze, "Ctrl+Break released");
  $display("KBD_PAUSE %s (%0d failures)", fails ? "FAIL" : "PASS", fails);
  $finish;
end
endmodule
