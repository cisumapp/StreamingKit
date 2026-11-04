#!/usr/bin/env bash
# Builds libCisumBridge.so for Android and copies it, with libc++_shared.so, into a jniLibs dir.
# Usage: ./build-android.sh [path/to/app/src/main/jniLibs]   (default: ~/Programming/Kotlin/cisum/...)
# Needs: swiftly toolchain 6.4.2, `swift sdk install` of swift-6.4.2-RELEASE_android, NDK r30
# linked via the SDK's scripts/setup-android-sdk.sh. See ANDROID.md.
set -euo pipefail
cd "$(dirname "$0")"

SDK=swift-6.4.2-RELEASE_android
TRIPLE=aarch64-unknown-linux-android28
OUT=${1:-$HOME/Programming/Kotlin/cisum/app/src/main/jniLibs}/arm64-v8a
NDK=${ANDROID_NDK_HOME:-$HOME/Library/Android/sdk/ndk/30.0.16248370}
LLVM=$(echo "$NDK"/toolchains/llvm/prebuilt/*)

swift build -c release --product CisumBridge --swift-sdk "$SDK" --triple "$TRIPLE" --static-swift-stdlib

mkdir -p "$OUT"
"$LLVM/bin/llvm-strip" -o "$OUT/libCisumBridge.so" ".build/out/Products/Release-android-aarch64/libCisumBridge.so"
cp "$LLVM/sysroot/usr/lib/aarch64-linux-android/libc++_shared.so" "$OUT/"
# YouTube's EJS challenge solver, preloaded into SwiftJS's WebView (no JavaScriptCore on Android).
ASSETS="$(dirname "$(dirname "$OUT")")/assets"
mkdir -p "$ASSETS"
cp ../YouTubeSDK/Sources/YouTubeSDK/Resources/yt.solver.*.min.js "$ASSETS/"
ls -la "$OUT" "$ASSETS"
