#!/bin/bash
# shared helpers for build.sh and the phase scripts.

info() { printf '==> %s\n' "$*"; }
warn() { printf 'WARNING: %s\n' "$*" >&2; }
die()  { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

# stop if any tool is missing
require_cmds() {
    local miss=() c
    for c in "$@"; do command -v "$c" >/dev/null 2>&1 || miss+=("$c"); done
    [ ${#miss[@]} -eq 0 ] || die "missing tools: ${miss[*]}"
}

# point the firmware vars at one node under workspace/firmwares/
firmware_paths() {
    NODE_DIR="$WORK_DIR/firmwares/$1"
    FIRMWARE="$NODE_DIR/downloads/firmware.zip"
    UNPACKED="$NODE_DIR/unpacked"
    EXTRACTED="$NODE_DIR/extracted"
    ROOTFS="$NODE_DIR/rootfs"
    METADATA="$NODE_DIR/metadata"
}

# merge extra metadata into a port config; on duplicate paths the last line wins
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

# dump rel|uid|gid|mode|selinux|caps for every entry under $1 into $2.
# rel is relative to the node rootfs dir, so a cfg path is exactly the
# on-disk path below rootfs/.
record_attrs() {
    local out="$1" cfg="$2" pfx num sel cap
    pfx="${out%/*}"
    num="$(mktemp)"; sel="$(mktemp)"; cap="$(mktemp)"

    # -printf is lstat, so symlinks report their own link mode. getfattr
    # exits non-zero when some file lacks the attribute, but its dump is
    # still complete, so keep going and join the three streams below.
    sudo find "$out" -printf '%p|%U|%G|%m\n' > "$num"
    sudo getfattr -R -n security.selinux    -h --absolute-names "$out" > "$sel" 2>/dev/null || true
    sudo getfattr -R -n security.capability -e hex -h --absolute-names "$out" > "$cap" 2>/dev/null || true
    awk -v PFX="$pfx" '
      /^# file: /               { cur = substr($0, 9); next }
      /^security\.selinux="/    { v = substr($0, index($0, "=") + 2); sub(/"$/, "", v); sel[cur] = v; next }
      /^security\.capability=/  { cap[cur] = substr($0, index($0, "=") + 1); next }
      !index($0, "|") { next }   # blank lines between getfattr blocks
      {
        split($0, a, "|"); p = a[1]
        c = (p in sel) ? sel[p] : ""
        k = (p in cap) ? cap[p] : "0x0"
        rel = (substr(p, 1, length(PFX)) == PFX) ? substr(p, length(PFX) + 1) : p
        printf "%s|%s|%s|%s|%s|%s\n", rel, a[2], a[3], a[4], c, k
      }
    ' "$sel" "$cap" "$num" > "$cfg"
    rm -f "$num" "$sel" "$cap"
}

# apply one unified_config file to the port tree before mkfs.erofs
apply_attrs() {
    local cfg="$1" rel uid gid mode ctx caps path cap_hex
    while IFS='|' read -r rel uid gid mode ctx caps; do
        [ -n "$rel" ] || continue
        path="$PORT_ROOTFS$rel"
        [ -e "$path" ] || [ -L "$path" ] || continue

        sudo chown -h "$uid:$gid" "$path" || warn "chown: $path"
        sudo chmod -h "$mode" "$path" 2>/dev/null || true
        [ -L "$path" ] && continue

        if [ -n "$ctx" ]; then
            sudo setfattr -n security.selinux -v "$ctx" "$path" 2>/dev/null || true
        fi

        if [ "$caps" != "0x0" ]; then
            # capabilities are a 16-byte binary blob. xxd decodes the stored
            # hex, then setfattr's 0x form takes it byte-exact without NULs
            # ever touching argv.
            cap_hex="$(printf '%s' "${caps#0x}" | xxd -r -p | xxd -p -c 256)"
            sudo setfattr -h -n security.capability -v "0x$cap_hex" "$path" \
                || warn "caps: $path"
        fi
    done < "$cfg"
}

# record the inputs so any output image traces back to them
write_manifest() {
    mkdir -p "$OUTPUT"
    {
        echo "CosmicUI build manifest"
        echo "date_utc=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
        echo "rom=$ROM_NAME $ROM_VERSION"
        echo "target=$TARGET model=$TARGET_MODEL region=$TARGET_REGION version=${TARGET_VERSION:-latest}"
        echo "base=$SOURCE model=$DONOR_MODEL region=$DONOR_REGION version=${DONOR_VERSION:-latest}"
        if command -v git >/dev/null 2>&1; then
            echo "git_commit=$(git rev-parse HEAD 2>/dev/null || echo unknown)"
            echo "git_dirty=$([ -n "$(git status --porcelain 2>/dev/null)" ] && echo yes || echo no)"
        fi
        echo "patches:"
        printf '  - %s\n' "${DONOR_PATCHES[@]}"
    } > "$OUTPUT/build-info.txt"
}
