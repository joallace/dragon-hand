#!/usr/bin/env bash
# Builds the native-core benchmark extension into native/sim_bench/bin/ (Linux).
#   native/sim_bench/build.sh
# The Rust core is included when cargo is installed. godot-cpp comes from
# GODOT_CPP_DIR, or native/strudel/.deps/ (native/strudel/build.sh fetches it).
set -euo pipefail
cd "$(dirname "$0")"
GODOT_CPP_DIR="${GODOT_CPP_DIR:-$PWD/../strudel/.deps/godot-cpp}"
[[ -f "$GODOT_CPP_DIR/CMakeLists.txt" ]] || { echo "no godot-cpp in $GODOT_CPP_DIR: run native/strudel/build.sh or set GODOT_CPP_DIR"; exit 1; }
CARGO="$(command -v cargo || echo "$HOME/.cargo/bin/cargo")"
RUST_LIB=""
if [[ -x "$CARGO" ]]; then
	PATH="$(dirname "$CARGO"):$PATH" "$CARGO" build --release --manifest-path rust/Cargo.toml --target-dir .build/rust
	RUST_LIB="$PWD/.build/rust/release/libsim_core.a"
else
	echo "cargo not found: C++ core only"
fi
cmake -S . -B .build/linux -DCMAKE_BUILD_TYPE=Release "-DGODOT_CPP_DIR=$GODOT_CPP_DIR" "-DRUST_LIB=$RUST_LIB" >/dev/null
cmake --build .build/linux -j "$(nproc)"
ls -l bin/
