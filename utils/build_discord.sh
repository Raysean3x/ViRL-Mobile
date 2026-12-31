#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."
TARGET=aarch64-apple-ios
OUTPUT=Discord/target/ios
export IPHONEOS_DEPLOYMENT_TARGET=16.4
export PATH="$HOME/.cargo/bin:$PATH"

if ! command -v rustup >/dev/null; then
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs |
        sh -s -- -y --profile minimal --default-toolchain stable --no-modify-path
fi
rustup toolchain install stable --profile minimal --target "$TARGET"
rustc +stable --version

cargo +stable build --release --locked --lib --target "$TARGET" --manifest-path Discord/Cargo.toml

mkdir -p "$OUTPUT"
grep -oE 'virl_discord_[a-z_]+\(' Discord/include/virldiscord.h | tr -d '(' | sort -u |
    sed 's/^/_/' >"$OUTPUT/exports.txt"
KEEP=()
while read -r symbol; do
    KEEP+=("-Wl,-u,$symbol")
done <"$OUTPUT/exports.txt"

xcrun -sdk iphoneos clang -r -nostdlib -arch arm64 "-miphoneos-version-min=$IPHONEOS_DEPLOYMENT_TARGET" \
    "${KEEP[@]}" "-Wl,-exported_symbols_list,$OUTPUT/exports.txt" \
    "Discord/target/$TARGET/release/libvirldiscord.a" -o "$OUTPUT/virldiscord.o"
rm -f "$OUTPUT/libvirldiscord.a"
xcrun -sdk iphoneos libtool -static -o "$OUTPUT/libvirldiscord.a" "$OUTPUT/virldiscord.o"

xcrun nm -gU "$OUTPUT/libvirldiscord.a" | grep -oE '_[A-Za-z0-9_$.]+$' | sort -u >"$OUTPUT/found.txt"
if ! diff "$OUTPUT/exports.txt" "$OUTPUT/found.txt"; then
    echo "The library shows the wrong symbols"
    exit 1
fi

cat >>Config/User.xcconfig <<'X'

VIRL_DISCORD_CONDITION = VIRL_DISCORD
VIRL_DISCORD_INCLUDE = $(SRCROOT)/Discord/include
VIRL_DISCORD_LIBRARY = $(SRCROOT)/Discord/target/ios
X
ls -la "$OUTPUT"
