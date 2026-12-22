#!/usr/bin/env bash
# Builds the native-core benchmark extension into native/sim_bench/bin/.
#   native/sim_bench/build.sh        # Linux .so
#   native/sim_bench/build.sh web    # WASM side module (dlink, no threads)
# The Rust core is included when cargo is installed. godot-cpp comes from
# GODOT_CPP_DIR, or native/strudel/.deps/ (native/strudel/build.sh fetches it).
# web needs emcc on PATH, the version Godot's templates were built with
# (4.8: 6.0.12, `source <emsdk>/emsdk_env.sh`), and for Rust
# `rustup target add wasm32-unknown-emscripten`.
set -euo pipefail
cd "$(dirname "$0")"
PLATFORM="${1:-linux}"
GODOT_CPP_DIR="${GODOT_CPP_DIR:-$PWD/../strudel/.deps/godot-cpp}"
[[ -f "$GODOT_CPP_DIR/CMakeLists.txt" ]] || { echo "no godot-cpp in $GODOT_CPP_DIR: run native/strudel/build.sh or set GODOT_CPP_DIR"; exit 1; }
CONFIGURE=(cmake)
CARGO_ARGS=()
RUST_OUT=release
case "$PLATFORM" in
	linux) ;;
	web)
		command -v emcmake >/dev/null || { echo "emcmake not found: source emsdk_env.sh first"; exit 1; }
		CONFIGURE=(emcmake cmake -DGODOTCPP_THREADS=OFF)
		CARGO_ARGS=(--target wasm32-unknown-emscripten)
		RUST_OUT=wasm32-unknown-emscripten/release
		# A side module is position independent.
		export RUSTFLAGS="${RUSTFLAGS:-} -C relocation-model=pic"
		;;
	*) echo "unknown platform $PLATFORM (linux, web)"; exit 1 ;;
esac
CARGO="$(command -v cargo || echo "$HOME/.cargo/bin/cargo")"
RUST_LIB=""
if [[ -x "$CARGO" ]]; then
	PATH="$(dirname "$CARGO"):$PATH" "$CARGO" build --release --manifest-path rust/Cargo.toml --target-dir .build/rust "${CARGO_ARGS[@]}"
	RUST_LIB="$PWD/.build/rust/$RUST_OUT/libsim_core.a"
else
	echo "cargo not found: C++ core only"
fi
"${CONFIGURE[@]}" -S . -B ".build/$PLATFORM" -DCMAKE_BUILD_TYPE=Release "-DGODOT_CPP_DIR=$GODOT_CPP_DIR" "-DRUST_LIB=$RUST_LIB" >/dev/null
cmake --build ".build/$PLATFORM" -j "$(nproc)"
ls -l bin/
