#!/bin/bash
# reset_button bench (rtl/openaars/sync_buttons.v): bash sim/reset_button/run.sh
set -e
cd "$(dirname "$0")"
iverilog -g2005 -o "${TMPDIR:-/tmp}"/reset_button_tb.vvp tb.v ../../rtl/openaars/sync_buttons.v
vvp -n "${TMPDIR:-/tmp}"/reset_button_tb.vvp | tee /dev/stderr | grep -q "^PASS"
