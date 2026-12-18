#!/bin/bash
# Build template for an Exynos 9810 4.9 kernel with clang. Run on a Linux machine.
#   SRC=~/android_kernel_samsung_exynos9810 CONFIG=./running.config ./build-kernel.sh
# CONFIG is best taken from the kernel already on the phone:
#   adb shell su -c 'zcat /proc/config.gz' > running.config
# RELEASE should match `adb shell uname -r` so the new kernel reports the same version.
set -euo pipefail
SRC=${SRC:?set SRC to the kernel source}
OUT=${OUT:-$PWD/out}
CONFIG=${CONFIG:?set CONFIG to a kernel .config}
RELEASE=${RELEASE:-}
CC=${CC:-clang}
JOBS=${JOBS:-$(nproc)}
mkdir -p "$OUT"
cp "$CONFIG" "$OUT/.config"
M=(make -C "$SRC" -j"$JOBS" O="$OUT" ARCH=arm64 CC="$CC"
   CROSS_COMPILE=aarch64-linux-gnu- CLANG_TRIPLE=aarch64-linux-gnu-)
[ -n "$RELEASE" ] && M+=(KERNELRELEASE="$RELEASE")
"${M[@]}" olddefconfig
"${M[@]}" Image
ls -l "$OUT/arch/arm64/boot/Image"
sha256sum "$OUT/arch/arm64/boot/Image"
