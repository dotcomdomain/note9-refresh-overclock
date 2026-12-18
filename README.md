# Galaxy Note9 (Exynos) refresh rate overclock: 60 Hz → 69 Hz

Kernel patches, tools and notes for running the Galaxy Note9 (SM-N960F, Exynos 9810)
display at 69 Hz instead of 60 Hz, with Android scheduling frames at 69 Hz.

| | Stock | This mod |
|---|---|---|
| Panel refresh (measured from TE) | 59.87 Hz | 68.8 Hz |
| Android display mode | 60 Hz | 69 Hz |
| Resolution | any | **1440x2960 only** |

Tested on one SM-N960F with an Android 16 custom ROM, Magisk, and a 4.9 kernel built from
source. Panels vary. Find the clean window on your own unit before you settle on a value
(see [Finding your panel's limit](#finding-your-panels-limit)).

**Check the edges up close.** Past the panel's limit, the rightmost few dozen pixel
columns wrap around to the left edge. That is easy to miss: on the test unit, 72 Hz and
77 Hz both passed earlier checks with a camera that showed the whole phone, and the wrap
only showed up once the camera zoomed in on the edges. The limit on the test unit is
sharp: 69.5 Hz is clean, 69.9 Hz wraps.

## How it works

The Note9's S6E3HA8 panel runs in MIPI DSI **command mode**. The panel's own oscillator
sets the refresh rate, and the SoC sends a frame each time the panel raises TE. Porch and
pixel clock tweaks don't apply here. The rate is set by panel register `F2h`:

```
F2h: 43 10 08 1A FC
              ^^^^^ line period in oscillator clocks (stock 0x1AFC = 59.87 Hz)
```

Refresh rate is inversely proportional to that value: `Hz ≈ 59.87 × 0x1AFC / value`.
`tools/f2calc.sh` does the conversion.

Changing the panel alone isn't enough. Android would still schedule 60 frames a second,
which makes a faster panel stutter. The kernel's `lcd_info->fps` feeds the display mode
reported to SurfaceFlinger, the vsync timeline and the display bandwidth budget, so the
patch raises it to match.

## What you need

- Galaxy Note9 **SM-N960F** (Exynos). Snapdragon models use a different display stack.
- Unlocked bootloader and Magisk root.
- Kernel source for the kernel you run now: Samsung's N960F source, or the source of your
  custom ROM's kernel. It must contain
  `drivers/video/fbdev/exynos/panel/s6e3ha8/s6e3ha8_crown_a3_s0_panel.h`.
- A Linux build machine with clang and `aarch64-linux-gnu-` binutils.
- `adb` on a computer, and Odin or a custom recovery for restoring.
- Optional: a second phone or camera pointed at the Note9. Screenshots show what Android
  rendered, not what the panel displays, so they can't show panel glitches.

## Steps

### 1. Back up your boot image

```sh
adb shell su -c 'dd if=/dev/block/by-name/BOOT of=/sdcard/boot-stock.img'
adb pull /sdcard/boot-stock.img
```

Keep it on your computer. [docs/RECOVERY.md](docs/RECOVERY.md) shows how to turn it into
an Odin package before you flash anything.

### 2. Patch the kernel

```sh
cd <kernel source>
git apply /path/to/patches/0001-panel-add-write_reg-sysfs-node.patch   # optional, for experiments
git apply /path/to/patches/0002-panel-run-s6e3ha8-crown-at-69hz.patch
```

- **0001** adds a root-only `write_reg` sysfs node. You only need it to find your panel's
  window with `tools/try-rate.sh`. It refuses the panel's flash (POC) registers.
- **0002** writes the faster `F2h` value in the panel's screen-on init sequence and
  reports 69 Hz to Android.

If a hunk doesn't apply, the changes are small enough to make by hand. Read the `.patch`
files.

To use a different rate, change both:
- the last two bytes of `CROWN_A3_S0_FRAME_RATE` in `s6e3ha8_crown_a3_s0_panel.h`
- the `lcd_info->fps = 69` line in `dpu_9810/dsim_drv.c` (an integer close to the
  measured rate)

### 3. Build

```sh
adb shell su -c 'zcat /proc/config.gz' > running.config   # same config as your current kernel
SRC=<kernel source> CONFIG=running.config RELEASE="$(adb shell uname -r)" tools/build-kernel.sh
```

Use your source tree's own build instructions if it has them. You only need
`arch/arm64/boot/Image`. The boot image's ramdisk and DTB stay as they are.

### 4. Flash

```sh
adb push out/arch/arm64/boot/Image /data/local/tmp/Image
adb push tools /data/local/tmp/
adb shell su -c 'sh /data/local/tmp/tools/repack-boot.sh /data/local/tmp/Image'          # dry run
adb shell su -c 'sh /data/local/tmp/tools/repack-boot.sh /data/local/tmp/Image --flash'  # write it
adb reboot
```

`repack-boot.sh` backs up the current boot partition and swaps only the kernel inside it,
keeping Magisk's ramdisk. It checks the result before and after writing.

### 5. Set the resolution to 1440x2960

Settings → Display → Screen resolution → the 1440x2960 option (named "Max" or "WQHD+"
depending on the ROM).

At 1080x2220 the panel's built-in scaler upscales to 1440x2960, and the scaler fails
above about 65 Hz. The picture comes out zoomed in, with the right edge and bottom cut
off.

### 6. Install the boot script

```sh
adb push magisk/service.d/panel-refresh.sh /data/local/tmp/
adb shell su -c 'cp /data/local/tmp/panel-refresh.sh /data/adb/service.d/ && chmod 755 /data/adb/service.d/panel-refresh.sh'
```

The kernel applies the timing on every screen-on. If the panel is still on the
bootloader's 60 Hz timing once Android has booted, the script turns the screen off and on
once. If you picked a different value, edit `WANT` in the script.

### 7. Verify

```sh
adb shell su -c 'sh /data/local/tmp/tools/panel-reg.sh read f2 5'    # 0x43 0x10 0x08 0x17 0x80
adb shell su -c 'sh /data/local/tmp/tools/te-rate.sh --swipe'        # ~68.8 Hz
adb shell dumpsys display | grep -o 'renderFrameRate [0-9.]*'        # 69.0
```

Then open https://www.testufo.com/refreshrate on the phone and let it run for a minute
with nothing else busy.

## Finding your panel's limit

With patch 0001 in your kernel, try values at runtime. Each one is undone when the script
exits, and a screen off/on also resets it:

```sh
adb shell su -c 'sh /data/local/tmp/tools/f2calc.sh 72Hz'          # -> 0x1670
adb shell su -c 'sh /data/local/tmp/tools/try-rate.sh 1740 15'     # try 0x1740 for 15 s
```

Look at the actual screen, not a screenshot. Show a full-screen test image with a white
border and colored vertical stripes near each edge, and point a camera at the phone,
zoomed in on the left and right edges. When the panel can't keep up, the right white
border disappears and the left one gets wider: the rightmost columns have wrapped
around to the left. Compare against stock (`try-rate.sh 1afc`) with the camera in the
same spot. Also check a mid-gray image, the home screen and some scrolling. On the test
unit at 1440x2960:

| `F2h` line period | Refresh | Picture |
|---|---|---|
| `0x1AFC` (stock) | 59.87 Hz | clean |
| `0x1900` – `0x1800` | 64.6 – 67.3 Hz | clean |
| `0x1780` | 68.7 Hz | clean (**chosen**) |
| `0x1740` | 69.5 Hz | clean |
| `0x1720` – `0x1690` | 69.9 – 71.6 Hz | right edge wraps to the left |
| `0x1580` – `0x1500` | 75.2 – 77.0 Hz | right edge wraps to the left, wider |
| `0x14C0` – `0x1400` | 77.9 – 80.9 Hz | white wash over the screen |
| `0x1380` – `0x1280` | 82.9 – 87.3 Hz | horizontal streaks |

The 69.5/69.9 Hz boundary didn't move with CPU temperatures between 47 and 82 °C.

During `try-rate.sh` Android still schedules frames at the kernel's rate, so animations
can stutter. That's expected; check the picture, not the smoothness.

More detail, including the 1080x2220 results and what didn't work, is in
[docs/FINDINGS.md](docs/FINDINGS.md).

## Known issues

- **1080x2220 doesn't work** above about 65 Hz (panel scaler limit, see above).
- **Don't write `F2h` at kernel probe or from a boot script.** Writing it into the panel
  state the bootloader leaves behind blanked the screen on the test unit until a screen
  off/on. The patch only writes it in the screen-on init sequence.
- The edge wrap past the limit is only a few dozen pixels wide. Check it with a zoomed-in
  camera, not a view of the whole phone (see above).

## Undo

Flash your backed-up boot image (see [docs/RECOVERY.md](docs/RECOVERY.md)) and delete
`/data/adb/service.d/panel-refresh.sh`. The change lives only in the kernel and in panel
RAM. Nothing is written to the panel's flash memory.

## Files

```
patches/0001-panel-add-write_reg-sysfs-node.patch   runtime register writes (experiments)
patches/0002-panel-run-s6e3ha8-crown-at-69hz.patch  the overclock
tools/f2calc.sh        F2h value <-> Hz
tools/panel-reg.sh     read/write panel registers (on the phone, as root)
tools/te-rate.sh       measure real panel refresh and frame transfer time
tools/try-rate.sh      try a value, measure, look, restore
tools/repack-boot.sh   swap the kernel in the current boot image, back up, flash
tools/build-kernel.sh  build template
magisk/service.d/panel-refresh.sh  boot fixup
docs/FINDINGS.md       register notes, all measurements, dead ends
docs/RECOVERY.md       getting back to stock
```

## License

GPL-2.0, same as the Linux kernel. See [LICENSE](LICENSE).
