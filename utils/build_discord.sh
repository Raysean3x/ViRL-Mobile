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
echo "_rust_eh_personality" >>"$OUTPUT/exports.txt"
sort -u -o "$OUTPUT/exports.txt" "$OUTPUT/exports.txt"
KEEP=()
while read -r symbol; do
    KEEP+=("-Wl,-u,$symbol")
done <"$OUTPUT/exports.txt"

xcrun -sdk iphoneos clang -r -nostdlib -arch arm64 "-miphoneos-version-min=$IPHONEOS_DEPLOYMENT_TARGET" \
    "${KEEP[@]}" "-Wl,-exported_symbols_list,$OUTPUT/exports.txt" \
    "Discord/target/$TARGET/release/libvirldiscord.a" -o "$OUTPUT/virldiscord.o"
python3 utils/share_rust_personality.py "$OUTPUT/virldiscord.o"
rm -f "$OUTPUT/libvirldiscord.a"
xcrun -sdk iphoneos libtool -static -o "$OUTPUT/libvirldiscord.a" "$OUTPUT/virldiscord.o"

xcrun nm -gU "$OUTPUT/libvirldiscord.a" | grep -oE '_[A-Za-z0-9_$.]+$' | sort -u >"$OUTPUT/found.txt"
if ! diff "$OUTPUT/exports.txt" "$OUTPUT/found.txt"; then
    echo "The library shows the wrong symbols"
    exit 1
fi

JOIN=$(mktemp -d)
AYAGAMI=https://github.com/eerimoq/xcframeworks/releases/download/libayagami-0.2.0/libayagami.xcframework.zip
if curl -fsSL "$AYAGAMI" -o "$JOIN/ayagami.zip" && unzip -q "$JOIN/ayagami.zip" -d "$JOIN"; then
    cat >"$JOIN/c.cpp" <<'X'
#include <stddef.h>
extern "C" void *virl_discord_new(const unsigned char *, size_t);
extern "C" size_t ayagami_model_artmesh_count(const void *);
extern "C" int join_c() {
    try {
        virl_discord_new(0, 0);
        return (int)ayagami_model_artmesh_count(0);
    } catch (int e) {
        return e;
    }
}
X
    cat >"$JOIN/o.m" <<'X'
extern void join_h(void);
int join_o(void) {
    @try {
        join_h();
    } @catch (id e) {
        return 1;
    }
    return 0;
}
X
    CLANG=(xcrun -sdk iphoneos clang -target "arm64-apple-ios$IPHONEOS_DEPLOYMENT_TARGET")
    "${CLANG[@]}" -c "$JOIN/c.cpp" -o "$JOIN/c.o"
    "${CLANG[@]}" -c "$JOIN/o.m" -o "$JOIN/o.o"
    if "${CLANG[@]}" -dynamiclib -Wl,-undefined,dynamic_lookup "$JOIN/c.o" "$JOIN/o.o" \
        "$OUTPUT/libvirldiscord.a" "$JOIN/libayagami.xcframework/ios-arm64/libayagami.a" \
        -lobjc -lc++ -framework Foundation -framework Security -o "$JOIN/join.dylib" >"$JOIN/log" 2>&1; then
        echo "The quick joining test worked"
    else
        cat "$JOIN/log"
        if grep -qE 'personality|duplicate symbol' "$JOIN/log"; then
            echo "The library doesn't fit in the app"
            exit 1
        fi
    fi
fi

cat >>Config/User.xcconfig <<'X'

VIRL_DISCORD_CONDITION = VIRL_DISCORD
VIRL_DISCORD_INCLUDE = $(SRCROOT)/Discord/include
VIRL_DISCORD_LIBRARY = $(SRCROOT)/Discord/target/ios
X
ls -la "$OUTPUT"
