#!/bin/sh
# The MCP23S17 register-state bench (tb_mcp_state.v): the chip as the FPGA
# finds it after a load (+CASE=0..5, see the bench's header), reset presses in
# mid-transfer, a button press and a register lost at run time.  Every case
# must print RESULT ... PASS.  Needs iverilog.  Run from anywhere.
cd "$(dirname "$0")" || exit 1
R=../../../../../rtl/openaars/mcp23s17
iverilog -g2012 -o tb_mcp_state.vvp tb_mcp_state.v init_state.v $R/mcp23s17_input.v $R/spi_master.v || exit 1
for c in 0 1 2 3 4 5; do nice -n 19 vvp tb_mcp_state.vvp +CASE=$c | grep -E 'FAIL|RESULT'; done
rm -f tb_mcp_state.vvp
