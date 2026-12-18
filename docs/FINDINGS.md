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

Cool phone (first sweep):

| `F2h` | Rate (TE) | Picture |
|---|---|---|
| `0x1AFC` | 59.87 Hz | clean |
| `0x1690` | 71.62 Hz | clean |
| `0x16B0` | 71.24 Hz | clean |
| `0x1650` | 72.43 Hz | clean |
| `0x1600` | 73.46 Hz | clean |
| `0x1580` | 75.19 Hz | clean |
| `0x1500` | 76.98 Hz | clean, also on gray, home screen and scrolling |
| `0x14F0` – `0x14D0` | 77.2 – 77.6 Hz | clean |
| `0x14C0` | 77.9 Hz | white wash |
| `0x1480` | 78.88 Hz | white wash |
| `0x1400` | 80.88 Hz | white wash over the middle of the screen |
| `0x1380` – `0x1280` | 82.9 – 87.3 Hz | horizontal streaks, upper part of the screen |

Warm phone (55–60 °C, after a couple of hours of heavy use), checked with a full-screen
test image: black, white 40 px border, colored vertical stripes near the left edge, centre
and right edge.

| `F2h` | Rate | Picture |
|---|---|---|
| `0x1500` | 77.0 Hz | right edge wraps to the left: a sliver of the right stripe appears at the left border |
| `0x1540` | 76.3 Hz | same |
| `0x1580` | 75.2 Hz | same |
| `0x1600` | 73.5 Hz | borderline |
| `0x1650` | 72.4 Hz | clean |
| `0x1690` | 71.6 Hz | clean |
| `0x1AFC` | 59.87 Hz | clean |

At 77 Hz the problem showed up only after hours of use; it looked fine right after
flashing. So the usable limit moved down by about 4 Hz with temperature, and 71.6 Hz was
chosen for margin.

The 66–71 Hz range wasn't tested at 1440x2960.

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
- At 77 Hz, scrolling Settings rendered 386 frames with 2.3% missing the 77 Hz deadline and
  no missed vsyncs. TestUFO's frame counter moved between about 59 and 76 fps while the
  phone was busy right after boot.
