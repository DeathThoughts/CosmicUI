#!/bin/bash
# build.sh — CosmicUI port builder.
#   ./build.sh <target> <base>   e.g. ./build.sh a55 s23fe
# <target> = the device we're building for (target/<target>/config.sh)
# <base>   = the donor firmware to port from (target/<target>/<base>.sh)
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

usage() { echo "usage: ./build.sh <target> <base>   (e.g. ./build.sh a55 s23fe)" >&2; exit 2; }

TARGET="${1:-}" SOURCE="${2:-}"
[ -n "$TARGET" ] && [ -n "$SOURCE" ] || usage

BASE_CFG="./target/$TARGET/$SOURCE.sh"   # donor: MODEL/REGION/VERSION + MODS
TARGET_CFG="./target/$TARGET/config.sh"   # target identity
[ -f "$BASE_CFG" ]   || { echo "no base config: $BASE_CFG" >&2; exit 1; }
[ -f "$TARGET_CFG" ] || { echo "no target config: $TARGET_CFG" >&2; exit 1; }

# pull in config + all helpers + the phase functions (each file just defines funcs)
source ./config.sh
source ./scripts/lib.sh
source ./scripts/download_fw.sh
source ./scripts/unpack_fw.sh
source ./scripts/unpack_img.sh
source ./scripts/patch_port.sh
source ./scripts/repack_img.sh

info "checking tools..."
require_cmds samloader curl lz4 unzip tar simg2img lpunpack fsck.erofs mkfs.erofs \
    getfattr setfattr find awk tac sed sudo xxd

# derived paths for donor (<base>) and target (<target>)
SOURCE_UNPACKED="$WORK_DIR/firmwares/$SOURCE/unpacked"
SOURCE_ROOTFS="$WORK_DIR/firmwares/$SOURCE/rootfs"
SOURCE_METADATA="$WORK_DIR/firmwares/$SOURCE/metadata"
TARGET_UNPACKED="$WORK_DIR/firmwares/$TARGET/unpacked"
TARGET_ROOTFS="$WORK_DIR/firmwares/$TARGET/rootfs"
TARGET_METADATA="$WORK_DIR/firmwares/$TARGET/metadata"

info "=== 1/4 donor firmware ($SOURCE) ==="
source "$BASE_CFG"
DONOR_MODEL="$MODEL" DONOR_REGION="$REGION" DONOR_VERSION="$VERSION"
DONOR_MODS=("${MODS[@]}")
load_firmware_env "$SOURCE"
download_fw; unpack_fw; unpack_img

info "=== 2/4 target firmware ($TARGET) ==="
source "$TARGET_CFG"
TARGET_MODEL="$MODEL" TARGET_REGION="$REGION" TARGET_VERSION="$VERSION"
load_firmware_env "$TARGET"
download_fw; unpack_fw; unpack_img

info "=== 3/4 patching port ==="
MODS=("${DONOR_MODS[@]}")
patch_port

info "=== 4/4 repacking ==="
repack_img

# write a manifest of what went in, so a build is reproducible / traceable
mkdir -p "$OUTPUT"
{
    echo "CosmicUI build manifest"
    echo "date_utc=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo "rom=$ROM_NAME $ROM_VERSION"
    echo "target=$TARGET model=$TARGET_MODEL region=$TARGET_REGION version=${TARGET_VERSION:-latest}"
    echo "base=$SOURCE model=$DONOR_MODEL region=$DONOR_REGION version=${DONOR_VERSION:-latest}"
    if command -v git >/dev/null 2>&1; then
        echo "git_commit=$(git rev-parse HEAD 2>/dev/null || echo unknown)"
        [ -n "$(git status --porcelain 2>/dev/null)" ] && echo "git_dirty=yes" || echo "git_dirty=no"
    fi
    echo "mods:"
    for m in "${DONOR_MODS[@]}"; do echo "  - $m"; done
} > "$OUTPUT/build-info.txt"
info "wrote manifest: $OUTPUT/build-info.txt"
info "done. flashable images are in $OUTPUT/super"
