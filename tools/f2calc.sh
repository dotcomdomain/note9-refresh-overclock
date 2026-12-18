#!/bin/sh
# Convert between the S6E3HA8 F2h line-period value and refresh rate.
#   f2calc.sh 1500      -> Hz for line period 0x1500
#   f2calc.sh 77Hz      -> line period for 77 Hz
# Calibrated on stock 0x1AFC = 59.87 Hz (measured from TE). Real units can be a
# little off; always confirm with te-rate.sh.
set -e
[ $# -eq 1 ] || { echo "usage: $0 <hex line period> | <rate>Hz" >&2; exit 2; }
case "$1" in
  *[Hh][Zz])
    hz=${1%[Hh][Zz]}
    awk -v hz="$hz" 'BEGIN { v = int(59.87 * 6908 / hz + 0.5); printf "0x%04X (%.2f Hz)\n", v, 59.87 * 6908 / v }' ;;
  *)
    v=$(printf '%d' "0x${1#0x}")
    awk -v v="$v" 'BEGIN { printf "0x%04X = %.2f Hz\n", v, 59.87 * 6908 / v }' ;;
esac
