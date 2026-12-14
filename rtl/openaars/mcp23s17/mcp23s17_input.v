/********************************************/
/* mcp23s17_input.v                         */
/* MCP23s17 SPI bridge module               */
/*                                          */
/* 2019-2023, ranzbak@gmail.com             */
/********************************************/

module mcp23s17_input (
    input  wire           clk, // 28MHz Clock in
    input  wire           rst, // Reset ah

    // Interrupt from mcp23s17
    input  wire           inta,

    // SPI Interface
    output wire           mosi,
    input  wire           miso,
    output reg            cs,
    output wire           sck,

    // State
    output wire           ready, // Goes high when the MCP23S17 is configured

    // Joystick I/O
    output reg  [  5:0]   joya, // Joystick 1 output
    output reg  [  5:0]   joyb // Joystick 2 output
);

// Defines
localparam  MCP_ADDR  = 3'b000;
localparam  MCP_READ  = 1'b1;
localparam  MCP_WRITE = 1'b0;

// MCP23S17 Register addresses (Bank = 0)
localparam [7:0]
REG_ADR_IODIRA  = 8'h00, // IO direction
REG_ADR_IODIRB  = 8'h01,
REG_ADR_INTENA  = 8'h04, // Interrupt enable on bits
REG_ADR_INTENB  = 8'h05,
REG_ADR_GPPUA   = 8'h0C, // Pull-up registers enable
REG_ADR_GPPUB   = 8'h0D,
REG_ADR_INTCAPA = 8'h10, // Latched GPIO registers
REG_ADR_INTCAPB = 8'h11,
REG_ADR_GPIOA   = 8'h12, // GPIO registers
REG_ADR_GPIOB   = 8'h13,
REG_ADR_IOCON   = 8'h0A, // Configuration register
REG_ADR_IPOLA   = 8'h02, // Input polarity (1 = the pin reads inverted)
REG_ADR_IPOLB   = 8'h03,
REG_ADR_IOCON_B1 = 8'h05; // IOCON when the chip is in BANK=1 (GPINTENB in BANK=0)

// The chip keeps every register until its OWN power-on reset (its RESET pin
// is tied high on the board): an FPGA reset or reload does not clear them,
// so the init must set every one it relies on, and every write must reach
// the chip.  Found 2026-12-14 on the v4 board (right mouse button held, only
// a power-off cleared it): the chip read port A as 0E -- GPA0 (nothing on
// it) and GPA4-7 low with the pull-ups on, i.e. IODIRA had those pins as
// OUTPUTS driving OLATA = 0.  The init's FIRST transfer is the IODIRA write,
// and cs had no initial or reset value: after a load, and after a reset in
// the middle of a transfer (most of the time), that write went out without a
// CS edge of its own and the chip never took it -- so IODIRA was never
// written, and a bad value in it stayed until power-off.  (How it got there
// is not known: a glitch on the SPI lines at power-up or a hot plug.)  Now:
//  - cs starts and resets high, so every transfer has its CS edge;
//  - IOCON is written at its BANK=1 address first (a chip in BANK=1 maps
//    0x05 to IOCON, and the old INTENB = FF write there kept it in BANK=1),
//    then at its BANK=0 one; both polarity registers are cleared;
//  - the whole init is redone every ~0.6 s, so a register the chip loses at
//    run time comes back too.

// MCP23S17 Config values
localparam [7:0]
REG_VAL_IODIRA = 8'hFF, // All IO pins input
REG_VAL_IODIRB = 8'hFF,
REG_VAL_INTENA = 8'hFF, // Trigger interrupt any input change
REG_VAL_INTENB = 8'hFF,
REG_VAL_GPPUA  = 8'hFF, // All pull up resitors high
REG_VAL_GPPUB  = 8'hFF,
REG_VAL_IOCON  = 8'b01010010; // {BANK, MIRROR, SEQOP, DISSLW, HAEN, ODR, INTPOL, Unused}

