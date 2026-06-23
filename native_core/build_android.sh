#!/bin/bash
#
# Android .so 编译脚本
# 用法: bash build_android.sh [debug|release]
#
# 前置条件:
#   1. rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android
#   2. cargo install cargo-ndk
#   3. 环境变量 ANDROID_NDK_HOME 指向 Android NDK 路径
#
# 输出目录:
#   target/android/<arch>/release/libnative_core.so
#

set -euo pipefail

BUILD_TYPE="${1:-release}"
PROFILE=""
if [ "$BUILD_TYPE" = "debug" ]; then
    PROFILE="--debug"
else
    PROFILE="--release"
fi

TARGETS=(
    "aarch64-linux-android"     # arm64-v8a
    "armv7-linux-androideabi"   # armeabi-v7a
    "x86_64-linux-android"      # x86_64 (模拟器)
)

OUTPUT_DIR="$(pwd)/../android/app/src/main/jniLibs"

declare -A ABI_MAP
ABI_MAP["aarch64-linux-android"]="arm64-v8a"
ABI_MAP["armv7-linux-androideabi"]="armeabi-v7a"
ABI_MAP["x86_64-linux-android"]="x86_64"

echo "=== Building native_core for Android ($BUILD_TYPE) ==="
echo "Output: $OUTPUT_DIR"
echo ""

for TARGET in "${TARGETS[@]}"; do
    ABI="${ABI_MAP[$TARGET]}"
    echo "--- Building for $TARGET ($ABI) ---"

    cargo ndk \
        --target "$TARGET" \
        --platform 21 \
        $PROFILE \
        -- build $PROFILE

    mkdir -p "$OUTPUT_DIR/$ABI"
    cp "target/$TARGET/${BUILD_TYPE}/libnative_core.so" "$OUTPUT_DIR/$ABI/"

    echo "  -> $OUTPUT_DIR/$ABI/libnative_core.so"
    echo ""
done

echo "=== All Android targets built successfully ==="