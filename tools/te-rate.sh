#!/system/bin/sh
# Measure the panel's real refresh rate from TE interrupts in the DECON event log,
# plus how long each frame takes to send. Run as root on the phone.
#   te-rate.sh          scroll the screen yourself while it runs
#   te-rate.sh --swipe  generate frames with input swipes (moves whatever is open)
# TE is only logged while frames are being sent, so the screen must be changing.
E=/sys/kernel/debug/decon/event0
grep -q debugfs /proc/mounts || mount -t debugfs none /sys/kernel/debug
[ -r $E ] || { echo "no $E (needs CONFIG_DEBUG_FS and the DECON event log)" >&2; exit 1; }
if [ "$1" = "--swipe" ]; then
  input keyevent KEYCODE_WAKEUP
  for i in 1 2 3 4 5 6; do input swipe 540 1700 540 700 250; input swipe 540 700 540 1700 250; done
else
  echo "scroll something for 3 seconds..."; sleep 3
fi
grep -E " (TE_INTERRUPT|DECON_FRAMESTART|DECON_FRAME_DONE)" $E | sed 's/^\[ *//; s/\] */ /' | sort -n | awk '
function med(a, n,   i, j, t) { for (i = 1; i <= n; i++) for (j = i + 1; j <= n; j++) if (a[j] < a[i]) { t = a[i]; a[i] = a[j]; a[j] = t }; return a[int((n + 1) / 2)] }
$2 == "TE_INTERRUPT" { if (pt) { d = ($1 - pt) * 1000; if (d > 5 && d < 40) te[++n] = d } pt = $1 }
$2 == "DECON_FRAMESTART" { fs = $1 }
$2 == "DECON_FRAME_DONE" && fs { fd[++m] = ($1 - fs) * 1000; fs = 0 }
END {
  if (n) { x = med(te, n); printf "TE: %.3f ms median => %.2f Hz (%d intervals)\n", x, 1000 / x, n } else print "TE: no intervals logged; make the screen update"
  if (m) { x = med(fd, m); printf "frame transfer: %.3f ms median (%d frames)\n", x, m }
}'