// SPI
reg  [7:0]  TX_Byte;
reg         TX_DV;
wire        TX_Ready;
wire        RX_DV;
wire [7:0]  RX_Byte;

// State machine registers
// reg         st_done; // Stage done, move to next stage
reg         st_dv; // Data valid
reg         st_wait; // 1 when wait is active
reg [4:0]   st_seq; // Sequence number of read data
reg [5:0]   st_wait_cnt; // Wait before starting new transaction
reg [7:0]   st_data; // Received data

// Joystick
reg [7:0]   joya_raw;
reg [7:0]   joyb_raw;

initial begin
    joya_raw = 8'hff;
    joyb_raw = 8'hff;
end

// Meta stability
    (* ASYNC_REG = "true" *) reg [1:0] inta_s;
(* ASYNC_REG = "true" *) reg [1:0] miso_s;
wire [1:0] inta_next = {inta_s[0], inta};
wire [1:0] miso_next = {miso_s[0], miso};
// reg         inta_;
// reg         inta_s; // Stable inta signal
// reg         miso_;
// reg         miso_s;
always @(posedge clk) begin
    inta_s <= inta_next;
    miso_s <= miso_next;
end

// MCP23S17 State machine
localparam [4:0]
ST_IDLE        = 0,
ST_SET_IODIRA  = 1,
ST_SET_IODIRB  = 2,
ST_SET_INTENA  = 3,
ST_SET_INTENB  = 4,
ST_SET_GPPUA   = 5,
ST_SET_GPPUB   = 6,
ST_SET_IOCON   = 7,
ST_SET_IPOLA   = 8,
ST_SET_IPOLB   = 9,
ST_WAITINT     = 10,
ST_READ_GPIOA  = 11,
ST_READ_GPIOB  = 12,
ST_DONE        = 13,
ST_RB0         = 14, // .. ST_RB0 + 7: the read-back after a reset
ST_SET_IOCON_B1 = 22;

reg [4:0] mcp_state;
initial begin
    mcp_state = ST_IDLE;
    cs = 1'b1;
end

// Read-back of the chip's registers before the init rewrites them, after
// every reset (rb_last) and after the FPGA is loaded (rb_first, kept): 8
// bytes, byte i (bits 8i+7:8i) = the address rb_addr(i).  A lab debug core
// (ILA) reads them; nothing else does.
function [7:0] rb_addr;
    input [2:0] i;
    case (i)
        0: rb_addr = 8'h0A; // IOCON (BANK=0)
        1: rb_addr = 8'h05; // IOCON (BANK=1), GPINTENB (BANK=0)
        2: rb_addr = 8'h02; // IPOLA (BANK=0), GPINTENA (BANK=1)
        3: rb_addr = 8'h03; // IPOLB (BANK=0), DEFVALA (BANK=1)
        4: rb_addr = 8'h0C; // GPPUA (BANK=0)
        5: rb_addr = 8'h01; // IODIRB (BANK=0), IPOLA (BANK=1)
        6: rb_addr = 8'h12; // GPIOA (BANK=0), GPINTENB (BANK=1)
        default: rb_addr = 8'h00; // IODIRA (both)
    endcase
endfunction
(* dont_touch = "true" *) reg [63:0] rb_first = 64'h0;
(* dont_touch = "true" *) reg [63:0] rb_last  = 64'h0;
(* dont_touch = "true" *) reg        rb_have  = 1'b0;
// the re-init period: 2^REINIT_BITS port A + B read pairs (~37 us each)
parameter integer REINIT_BITS = 14;
reg [REINIT_BITS-1:0] reinit_cnt = 0;

