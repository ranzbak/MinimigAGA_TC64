module Autoconfig_ROM
#(
	// The third Zorro-III RAM board is the DDR3 fast RAM board, not the
	// "leftover SDRAM" board.  It is then advertised with the same shape as
	// the first ZIII board (16 MB, extended size, logical size = physical),
	// which the OS is known to accept, instead of the 2/4 MB entry.
	// See findings/ddr3/z3ram3-on-ddr3-plan.md.
	parameter Z3RAM3_DDR3 = 1'b0,
	// The DDR3 board's size, log2 of bytes: 24 = 16 MB .. 28 = 256 MB.  The
	// Zorro-III extended size code is log2 - 24 (000 = 16 MB, 100 = 256 MB).
	parameter Z3RAM3_DDR3_LOG2 = 24
)
(
	input clk,
	input [3:0] d,
	input [8:0] a_read, a_write,
	input we,
	output [3:0] q
);

reg [3:0] ram[(2**9)-1:0] /* synthesis ramstyle = "auto" */;
// Set to "logic" if you don't want to use a RAM block for this.
integer j;

localparam z2base='h00;
localparam z3base='h40;
localparam z3base2='h80;
localparam z3base3='hc0;
localparam ethbase='h100;
localparam sndbase='h140;

initial
begin

	// Default to 1111 for any addresses not specifically set
	for(j = 0; j < 2**9; j = j+1)
		ram[j] = 4'b1111;

	// Use the upper two bits as an index
	// so 00 is ZII RAM, 01 is ZIII RAM and 10 is ETH
	// with a NULL board at 11 to terminate the chain.

	// Up to 8 meg of 24-bit Fast RAM

	ram[z2base+'h0] = 4'b1110;  // Zorro-II card, add mem, no ROM
	ram[z2base+'h2/2] = 4'b0000;    // 0110 => 2MB, 0111 => 4MB, 0000 => 8MB
	ram[z2base+'h10/2] = 4'b1110;   // Manufacturer ID: 0x139c
	ram[z2base+'h12/2] = 4'b1100;
	ram[z2base+'h14/2] = 4'b0110;
	ram[z2base+'h16/2] = 4'b0011;
	ram[z2base+'h26/2] = 4'b1110;   // Serial no: 1


	// 16 meg of 32-bit Fast RAM

	ram[z3base+'h0] = 4'b1010;  // Zorro-III card, add mem, no ROM
	ram[z3base+'h2/2] = 4'b0000;    // 8MB (extended to 16 in reg 08)
	ram[z3base+'h4/2] = 4'b1110;    // ProductID = 0x10 (only setting upper nybble)
	ram[z3base+'h8/2] = 4'b0000;    // Memory card, not silenceable, extended size (16 meg), reserved
	ram[z3base+'ha/2] = 4'b1111;    // 0000 - logical size matches physical size
	ram[z3base+'h10/2] = 4'b1110;   // Manufacturer ID: 0x139c
	ram[z3base+'h12/2] = 4'b1100;
	ram[z3base+'h14/2] = 4'b0110;
	ram[z3base+'h16/2] = 4'b0011;
	ram[z3base+'h26/2] = 4'b1101;   // Serial no: 2


	// Extra 32 meg of RAM for 64-meg platforms

	ram[z3base2+'h0] = 4'b1010; // Zorro-III card, add mem, no ROM
	ram[z3base2+'h2/2] = 4'b0001;   // 64kb (extended to 32 meg in reg 08)
	ram[z3base2+'h4/2] = 4'b1110;   // ProductID = 0x11
	ram[z3base2+'h6/2] = 4'b1110;   // ProductID = 0x11
	ram[z3base2+'h8/2] = 4'b0000;   // Memory card, not silenceable, extended size (16 meg), reserved
	ram[z3base2+'ha/2] = 4'b1111;   // 0000 - logical size matches physical size
	ram[z3base2+'h10/2] = 4'b1110;  // Manufacturer ID: 0x1399
	ram[z3base2+'h12/2] = 4'b1100;
	ram[z3base2+'h14/2] = 4'b0110;
	ram[z3base2+'h16/2] = 4'b0110;
	ram[z3base2+'h26/2] = 4'b1011;  // Serial no: 4


	// Third ZIII board.  Z3RAM3_DDR3 = 0: 2 or 4 meg of 32-bit Fast RAM
	// (unused RAM in Bank 0), the size nibble at 'ha/2 being rewritten at
	// run time by minimig_autoconfig.v.  Z3RAM3_DDR3 = 1: the DDR3 board,
	// 2^Z3RAM3_DDR3_LOG2 bytes (extended size code Z3RAM3_DDR3_LOG2 - 24
	// plus the extended-size flag in register 08); minimig_autoconfig.v
	// leaves the size alone in that case.  Product ID (0x11), manufacturer
	// (0x1399) and serial (3) stay as they are either way, so the board is
	// always distinguishable from the first ZIII board (0x10 / 0x139c / 2).

	ram[z3base3+'h0] = 4'b1010; // Zorro-III card, add mem, no ROM
	ram[z3base3+'h2/2] = Z3RAM3_DDR3 ? Z3RAM3_DDR3_LOG2 - 24 // extended size code (flag in reg 08)
	                                 : 4'b0111;   // 4MB
	ram[z3base3+'h4/2] = 4'b1110;   // ProductID = 0x11
	ram[z3base3+'h6/2] = 4'b1110;   // ProductID = 0x11
	ram[z3base3+'h8/2] = Z3RAM3_DDR3 ? 4'b0000    // memory, not silenceable, extended size, reserved
	                                 : 4'b0010;   // Memory card, not silenceable, reserved
	ram[z3base3+'ha/2] = Z3RAM3_DDR3 ? 4'b1111    // 0000 - logical size matches physical size
	                                 : 4'b1000;   // 0111 - 2 meg
	ram[z3base3+'h10/2] = 4'b1110;  // Manufacturer ID: 0x1399
	ram[z3base3+'h12/2] = 4'b1100;
	ram[z3base3+'h14/2] = 4'b0110;
	ram[z3base3+'h16/2] = 4'b0110;
	ram[z3base3+'h26/2] = 4'b1100;  // Serial no: 3


	// Ethernet

	ram[ethbase+'h0] = 4'b1000; // Zorro-III card, no link, no ROM
	ram[ethbase+'h2/2] = 4'b0001;   // Next board not related, size 'h40k
	ram[ethbase+'h4/2] = 4'b1101;   // ProductID = 0x20 (only setting upper nybble)
	ram[ethbase+'h8/2] = 4'b1110;   // Not memory, silenceable, normal size, Zorro III
	ram[ethbase+'ha/2] = 4'b1101;   // logical size 'h40k

	ram[ethbase+'h10/2] = 4'b1110;  // Manufacturer ID: 0x139c
	ram[ethbase+'h12/2] = 4'b1100;
	ram[ethbase+'h14/2] = 4'b0110;
	ram[ethbase+'h16/2] = 4'b0011;

	ram[ethbase+'h26/2] = 4'b1100;  // Serial no: 3

	// Toccata sound card

	ram[sndbase+'h0] = 4'b1100; // Zorro-II card, no link, no ROM
	ram[sndbase+'h2/2] = 4'b0001; // Next board not related, size 'h64k
	// Inverted from here on
	ram[sndbase+'h6/2] = 4'b0011; // Lower byte product number
	// ram[ethbase+'h8/2] = 4'b1111;   // Not memory, silenceable, normal size, Zorro II

	ram[ethbase+'ha/2] = 4'b1101;   // logical size 64k

	ram[sndbase+'h10/2] = 4'b1011; // Manufacturer ID: 0x4754
	ram[sndbase+'h12/2] = 4'b1000;
	ram[sndbase+'h14/2] = 4'b1010;
	ram[sndbase+'h16/2] = 4'b1011;

// ram[sndbase+'h26/2] = 4'b0100;  // Serial no: 11
// ram[sndbase+'h26/2] = 4'b0000;  // Serial no: 11


// Toccata sound card auto configuration ROM
// 0x00, 0x02, 0xc1,
// 0x04, 0x06, 12,
// 0x08, 0x0a, 0,
// 0x0c, 0x0e, 0,
// 0x10, 0x12, 18260 >> 8,
// 0x14, 0x16, 0x18260 & 255

end

reg [3:0] q_loc;
reg [8:0] a_loc;
always @ (posedge clk)
begin
	a_loc<=a_read;
	if (we)
		ram[a_write] <= d;
	q_loc<=ram[a_loc];
end

assign q = q_loc;

endmodule
