#!/bin/bash
# Shared helpers. build.sh sources this first; not something you run on its own.

info() { printf '==> %s\n' "$*"; }
warn() { printf 'WARNING: %s\n' "$*" >&2; }
die()  { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

# bail out if any of these tools are missing
require_cmds() {
    local missing=() cmd
    for cmd in "$@"; do
        command -v "$cmd" >/dev/null 2>&1 || missing+=("$cmd")
    done
    if [ "${#missing[@]}" -gt 0 ]; then
        die "missing tools: ${missing[*]} (see docs/porting.md#dependencies)"
    fi
}

# merge metadata override files into a port unified_config file.
# later entries win on duplicate paths (port lines first, overrides appended,
# dupes keep the last one). creates the port file if it's missing.
merge_metadata() {
    local port_cfg="$1"; shift
    local sources=("$port_cfg") f
    if [ ! -f "$port_cfg" ]; then
        mkdir -p "$(dirname "$port_cfg")"
        : > "$port_cfg"
    fi
    for f in "$@"; do
        [ -f "$f" ] && sources+=("$f")
    done
    local tmp
    tmp="$(mktemp)"
    cat "${sources[@]}" > "$tmp"
    tac "$tmp" | awk -F'|' '!x[$1]++' | tac > "$port_cfg"
    rm -f "$tmp"
}