//// SPI Master ////
// CLKS_PER_HALF_BIT sets WHERE MISO is sampled, not just the SCK rate.
// SPI_Master samples on its leading-edge strobe, and MISO reaches it through
// the two-flop synchroniser above, so the value it takes is the pin as it was
// two clocks before SCK rises -- (CLKS_PER_HALF_BIT - 2) clocks after SCK fell.
// The MCP23S17 drives SO from the falling edge and only guarantees it valid
// tV later (tens of ns; the datasheet maximum is well past one clock).  At 3
// that was ONE 28 MHz clock, ~35 ns minus the pad delays: a chip slower than
// ~30 ns is read one bit late (bit n shows up at n-1, bit 7 twice), and one
// near 30 ns reads either way at random.
// sim (2026-09-24, behavioural MCP23S17, tV 0-120 ns, pad delay 3/12 ns):
// at 3 every tV >= 30-45 ns gave shifted joystick bits; at 6 (4 clocks,
// ~141 ns) every case read correctly.  SCK is 2.36 MHz, far inside the part's
// 10 MHz, and a port is still re-read several thousand times a frame.
SPI_Master
#(
    .SPI_MODE(0),
    .CLKS_PER_HALF_BIT(6)
)
joy_spi_master
(
    // Control/Data Signals,
    .i_Clk     (clk      ), // FPGA Clock
    .i_Rst_L   (~rst     ), // FPGA Reset (al)

    // TX (MOSI) Signals
    .i_TX_Byte (TX_Byte  ), // Byte to transmit on MOSI
    .i_TX_DV   (TX_DV    ), // Data Valid Pulse with i_TX_Byte
    .o_TX_Ready(TX_Ready ), // Transmit Ready for next byte

    // RX (MISO) Signals
    .o_RX_DV   (RX_DV    ), // Data Valid pulse (1 clock cycle)
    .o_RX_Byte (RX_Byte  ), // Byte received on MISO

    // SPI Interface
    .o_SPI_Clk (sck      ),
    .i_SPI_MISO(miso_s[1]),
    .o_SPI_MOSI(mosi     )
);

// Triggers
reg tx_ready_  ;
reg tx_ready_t ; // Trigger value
reg rx_ready_   ;
reg rx_ready_t ;
always @(posedge clk) begin
    // rx_ready pos edge trigger
    rx_ready_ <= RX_DV;
    rx_ready_t <= 1'b0;
    if(~rx_ready_ && RX_DV) begin
        rx_ready_t <= 1'b1;
    end

    // tx_ready_ pos edge trigger
    tx_ready_ <= TX_Ready;
    tx_ready_t <= 1'b0;
    if (~tx_ready_ && TX_Ready) begin
        tx_ready_t <= 1'b1;
    end
end

// MCP23S17 Write Register
reg [3:0] tx_pos ;
// reg [2:0] tx_wait_cnt ;
reg       tx_start ;
task write_mcp;
    input [7:0] reg_addr;
    input [7:0] cfg_value;
    input [4:0] next_stage;
    begin
        // Init
        TX_DV <= 1'b0;
        tx_start <= 1'b0;
        st_wait <= 1'b0;
        st_wait_cnt <= 6'b011111;


        // Chip select
        if (~st_wait) begin
            if (cs) begin
                cs <= 1'b0;
                tx_pos <= 4'b0;
                tx_start <= 1'b1;
            end else begin
                // CS is asserted start!
                if(tx_ready_t || tx_start) begin
                    case(tx_pos)
                        0: begin
                            TX_Byte <= 8'h40; // 0,1,0,0,a2,a1,a0,rw
                            TX_DV <= 1'b1;
                        end
                        1: begin
                            TX_Byte <= reg_addr;
                            TX_DV <= 1'b1;
                        end
                        2: begin
                            TX_Byte <= cfg_value;
                            TX_DV <= 1'b1;
                        end
                        default: begin
                            cs <= 1'b1;
                            st_wait <= 1'b1;
                        end
                    endcase
                    tx_pos <= tx_pos + 1;
                end
            end
        end else begin
            // Pause after exchange, to make the CS signal visible for the IC
            // Max Clock if the MCP21S17 is 10MHZ, systemclk is 28MHZ, so keep
            // CS high for multiple clock cycles.
            st_wait_cnt <= st_wait_cnt - 1;
            if(st_wait_cnt == 0) begin
                // st_done <= 1'b0; // Ack done
                mcp_state <= next_stage;
            end else begin
                st_wait <= 1'b1; // When we are not done stay in wait mode
            end
        end
    end
