#!/system/bin/sh
# Read or write S6E3HA8 panel registers through the panel driver's sysfs nodes.
# Run as root on the phone, with the screen on.
#   panel-reg.sh read f2 5            read 5 bytes of F2h
#   panel-reg.sh write f2 43 10 08 15 00
# Writing needs the write_reg node from patches/0001.
P=/sys/class/lcd/panel
case "$1" in
  read)
    [ $# -ge 3 ] || { echo "usage: $0 read <reg> <len> [pos]" >&2; exit 2; }
    out=$( { echo "$2 ${4:-0} $3" > $P/read_mtp && tail -n +2 $P/read_mtp; } 2>/dev/null | tr '\n' ' ')
    [ -n "$out" ] || { echo "read failed (the panel only answers while the screen is on)" >&2; exit 1; }
    echo "$out" ;;
  write)
    shift
    [ $# -ge 2 ] || { echo "usage: $0 write <reg> <bytes...>" >&2; exit 2; }
    [ -e $P/write_reg ] || { echo "no write_reg node; flash a kernel with patch 0001" >&2; exit 1; }
    echo "$*" > $P/write_reg 2>/dev/null || { echo "write failed (screen off, or a refused register)" >&2; exit 1; } ;;
  *)
    echo "usage: $0 read <reg> <len> [pos] | write <reg> <bytes...>" >&2; exit 2 ;;
esac
