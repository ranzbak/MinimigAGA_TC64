`timescale 1ns / 1ps
// signal_generator genlocked to a frame end every +period=<clk_148 clocks>,
// as pal_to_ddr.sv instantiates it.  Lines are CEA's 1980 px (3960 clocks).
//   +matched: the 312-line PAL frame at clk_hdmi's 148.6486 MHz (2969852 =
//     750 lines - 148 clocks): every line 3960 clocks but the frame's last,
//     which the restart trims by under 160 clocks; 750 lines per frame;
//     vsync 5 lines (CEA front porch) after the last DE line.
//   without: report only (148.5 MHz: 2966883 clocks, 749.2 lines -> a stub).
// "ALL TESTS PASSED" or FAIL.
module tb_siggen_genlock;
reg clk = 0, reset = 1, fend = 0;
always #3.364 clk = ~clk;
integer period, frames = 0, cnt = 0, fails = 0;

wire hs, vs, de;
signal_generator #(.PAL_HZ_ACT_PIX(1280), .PAL_HZ_FRONT_PORCH(440), .PAL_HZ_FRONT_PORCH60(110),
    .PAL_HZ_SYNC_WIDTH(40), .PAL_HZ_BACK_PORCH(220), .PAL_VT_TOP(15), .PAL_VT_ACT_LN(720),
    .PAL_VT_FRONT_PORCH(5), .PAL_VT_SYNC_WIDTH(5), .PAL_VT_BACK_PORCH(20))
  dut (.clk(clk), .reset(reset), .i_hz60(1'b0), .i_r(8'h11), .i_g(8'h22), .i_b(8'h33),
       .i_frame_end(fend), .o_hsync(hs), .o_vsync(vs), .o_x(), .o_y(), .o_frame(),
       .o_r(), .o_g(), .o_b(), .o_adv_clk(), .o_adv_de(de));

always @(posedge clk) begin
	fend <= 0;
	if (!reset) begin
		cnt <= cnt + 1;
		if (cnt == period - 1) begin cnt <= 0; fend <= 1; frames <= frames + 1; end
	end
end

// line lengths (hsync rising edge to the next), lines per frame (vsync edges)
reg hs_d = 0, vs_d = 0, de_d = 0;
integer fp = 0, fp_bad = 0;   // hsyncs from the last DE line's end to vsync
integer t = 0, last_hs = -1, lines = 0, len, minlen = 1 << 30, maxlen = 0;
integer trimmed = 0, frame_lines_bad = 0, frames_seen = 0;
always @(posedge clk) begin
	t <= t + 1;
	hs_d <= hs; vs_d <= vs; de_d <= de;
	if (de_d && !de) fp <= 0;
	else if (hs && !hs_d) fp <= fp + 1;
	if (hs && !hs_d) begin
		if (last_hs >= 0 && frames >= 3) begin
			len = t - last_hs;
			if (len < minlen) minlen = len;
			if (len > maxlen) maxlen = len;
			if (len != 3960) trimmed = trimmed + 1;
		end
		last_hs <= t;
		lines <= lines + 1;
	end
	if (vs && !vs_d) begin
		if (frames >= 3) begin
			frames_seen = frames_seen + 1;
			if (lines != 750) frame_lines_bad = frame_lines_bad + 1;
			if (fp != 5) fp_bad = fp_bad + 1;
		end
		lines <= (hs && !hs_d) ? 1 : 0;   // vsync rises with its line's hsync
	end
end

initial begin
	if (!$value$plusargs("period=%d", period)) period = 2969852;
	#100 reset = 0;
	wait (frames == 8);
	$display("period %0d: frames %0d, not 750 lines: %0d, lines not 3960 clocks: %0d, shortest %0d, longest %0d, front porch not 5: %0d (last %0d)",
	         period, frames_seen, frame_lines_bad, trimmed, minlen, maxlen, fp_bad, fp);
	if ($test$plusargs("matched")) begin
		if (minlen < 3960 - 160 || maxlen != 3960) begin $display("FAIL: a line off by more than the trim"); fails = fails + 1; end
		if (trimmed > frames_seen + 1)          begin $display("FAIL: more than one trimmed line per frame"); fails = fails + 1; end
		if (frame_lines_bad != 0)               begin $display("FAIL: a frame not 750 lines"); fails = fails + 1; end
		if (fp_bad != 0)                        begin $display("FAIL: vsync not 5 lines after the last DE line"); fails = fails + 1; end
		if (fails == 0) $display("ALL TESTS PASSED");
	end
	$finish;
end
endmodule
