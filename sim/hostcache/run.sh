#!/bin/bash
# hostcache bench: bash sim/hostcache/run.sh
set -e
cd "$(dirname "$0")"
o="${TMPDIR:-/tmp}/hostcache_tb.vvp"
iverilog -g2005 -o "$o" tb.v ../../rtl/host/hostcache.v ../../rtl/sdram/dpram_inf_generic.v
vvp -n "$o" | tee /dev/stderr | grep -q "^PASS"
