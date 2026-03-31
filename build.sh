#!/bin/bash
set -euo pipefail

# Playdate WiFi RTT measurement tool
# Requires: odin, arm-none-eabi-gcc, Playdate SDK, odin-playdate bindings

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SDK="${PLAYDATE_SDK_PATH:-$HOME/Developer/PlaydateSDK}"
BUILD="$SCRIPT_DIR/build"
STUBS="$SCRIPT_DIR/tools/device_stubs"

# odin-playdate bindings — clone https://github.com/samuelmueller-dev/odin-playdate into libs/
LIBS="$SCRIPT_DIR/libs"

mkdir -p "$BUILD/intermediate" "$BUILD/out"

echo "Step 1: Odin → ARM..."
odin build "$SCRIPT_DIR/src/" \
    -target:freestanding_arm32 \
    -build-mode:obj \
    -microarch:cortex-m7 \
    -target-features:"no-movt" \
    -no-entry-point \
    -default-to-nil-allocator \
    -no-thread-local \
    -disable-red-zone \
    -define:NO_PLAYDATE_TEMP_ALLOCATOR=true \
    -collection:ext="$LIBS" \
    -out:"$BUILD/intermediate/pdex.o" \
    -o:speed
echo "  → pdex.o"

echo "Step 2: setup.c..."
MCFLAGS="-mthumb -mcpu=cortex-m7 -mfloat-abi=hard -mfpu=fpv5-sp-d16 -D__FPU_USED=1"
CFLAGS="$MCFLAGS -O2 -falign-functions=16 -fomit-frame-pointer -DTARGET_PLAYDATE=1 -DTARGET_EXTENSION=1"
CFLAGS="$CFLAGS -ffunction-sections -fdata-sections -mword-relocations -fno-common"
GCC_INCLUDE=$(arm-none-eabi-gcc -print-file-name=include)

arm-none-eabi-gcc $CFLAGS -ffreestanding -nostdinc \
    -isystem "$GCC_INCLUDE" \
    -isystem "$STUBS" \
    -I "$SDK/C_API" \
    -c "$SDK/C_API/buildsupport/setup.c" \
    -o "$BUILD/intermediate/setup.o"
echo "  → setup.o"

echo "Step 2b: stubs..."
arm-none-eabi-gcc $CFLAGS -ffreestanding \
    -c "$STUBS/stubs.c" \
    -o "$BUILD/intermediate/stubs.o"
echo "  → stubs.o"

echo "Step 3: Link..."
LDSCRIPT="$SDK/C_API/buildsupport/link_map.ld"
LIBGCC_DIR=$(arm-none-eabi-gcc $MCFLAGS -print-libgcc-file-name | xargs dirname)

arm-none-eabi-ar rcs "$BUILD/intermediate/libc.a" 2>/dev/null
arm-none-eabi-ar rcs "$BUILD/intermediate/libm.a" 2>/dev/null

arm-none-eabi-ld \
    -T "$LDSCRIPT" \
    --gc-sections --no-warn-mismatch --emit-relocs \
    -Map="$BUILD/intermediate/pdex.map" --cref \
    -L "$LIBGCC_DIR" \
    -L "$BUILD/intermediate" \
    "$BUILD/intermediate/setup.o" \
    "$BUILD/intermediate/stubs.o" \
    "$BUILD/intermediate/pdex.o" \
    -lgcc \
    -o "$BUILD/intermediate/pdex.elf"
echo "  → pdex.elf"

echo "Step 4: pdc..."
PDC_INPUT="$BUILD/pdc_input"
rm -rf "$PDC_INPUT"
mkdir -p "$PDC_INPUT"
cp "$BUILD/intermediate/pdex.elf" "$PDC_INPUT/"
cp "$SCRIPT_DIR/pdxinfo" "$PDC_INPUT/"

"$SDK/bin/pdc" -sdkpath "$SDK" "$PDC_INPUT/" "$BUILD/out/nettest.pdx"

echo ""
echo "=== Build complete: $BUILD/out/nettest.pdx ==="
echo "Copy: cp -R $BUILD/out/nettest.pdx /Volumes/PLAYDATE/Games/"