endtask

// MCP23S17 Read n registers
reg [4:0] rx_pos     ;
// reg [2:0] rx_wait_cnt;
// reg       rx_wait    ;
reg       rx_ready_p ;
reg       rx_start   ;
task read_mcp;
    input   [7:0] reg_addr; // Address to start reading
    input   [4:0] num; // Number of values to read in sequence
    input   [4:0] next_stage;
    output  [7:0] rx_data; // Received data
    output  [4:0] rx_seq; // Sequence number of the received byte
    output        rx_dv; // Data received
    begin

        // Init
        TX_DV    <= 1'b0;
        rx_dv    <= 1'b0;
        rx_start <= 1'b0;
        st_wait  <= 1'b0;
        st_wait_cnt <= 6'b011111;

        // Update data after rx_pos
        rx_ready_p <= 1'b0;
        if(rx_ready_t) begin
            rx_ready_p <= 1'b1;
            rx_pos <= rx_pos + 1;
        end

        // Chip select
        if(~st_wait) begin
            if (cs) begin
                cs <= 1'b0;
                tx_pos <= 4'b0;
                rx_start <= 1'b1;
            end else begin
                // CS is asserted start!
                if(tx_ready_t || rx_start == 1) begin
                    case(tx_pos)
                        0: begin
                            TX_Byte <= 8'h41;
                            TX_DV <= 1'b1;
                        end
                        1: begin
                            TX_Byte <= reg_addr;
                            TX_DV <= 1'b1;
                        end
                        default: begin
                            TX_Byte <= 8'h00;
                            TX_DV <= 1'b1;
                        end
                    endcase

                    tx_pos <= tx_pos + 1;
                end

                // Byte received, after header return received bytes
                if(rx_pos >= 2 && rx_ready_p) begin
                    rx_dv <= 1'b1;
                    rx_seq <= rx_pos - 2; // position - header length
                    rx_data <= RX_Byte;

                    // When we are done, say so :-)
                    if(rx_pos >= (num + 2)) begin
                        cs <= 1'b1;
                        // rx_wait <= 1'b1;
                        // rx_wait_cnt <= 3'b111;
                        st_wait <= 1'b1;
                    end
                end
            end
        end else begin
            // Pause after exchange, to make the CS signal visible for the IC
            // Max Clock if the MCP21S17 is 10MHZ, systemclk is 28MHZ, so keep
            // CS high for multiple clock cycles.
            rx_pos <= 0;
            st_wait_cnt <= st_wait_cnt - 1;
            if(st_wait_cnt == 0) begin
                // st_done <= 1'b0; // Ack done
                mcp_state <= next_stage;
            end else begin
                st_wait <= 1'b1; // When we are not done stay in wait mode
            end
        end
    end
endtask

