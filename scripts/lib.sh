#!/bin/bash
# shared helpers; build.sh sources this first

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
