#!/system/bin/sh
# Try a panel line period at runtime, measure it, hold it so you can look at the
# screen, then restore what was there before. Run as root on the phone with a
# kernel that has patches/0001.
#   try-rate.sh 1500        try 0x1500 (~76.9 Hz) for 10 s
#   try-rate.sh 1500 30     hold for 30 s
# Bad values show stripes, garbage, a white wash or a black screen. That is
# harmless: the old value is restored on exit, and a screen off/on also resets it.
# Android keeps its own frame rate, so animations may stutter during the test.
D=$(dirname "$0")
P=/sys/class/lcd/panel
v=${1#0x}; hold=${2:-10}
case "$v" in [0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]) ;; *) echo "usage: $0 <4 hex digits> [hold seconds]" >&2; exit 2 ;; esac
input keyevent KEYCODE_WAKEUP; sleep 3   # the screen-on init sequence rewrites F2h
cur=$(sh $D/panel-reg.sh read f2 5) || exit 1
set -- $cur
[ $# -eq 5 ] || { echo "unexpected F2 readback: $cur" >&2; exit 1; }
b1=${1#0x}; b2=${2#0x}; b3=${3#0x}; o4=${4#0x}; o5=${5#0x}
restore() { sh $D/panel-reg.sh write f2 $b1 $b2 $b3 $o4 $o5; echo "restored F2: $(sh $D/panel-reg.sh read f2 5)"; }
trap 'restore; exit 1' INT TERM
hi=$(echo $v | cut -c1-2); lo=$(echo $v | cut -c3-4)
echo "before F2: $cur"
sh $D/panel-reg.sh write f2 $b1 $b2 $b3 $hi $lo || exit 1
echo "now F2:    $(sh $D/panel-reg.sh read f2 5)  (expected $(sh $D/f2calc.sh $v))"
sh $D/te-rate.sh --swipe
echo "power mode (0Ah, 9F = normal): $(sh $D/panel-reg.sh read 0a 1)"
echo "holding ${hold}s, look at the screen..."
sleep $hold
restore
