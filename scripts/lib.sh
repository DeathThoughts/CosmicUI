#!/bin/bash
# shared helpers; build.sh sources this. one home for every non-phase function.

info() { printf '==> %s\n' "$*"; }
warn() { printf 'WARNING: %s\n' "$*" >&2; }
die()  { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

# stop if any tool is missing
require_cmds() {
    local miss=() c
    for c in "$@"; do command -v "$c" >/dev/null 2>&1 || miss+=("$c"); done
    [ ${#miss[@]} -eq 0 ] || die "missing tools: ${miss[*]}"
}

# merge override metadata into a port config; on duplicate paths the last line wins
merge_metadata() {
    local port="$1"; shift
    local srcs=("$port") f
    [ -f "$port" ] || { mkdir -p "$(dirname "$port")"; : > "$port"; }
    for f in "$@"; do [ -f "$f" ] && srcs+=("$f"); done
    local tmp; tmp="$(mktemp)"
    cat "${srcs[@]}" > "$tmp"
    tac "$tmp" | awk -F'|' '!x[$1]++' | tac > "$port"
    rm -f "$tmp"
}

# point the CURRENT_* path vars at one firmware node dir under firmwares/
load_firmware_env() {
    local m="$1"
    CURRENT_MODE="$m"
    NODE_DIR="$WORK_DIR/firmwares/$m"
    FIRMWARE="$NODE_DIR/downloads/firmware.zip"
    UNPACKED="$NODE_DIR/unpacked"
    ROOTFS="$NODE_DIR/rootfs"
    EXTRACTED="$NODE_DIR/extracted"
    METADATA="$NODE_DIR/metadata"
}
