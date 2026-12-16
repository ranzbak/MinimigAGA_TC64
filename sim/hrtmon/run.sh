#!/bin/bash
# HRTmon freeze on the 68040 (cart.v) and the PS/2 Pause key (ciaa_ps2keyboard_map.v).
# ./run.sh: the current RTL (expects PASS); ./run.sh old: the RTL before the
# fixes, from git (expects FAIL).
set -e
HERE=$(cd "$(dirname "$0")" && pwd); ROOT=$(cd "$HERE/../.." && pwd)
B=$HERE/build; mkdir -p $B
BASE=d5f8f489   # openaars-040-56mhz before the fixes
rc=0
for mode in ${*:-new old}; do
  cart=$ROOT/rtl/minimig/cart.v; kmap=$ROOT/rtl/minimig/ciaa_ps2keyboard_map.v; want=PASS
  if [ "$mode" = old ]; then
    git -C $ROOT show $BASE:rtl/minimig/cart.v > $B/cart_old.v
    git -C $ROOT show $BASE:rtl/minimig/ciaa_ps2keyboard_map.v > $B/kmap_old.v
    cart=$B/cart_old.v; kmap=$B/kmap_old.v; want=FAIL
  fi
  for t in cart:$cart kbd_pause:$kmap; do
    tb=${t%%:*}; src=${t#*:}
    iverilog -g2012 -o $B/${tb}_$mode.vvp $HERE/${tb}_tb.v $src 2>&1 | grep -v -i warning || true
    out=$(vvp -n $B/${tb}_$mode.vvp | grep -E '(PASS|FAIL) \(')
    echo "$mode $tb: $out (want $want)"
    echo "$out" | grep -q "$want" || rc=1
  done
done
exit $rc
