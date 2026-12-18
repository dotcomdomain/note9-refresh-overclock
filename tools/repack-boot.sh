#!/system/bin/sh
# Put a new kernel Image into the phone's current boot image and optionally flash it.
# Run as root on the phone. Keeps the existing ramdisk (including Magisk) and DTB.
#   repack-boot.sh /data/local/tmp/Image           build new-boot.img, don't flash
#   repack-boot.sh /data/local/tmp/Image --flash   also write it to the BOOT partition
set -e
IMG=$1; FLASH=$2
MB=/data/adb/magisk/magiskboot
WD=/data/local/tmp/repack
BOOT=$(readlink -f /dev/block/by-name/BOOT)
[ -f "$IMG" ] || { echo "usage: $0 <kernel Image> [--flash]" >&2; exit 2; }
[ -x $MB ] || { echo "magiskboot not found at $MB" >&2; exit 1; }
[ -b "$BOOT" ] || { echo "BOOT partition not found" >&2; exit 1; }
cd /data/local/tmp
BK=boot-backup-$(date +%Y%m%d-%H%M%S).img
dd if="$BOOT" of=$BK bs=4M 2>/dev/null
echo "backed up current boot to /data/local/tmp/$BK (copy it off the phone)"
rm -rf $WD; mkdir -p $WD/v; cd $WD
$MB unpack ../$BK >/dev/null 2>&1
old_rd=$(sha256sum ramdisk.cpio | cut -d' ' -f1)
cp "$IMG" kernel
$MB repack ../$BK ../new-boot.img >/dev/null 2>&1
cd v; $MB unpack ../../new-boot.img >/dev/null 2>&1
[ "$(sha256sum kernel | cut -d' ' -f1)" = "$(sha256sum "$IMG" | cut -d' ' -f1)" ] || { echo "kernel mismatch after repack" >&2; exit 1; }
[ "$(sha256sum ramdisk.cpio | cut -d' ' -f1)" = "$old_rd" ] || { echo "ramdisk changed after repack" >&2; exit 1; }
cd /data/local/tmp; rm -rf $WD
echo "built /data/local/tmp/new-boot.img (kernel replaced, ramdisk unchanged)"
if [ "$FLASH" = "--flash" ]; then
  dd if=new-boot.img of="$BOOT" bs=4M conv=fsync 2>/dev/null; sync
  echo 3 > /proc/sys/vm/drop_caches
  n=$(stat -c %s new-boot.img)
  [ "$(head -c $n "$BOOT" | sha256sum | cut -d' ' -f1)" = "$(sha256sum new-boot.img | cut -d' ' -f1)" ] || { echo "VERIFY FAILED: restore $BK before rebooting" >&2; exit 1; }
  echo "flashed and verified. reboot when ready."
fi
