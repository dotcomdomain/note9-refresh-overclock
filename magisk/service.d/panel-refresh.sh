#!/system/bin/sh
# Magisk boot script for the 72 Hz kernel. Copy to /data/adb/service.d/ and chmod 755.
#
# The kernel writes the faster panel timing in its screen-on init sequence. If the
# panel is somehow still on the bootloader's 60 Hz timing once Android is up, turn
# the screen off and on once so that sequence runs. Don't write F2h directly here:
# writing it into the bootloader's panel state blanked the screen on the test unit.
WANT="0x16 0x90"   # F2h bytes 4-5 from patches/0002
until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 2; done
sleep 5
P=/sys/class/lcd/panel
echo "f2 0 5" > $P/read_mtp 2>/dev/null
tail -n +2 $P/read_mtp 2>/dev/null | tr '\n' ' ' | grep -qi "$WANT" && exit 0
if dumpsys power | grep -q "mWakefulness=Awake"; then
  input keyevent POWER; sleep 1.5; input keyevent WAKEUP
fi
