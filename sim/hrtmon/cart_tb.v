// cart.v on the 68040: no interrupt acknowledge cycle reaches it (the bridge
// answers AVEC itself).  A freeze must raise int7, answer the NMI vector read
// at VBR+$7C with $00A1000C, drop int7 on that read, and leave the overlay on
// the first read of the cartridge; a freeze nobody takes times out.
`timescale 1ns/1ps
module cart_tb;
reg clk = 0, clk7_en = 0, rst = 1, rd = 0, freeze = 0;
reg [23:1] adr = 0;
reg [31:0] vbr = 32'h0;
wire [15:0] dout; wire int7, sel_cart, ovr;
integer fails = 0, n = 0;
always #5 clk = ~clk;
always @(posedge clk) begin n = n + 1; clk7_en <= (n % 4) == 0; end
cart dut(.clk(clk), .clk7_en(clk7_en), .clk7n_en(1'b0), .cpu_rst(rst),
  .cpu_address(adr), .cpu_address_in(adr), ._cpu_as(!rd), .cpu_rd(rd),
  .cpu_hwr(1'b0), .cpu_lwr(1'b0), .cpu_vbr(vbr), .reg_address_in(8'd0),
  .reg_data_in(16'd0), .dbr(1'b0), .ovl(1'b0), .freeze(freeze), .cpuhlt(1'b0),
  .cart_data_out(dout), .int7(int7), .sel_cart(sel_cart), .ovr(ovr));
task cyc(input integer k); repeat (4*k) @(posedge clk); endtask
task read(input [23:0] a, output [15:0] d); begin
  adr = a[23:1]; rd = 1; cyc(4); d = dout; rd = 0; adr = 0; cyc(2); end endtask
task check(input c, input [8*48-1:0] what); if (!c) begin fails = fails + 1; $display("FAIL: %0s", what); end endtask
task freeze_press; begin freeze = 1; cyc(3); freeze = 0; cyc(3); end endtask
reg [15:0] hi, lo, x;
integer round;
initial begin
  cyc(4); rst = 0; cyc(4);
  for (round = 0; round < 2; round = round + 1) begin   // a second freeze too
    vbr = round ? 32'h0800_1000 : 32'h0;               // an OS that moved the VBR
    freeze_press;
    check(int7, "int7 raised by the freeze");
    read(24'h000400, x);
    check(int7, "int7 held over an unrelated read");
    read(vbr[23:0] + 24'h7C, hi); read(vbr[23:0] + 24'h7E, lo);
    check({hi, lo} == 32'h00A1000C, "NMI vector answered with $00A1000C");
    check(!int7, "int7 dropped by the vector read");
    read(24'hA1000C, x);                                // HRTmon's first fetch
    read(vbr[23:0] + 24'h7C, x);
    check(x == 16'h0000, "overlay off after the first cartridge read");
    cyc(50);
  end
  freeze_press;                                         // nobody takes it
  repeat (1100000) @(posedge clk7_en);
  check(!int7, "int7 times out");
  read(24'h00007C, x);
  check(x == 16'h0000, "overlay times out");
  $display("CART_HRTMON %s (%0d failures)", fails ? "FAIL" : "PASS", fails);
  $finish;
end
endmodule
