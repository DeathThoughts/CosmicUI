#!/bin/bash
# ./build.sh <target> <base>   e.g. ./build.sh a55 s23fe
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

usage() { echo "usage: ./build.sh <target> <base>" >&2; exit 2; }
TARGET="${1:-}"; SOURCE="${2:-}"
[ -n "$TARGET" ] && [ -n "$SOURCE" ] || usage

BASE_CFG="./target/$TARGET/$SOURCE.sh"
TARGET_CFG="./target/$TARGET/config.sh"
[ -f "$BASE_CFG" ]   || { echo "no base config: $BASE_CFG" >&2; exit 1; }
[ -f "$TARGET_CFG" ] || { echo "no target config: $TARGET_CFG" >&2; exit 1; }

# data + helpers + the phase modules
source ./config.sh
source ./scripts/lib.sh
source ./scripts/firmware.sh
source ./scripts/patch_port.sh
source ./scripts/repack_img.sh

# fail fast on missing tools, before any work
require_cmds samloader curl lz4 unzip tar simg2img lpunpack fsck.erofs mkfs.erofs \
    getfattr setfattr find awk tac sed sudo

# one password up front: the cached PAM ticket carries every privileged
# call in the build, and a background refresh keeps it alive past the
# distro's ticket timeout (~15 min, which a full build can outlive), so
# the build never stops on a prompt mid-way
info "root needed (one password now, ticket kept warm for the build)"
sudo -v
( while :; do sleep 150; sudo -n -v 2>/dev/null || break; done ) &
KEEPALIVE=$!
trap 'kill $KEEPALIVE 2>/dev/null' EXIT

# stable role paths the mods read (donor = $SOURCE, target = $TARGET)
SOURCE_UNPACKED="$WORK_DIR/firmwares/$SOURCE/unpacked"
SOURCE_ROOTFS="$WORK_DIR/firmwares/$SOURCE/rootfs"
SOURCE_METADATA="$WORK_DIR/firmwares/$SOURCE/metadata"
TARGET_UNPACKED="$WORK_DIR/firmwares/$TARGET/unpacked"
TARGET_ROOTFS="$WORK_DIR/firmwares/$TARGET/rootfs"
TARGET_METADATA="$WORK_DIR/firmwares/$TARGET/metadata"

# prep one firmware node: source its cfg (leaves MODEL/REGION/VERSION/MODS set),
# point CURRENT_* at it, then download + unpack + split.
fetch() { source "$1"; load_firmware_env "$2"; prepare_firmware; }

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
        echo "mods:"
        printf '  - %s\n' "${DONOR_MODS[@]}"
    } > "$OUTPUT/build-info.txt"
}

main() {
    info "1/4 donor ($SOURCE)"
    fetch "$BASE_CFG" "$SOURCE"
    DONOR_MODEL="$MODEL"; DONOR_REGION="$REGION"; DONOR_VERSION="$VERSION"
    DONOR_MODS=("${MODS[@]}")

    info "2/4 target ($TARGET)"
    fetch "$TARGET_CFG" "$TARGET"
    TARGET_MODEL="$MODEL"; TARGET_REGION="$REGION"; TARGET_VERSION="$VERSION"

    info "3/4 patch port"
    MODS=("${DONOR_MODS[@]}")  # the patch phase always applies the donor's mod list
    patch_port

    info "4/4 repack"
    repack_img

    write_manifest
    kill "$KEEPALIVE" 2>/dev/null
    wait "$KEEPALIVE" 2>/dev/null || :
    info "done. images in $OUTPUT/super"
}
main
