// reset_button bench: run.sh.  Short press, bounce, long press + IPROG words.
`timescale 1ns/1ns
module tb;
reg clk = 0, button_n = 1;
always #5 clk = ~clk;
wire btn_n, long_held, blink, csib;
wire [31:0] din;
reset_button #(.DEBOUNCE(8), .LONG(200), .BLINK_BIT(3)) dut (
    .clk(clk), .button_n(button_n), .btn_n(btn_n), .long_held(long_held),
    .blink(blink), .icap_csib(csib), .icap_i(din));

integer errors = 0, nwords = 0, blinks = 0, presses = 0;
reg [31:0] words [0:15];
reg btn_was = 1, blink_was = 0;
always @(posedge clk) begin
    if (!csib) begin words[nwords] = din; nwords = nwords + 1; end
    if (btn_was && !btn_n) presses = presses + 1;
    if (blink && !blink_was) blinks = blinks + 1;
    btn_was = btn_n; blink_was = blink;
end
task check(input c, input [8*48-1:0] what);
    if (!c) begin $display("FAIL %0s", what); errors = errors + 1; end
endtask
task hold(input integer n); begin button_n = 0; repeat (n) @(posedge clk); button_n = 1; repeat (20) @(posedge clk); end endtask

initial begin
    repeat (5) @(posedge clk);
    hold(5);                                  // bounce: shorter than DEBOUNCE
    check(presses == 0, "bounce gives no press");
    hold(50);                                 // short press
    check(presses == 1 && btn_n, "short press seen and released");
    check(nwords == 0 && !long_held, "short press: no reload");
    hold(400);                                // long press
    check(presses == 2, "long press seen");
    check(blinks >= 2, "LED blinks while held long");
    check(!long_held && !blink, "blink stops on release");
    check(nwords == 8, "8 ICAP words");
    check(words[0]==32'hFFFFFFFF && words[1]==32'h5599AA66 && words[2]==32'h04000000 &&
          words[3]==32'h0C400080 && words[4]==32'h00000000 && words[5]==32'h0C000180 &&
          words[6]==32'h000000F0 && words[7]==32'h04000000, "IPROG sequence");
    hold(400);
    check(nwords == 8, "reload sent once");
    if (errors == 0) $display("PASS reset_button");
    $finish;
end
endmodule
