# Recovery

None of this touches the panel's flash memory, the bootloader or anything outside the boot
partition. Flashing your original boot image fully undoes the kernel side.

## Make an Odin package of your stock boot image (do this first)

On a computer, with the image from step 1 of the README:

```sh
cp boot-stock.img boot.img
tar -H ustar -cf boot-restore.tar boot.img
md5sum -t boot-restore.tar >> boot-restore.tar && mv boot-restore.tar boot-restore.tar.md5
```

To flash it:
1. Power off the phone. Hold Volume Down + Bixby and plug in USB to enter Download mode.
2. In Odin, put `boot-restore.tar.md5` in **AP** and press Start.

## From a working phone with root

```sh
adb push boot-stock.img /data/local/tmp/
adb shell su -c 'dd if=/data/local/tmp/boot-stock.img of=/dev/block/by-name/BOOT bs=4M conv=fsync'
adb reboot
```

`tools/repack-boot.sh` also saves a timestamped copy of the boot partition in
`/data/local/tmp` each time you run it.

## From a custom recovery

Install → Install Image → pick `boot-stock.img` → Boot.

## Screen black or garbled

- During `try-rate.sh`, the old value comes back when the script ends or you press
  Ctrl+C. Turning the screen off and on also resets the panel to the kernel's value.
- After a reboot, press power twice. If the kernel's value itself is bad for your panel,
  flash a lower value or your stock boot image.

Remove the boot script with:

```sh
adb shell su -c 'rm /data/adb/service.d/panel-refresh.sh'
```