always @(posedge clk) begin
    case (mcp_state)
        ST_IDLE: begin
            mcp_state <= ST_RB0;
            // st_done <= 0;
        end
        ST_RB0, ST_RB0 + 1, ST_RB0 + 2, ST_RB0 + 3, ST_RB0 + 4, ST_RB0 + 5, ST_RB0 + 6, ST_RB0 + 7: begin
            read_mcp(rb_addr(mcp_state - ST_RB0), 1,
                     mcp_state == ST_RB0 + 7 ? ST_SET_IOCON_B1 : mcp_state + 5'd1,
                     st_data, st_seq, st_dv);
            if (st_dv && st_seq == 5'h01) begin
                rb_last[(mcp_state - ST_RB0) * 8 +: 8] <= st_data;
                if (!rb_have)
                    rb_first[(mcp_state - ST_RB0) * 8 +: 8] <= st_data;
                if (mcp_state == ST_RB0 + 7)
                    rb_have <= 1'b1;
            end
        end
        ST_SET_IOCON_B1: begin
            write_mcp(REG_ADR_IOCON_B1, REG_VAL_IOCON, ST_SET_IOCON);
        end
        ST_SET_IOCON: begin
            write_mcp(REG_ADR_IOCON, REG_VAL_IOCON, ST_SET_IODIRA);
        end
        ST_SET_IODIRA: begin
            write_mcp(REG_ADR_IODIRA, REG_VAL_IODIRA, ST_SET_IODIRB);
        end
        ST_SET_IODIRB: begin
            write_mcp(REG_ADR_IODIRB, REG_VAL_IODIRB, ST_SET_IPOLA);
        end
        ST_SET_IPOLA: begin
            write_mcp(REG_ADR_IPOLA, 8'h00, ST_SET_IPOLB);
        end
        ST_SET_IPOLB: begin
            write_mcp(REG_ADR_IPOLB, 8'h00, ST_SET_INTENA);
        end
        ST_SET_INTENA: begin
            write_mcp(REG_ADR_INTENA, REG_VAL_INTENA, ST_SET_INTENB);
        end
        ST_SET_INTENB: begin
            write_mcp(REG_ADR_INTENB, REG_VAL_INTENB, ST_SET_GPPUA);
        end
        ST_SET_GPPUA: begin
            write_mcp(REG_ADR_GPPUA, REG_VAL_GPPUA, ST_SET_GPPUB);
        end
        ST_SET_GPPUB: begin
            write_mcp(REG_ADR_GPPUB, REG_VAL_GPPUB, ST_WAITINT);
        end
        ST_WAITINT: begin
            //if(inta_s)
            reinit_cnt <= reinit_cnt + 1'b1;
            mcp_state <= &reinit_cnt ? ST_SET_IOCON_B1 : ST_READ_GPIOA;
        end
        ST_READ_GPIOA: begin
            read_mcp(REG_ADR_GPIOA, 1, ST_READ_GPIOB, st_data, st_seq, st_dv);
            if (st_dv && st_seq == 5'h01 ) begin
                joya_raw <= st_data;
            end
        end
        ST_READ_GPIOB: begin
            read_mcp(REG_ADR_GPIOB, 1, ST_WAITINT, st_data, st_seq, st_dv);
            if (st_dv && st_seq == 5'h01) begin
                joyb_raw <= st_data;
            end
        end
        default: begin
            mcp_state <= ST_IDLE;
        end
    endcase

    // When reset the world stops
    if(rst) begin
        // Reset state machine
        mcp_state <= ST_IDLE;
        // End any transfer: the next one starts with a CS edge (with CS left
        // low the chip took the new bytes as the rest of the cut-off one)
        cs <= 1'b1;
        st_wait <= 1'b0;
        TX_DV <= 1'b0;
        tx_pos <= 4'b0;
        rx_pos <= 5'b0;
        reinit_cnt <= 0;
        // Output all high, no switches activated
        joya_raw <= 8'hff;
        joyb_raw <= 8'hff;
    end
end


// Byte to pin mapping
// Connects the received values to the Joystick pinout of the Amiga
// 7  6  5       4      3    2      1      0
// 1, 1, Fire 2, Fire , Up, Down, Left, Right
//
always @(posedge clk) begin
    joya <= { joya_raw[6], joya_raw[2], joya_raw[1], joya_raw[3], joya_raw[4], joya_raw[5] }; // Joystick A mapping
    joyb <= { joyb_raw[2], joyb_raw[6], joyb_raw[7], joyb_raw[5], joyb_raw[4], joyb_raw[3] }; // Joystick B mapping
end

endmodule
