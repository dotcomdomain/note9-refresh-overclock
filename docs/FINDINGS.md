# Findings

Notes from working out the overclock on one SM-N960F. Values are what that unit did;
yours may differ.

## Display pipeline

- Panel: Samsung S6E3HA8, 1440x2960, driven by the `crown_a3_s0` tables in
  `drivers/video/fbdev/exynos/panel/s6e3ha8/`.
- MIPI DSI command mode with DSC. The panel's own oscillator sets the refresh rate. The
  panel raises TE once per refresh, and DECON sends a frame after TE when one is pending.
- The bootloader leaves the panel initialized. The kernel's panel init sequence only runs
  on the first screen off/on. The probe-time `res_init` sequence does run at boot.
- Android takes its refresh rate from the device tree `timing,refresh` property, read
  into `lcd_info->fps` by `parse_lcd_info()` in `dpu_9810/dsim_drv.c`. That value is used for:
  - the mode returned by the `EXYNOS_GET_DISPLAY_MODE` ioctl (HWC/SurfaceFlinger read it)
  - the vsync period (`decon_core.c`)
  - `op_fps` in the bandwidth calculation (`bts.c`)
  - frame-done timeouts (`decon_reg.c`)
- Multi-resolution: mode 0 is 1440x2960. Mode 1 is 1080x2220, sent over DSI at 1080 and
  upscaled in the panel (scaler register `BAh`, `01` for 1440, `02` for 1080).

## Register F2h

```
F2h (5 bytes after the register): 43 10 08 1A FC
```

- Bytes 4-5: line period in oscillator clocks. Refresh rate is proportional to 1/value:
  `Hz ≈ 59.87 × 0x1AFC / value`. The 59.87 Hz baseline was measured from TE at stock.
- Bytes 2-3 (`10`, `08`) look like vertical front and back porch. Shrinking them gains
  at most about 0.4%, so they weren't changed.
- Byte 1 (`43`): unknown, left alone.
- It needs the level 3 test key (`FCh 5A 5A`) open to write, like `C5h` (FFC). The FFC
  table also contains `1A FC` at bytes 6-7. Changing it to match the new `F2h` value
  made no visible difference, so the patch leaves it alone.
- A runtime write takes effect once frames are flowing. Measure only after a few
  hundred ms of screen updates, or you'll read the old rate.

## Measuring

- **Panel rate:** median TE interval from `/sys/kernel/debug/decon/event0`
  (`tools/te-rate.sh`). TE is only logged while frames are being sent, so the screen has
  to be changing.
- **Frame transfer time:** `DECON_FRAMESTART` to `DECON_FRAME_DONE` was about 10.8 ms at
  1440x2960 at every rate tested. That puts a hard ceiling near 92 Hz at the stock DSI
  clock, but the panel failed long before that.
- **What Android does:**
  - `dumpsys display` → `renderFrameRate`
  - `dumpsys SurfaceFlinger` → `vsyncRate`
  - TestUFO in a browser
  - `dumpsys gfxinfo <package>` for jank
- **What the panel shows:** use a camera. Screenshots are taken before the panel, so they
  look fine even when the panel shows garbage.

## Results at 1440x2960

Checked with a full-screen test image (black, white 40 px border, colored vertical
stripes near the left edge, centre and right edge) and a second phone's camera at 2x zoom,
reading pixel rows across the photo. At stock the photo shows both white borders the same
width. Past the limit, the right border is missing and the left one is wider.

| `F2h` | Rate | Picture |
|---|---|---|
| `0x1AFC` | 59.87 Hz | clean |
| `0x1900` | 64.6 Hz | clean |
| `0x1880` | 65.9 Hz | clean |
| `0x1800` | 67.3 Hz | clean |
| `0x1780` | 68.79 Hz (TE) | clean, chosen |
| `0x1740` | 69.5 Hz | clean |
| `0x1720` | 69.9 Hz | right edge wraps to the left |
| `0x1700` | 70.2 Hz | same |
| `0x16C0` | 71.0 Hz | same |
| `0x1690` | 71.62 Hz (TE) | same, the whole right border is gone |
| `0x1580` – `0x1500` | 75.2 – 77.0 Hz | same, wider |
| `0x14C0` | 77.9 Hz | white wash |
| `0x1480` | 78.88 Hz | white wash |
| `0x1400` | 80.88 Hz | white wash over the middle of the screen |
| `0x1380` – `0x1280` | 82.9 – 87.3 Hz | horizontal streaks, upper part of the screen |

Each value was set, photographed, and compared against stock with the camera in the same
spot, several times over. The 69.5/69.9 Hz boundary held with the CPU anywhere between
47 and 82 °C.

An earlier sweep with the camera showing the whole phone called everything up to 77.6 Hz
clean. At that magnification the wrap is about 3 camera pixels wide, so it was missed. 77 Hz
and then 71.6 Hz were each flashed on the strength of those photos, and the wrap was
only noticed later by eye. Temperature was suspected at first, but the zoomed-in checks
don't support that.

No panel errors in any case: the power mode register `0Ah` stayed `9F` and the DSI error
count `05h` stayed `00`. Frames kept completing normally. The failures are in what the
panel draws, not in the link.

## Results at 1080x2220 (panel scaler active)

| `F2h` | Rate | Picture |
|---|---|---|
| `0x1980` and slower | ≤ 63.4 Hz | clean |
| `0x18C0` | 65.3 Hz | clean |
| `0x1840` – `0x17C0` | 66.6 – 68 Hz | vertical stripes |
| `0x1740` – `0x16C0` | 69.5 – 71.0 Hz | multicolored noise |
| `0x16B0` – `0x1670` | 71.2 – 72.0 Hz | zoomed picture, right edge and bottom cut off (checked at `0x16B0` and `0x1690`) |
| `0x1660` and faster | ≥ 72.2 Hz | black |

Putting `F2h` back to stock while staying at 1080 fixed the picture immediately, so the
scaler is the limit, not the DSI path. Android-side logs showed a normal mode switch.

## Things that didn't work or weren't needed

- **`CONFIG_DSIM_CMD_TEST`**: the stock debug option only sends a fixed list of commands.
  Hence the `write_reg` node in patch 0001.
- **Panel-only change at runtime**: the panel ran at 71.6 Hz but Android kept scheduling
  at 60. TestUFO in the browser measured 54–57 Hz, worse than stock. Android has to be
  told the new rate (patch 0002).
- **Writing `F2h` in the probe-time `res_init` sequence**: meant to apply the rate before
  the first screen off/on. After reboot the screen stayed black until a screen off/on.
  The same happened once with a boot script that wrote the register directly. (The test
  unit's screen sometimes fails to turn on by itself, so this may not be the cause, but
  the probe write was dropped.) The final setup writes `F2h` only in the screen-on init
  sequence, plus a boot script that cycles the screen if needed.
- **Sending `F7h 03`** (the panel's "apply" command, sent with every brightness update)
  after writing `F2h`: not needed. The new value takes effect once frames flow.

## Performance

- At 71.6 Hz (reported as 72), TestUFO in the browser measured 71.66 Hz at 72 fps.
- At 68.7 Hz, a TE measurement gives 68.79 Hz with a 10.8 ms frame transfer, and Android
  reports 69.0 Hz.
- At 77 Hz, scrolling Settings rendered 386 frames with 2.3% missing the 77 Hz deadline and
  no missed vsyncs. TestUFO's frame counter moved between about 59 and 76 fps while the
  phone was busy right after boot.
