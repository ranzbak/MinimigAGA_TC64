// hostcache bench (run.sh): a reset while a request is open (sdram_req high)
// must not leave the cache unable to start the next one (2026-12-15 board
// hang: the boot ROM's first SDRAM access never acked after a button reset).
`timescale 1ns/1ns
module tb;
reg clk = 0; always #4 clk = ~clk;
reg reset_n = 0, req = 0, wr = 0;
reg [24:2] a = 0;
wire [31:0] q;
wire ack, sdram_req;
reg  sdram_ack = 0;
reg  [15:0] sdram_d = 16'h1234;
hostcache dut (.sysclk(clk), .reset_n(reset_n), .a(a), .q(q), .req(req), .wr(wr),
               .ack(ack), .sdram_d(sdram_d), .sdram_req(sdram_req), .sdram_ack(sdram_ack));

// the SDRAM controller's HOST slot: an ack pulse every 16 cycles while requested
reg [3:0] ph = 0;
always @(posedge clk) begin
    ph <= ph + 1'b1;
    sdram_ack <= sdram_req && ph == 4'd15;
end

// the FPGA powers these up 0 (no initial value in the RTL: X here)
initial begin dut.sdram_req = 1'b0; dut.complete = 1'b0; end

integer errors = 0;
// ack is a 1 ns pulse in simulation (hostcache's "ack <= #1 1'b0" default
// before "ack <= 1'b1"; a full cycle in synthesis): latch its edge
reg got = 0;
always @(posedge ack) got = 1;
task access(input w, input [24:2] addr, input [8*40-1:0] what);
    integer n;
    begin
        @(posedge clk); a <= addr; wr <= w; req <= 1; got = 0;
        n = 0;
        while (!got && n < 4000) begin @(posedge clk); n = n + 1; end
        if (!got) begin $display("FAIL %0s: no ack in 4000 cycles (sdram_req %b)", what, sdram_req); errors = errors + 1; end
        req <= 0; @(posedge clk); @(posedge clk);
    end
endtask

initial begin
    repeat (10) @(posedge clk); reset_n <= 1;
    repeat (600) @(posedge clk);                 // the tag flush
    access(1, 23'h040000, "write after power-up");
    access(0, 23'h040100, "read after power-up");
    // a read miss: reset while its request is open, before the SDRAM acks
    @(posedge clk); a <= 23'h040200; wr <= 0; req <= 1;
    wait (sdram_req); @(posedge clk);
    reset_n <= 0; req <= 0;
    repeat (5) @(posedge clk); reset_n <= 1;
    repeat (600) @(posedge clk);
    access(1, 23'h040000, "write after a reset mid-request");
    access(0, 23'h040300, "read after a reset mid-request");
    if (errors == 0) $display("PASS hostcache");
    $finish;
end
endmodule
