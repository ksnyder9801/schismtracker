#!/bin/sh

set -eu

ROOT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP_BASE=${TMPDIR:-/tmp}

EMSDK_DIR=${EMSDK_DIR:-$TMP_BASE/emsdk}
EMSDK_VERSION=${EMSDK_VERSION:-5.0.2}
UTF8PROC_DIR=${UTF8PROC_DIR:-$TMP_BASE/utf8proc}
UTF8PROC_REF=${UTF8PROC_REF:-master}
EM_PREFIX=${EM_PREFIX:-$TMP_BASE/emscripten-prefix}
BUILD_DIR=${BUILD_DIR:-$ROOT_DIR/build-emscripten}
OUTPUT_BASENAME=${OUTPUT_BASENAME:-schismtracker}
EMSCRIPTEN_LINK_FLAGS=${EMSCRIPTEN_LINK_FLAGS:--sASYNCIFY=1}

log() {
	printf '%s\n' "$*"
}

need_cmd() {
	if ! command -v "$1" >/dev/null 2>&1; then
		printf 'error: required command not found: %s\n' "$1" >&2
		exit 1
	fi
}

load_emsdk_env() {
	if [ ! -f "$EMSDK_DIR/emsdk_env.sh" ]; then
		printf 'error: missing emsdk env file: %s/emsdk_env.sh\n' "$EMSDK_DIR" >&2
		exit 1
	fi
	# shellcheck disable=SC1090
	EMSDK_QUIET=1 . "$EMSDK_DIR/emsdk_env.sh" >/dev/null
}

if [ -z "${JOBS:-}" ]; then
	if command -v nproc >/dev/null 2>&1; then
		JOBS=$(nproc)
	elif command -v sysctl >/dev/null 2>&1; then
		JOBS=$(sysctl -n hw.ncpu 2>/dev/null || printf '4')
	else
		JOBS=4
	fi
fi

need_cmd git
need_cmd make
need_cmd autoreconf
need_cmd perl
need_cmd pkg-config

if [ ! -d "$EMSDK_DIR/.git" ]; then
	log "Cloning emsdk into $EMSDK_DIR"
	git clone https://github.com/emscripten-core/emsdk.git "$EMSDK_DIR"
fi

log "Installing/activating emsdk $EMSDK_VERSION"
"$EMSDK_DIR/emsdk" install "$EMSDK_VERSION"
"$EMSDK_DIR/emsdk" activate "$EMSDK_VERSION"
load_emsdk_env

if [ ! -d "$UTF8PROC_DIR/.git" ]; then
	log "Cloning utf8proc into $UTF8PROC_DIR"
	git clone https://github.com/JuliaStrings/utf8proc.git "$UTF8PROC_DIR"
fi

log "Checking out utf8proc ref $UTF8PROC_REF"
git -C "$UTF8PROC_DIR" fetch --depth 1 origin "$UTF8PROC_REF"
git -C "$UTF8PROC_DIR" checkout --quiet FETCH_HEAD

log "Building utf8proc for Emscripten"
mkdir -p "$EM_PREFIX/lib/pkgconfig" "$EM_PREFIX/include" "$EM_PREFIX/lib"
(
	cd "$UTF8PROC_DIR"
	emmake make clean >/dev/null || true
	emmake make CC=emcc AR=emar prefix="$EM_PREFIX" libutf8proc.a libutf8proc.pc
	cp -f utf8proc.h "$EM_PREFIX/include/"
	cp -f libutf8proc.a "$EM_PREFIX/lib/"
	cp -f libutf8proc.pc "$EM_PREFIX/lib/pkgconfig/"
)

cat >"$EM_PREFIX/lib/pkgconfig/sdl2.pc" <<'EOF'
Name: sdl2
Description: SDL2 via Emscripten port
Version: 2.0.0
Libs: -sUSE_SDL=2
Cflags: -sUSE_SDL=2
EOF

log "Generating autotools files"
cd "$ROOT_DIR"
autoreconf -i

log "Configuring Emscripten build in $BUILD_DIR"
mkdir -p "$BUILD_DIR"
cd "$BUILD_DIR"
set -- \
	--host=wasm32-unknown-emscripten \
	--with-sdl2=yes \
	--with-sdl12=no \
	--with-sdl3=no \
	--without-alsa \
	--without-jack \
	--without-flac \
	--without-avformat \
	--without-zlib \
	--without-bzip2 \
	--without-lzma \
	--without-zstd \
	--enable-sdl2-linking \
	--enable-threads=no \
	"$@"
CONFIGURE_CFLAGS="${CFLAGS:-}"
CONFIGURE_LDFLAGS="${LDFLAGS:+$LDFLAGS }$EMSCRIPTEN_LINK_FLAGS"
EM_PKG_CONFIG_PATH="$EM_PREFIX/lib/pkgconfig" \
	CFLAGS="$CONFIGURE_CFLAGS" \
	LDFLAGS="$CONFIGURE_LDFLAGS" \
	emconfigure "$ROOT_DIR/configure" "$@"

log "Building with emmake make -j$JOBS"
emmake make -j"$JOBS"

log "Copying build outputs to ${OUTPUT_BASENAME}.js/.wasm"
JS_SOURCE="$BUILD_DIR/schismtracker"
WASM_SOURCE="$BUILD_DIR/schismtracker.wasm"
JS_TARGET="$BUILD_DIR/${OUTPUT_BASENAME}.js"
WASM_TARGET="$BUILD_DIR/${OUTPUT_BASENAME}.wasm"

if [ "$JS_SOURCE" != "$JS_TARGET" ]; then
	mv -f "$JS_SOURCE" "$JS_TARGET"
fi

if [ "$WASM_SOURCE" != "$WASM_TARGET" ]; then
	mv -f "$WASM_SOURCE" "$WASM_TARGET"
fi

log "Done."
log "Output: $BUILD_DIR/${OUTPUT_BASENAME}.js"
log "Output: $BUILD_DIR/${OUTPUT_BASENAME}.wasm"
