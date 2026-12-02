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

# data + helpers + the phase scripts
source ./config.sh
source ./scripts/common.sh
source ./scripts/firmware.sh
source ./scripts/patch_port.sh
source ./scripts/repack_img.sh

# fail fast on missing tools, before any work
require_cmds samloader curl lz4 unzip tar simg2img lpunpack fsck.erofs mkfs.erofs \
    getfattr setfattr find awk tac sed sudo xxd

# stable role paths the patches read (donor = $SOURCE, target = $TARGET)
SOURCE_UNPACKED="$WORK_DIR/firmwares/$SOURCE/unpacked"
SOURCE_ROOTFS="$WORK_DIR/firmwares/$SOURCE/rootfs"
SOURCE_METADATA="$WORK_DIR/firmwares/$SOURCE/metadata"
TARGET_UNPACKED="$WORK_DIR/firmwares/$TARGET/unpacked"
TARGET_ROOTFS="$WORK_DIR/firmwares/$TARGET/rootfs"
TARGET_METADATA="$WORK_DIR/firmwares/$TARGET/metadata"

# prep one firmware node: source its cfg (sets MODEL/REGION/VERSION/PATCHES),
# point the firmware vars at it, then download + unpack + split.
fetch() { source "$1"; firmware_paths "$2"; prepare_firmware; }

main() {
    info "1/4 donor ($SOURCE)"
    fetch "$BASE_CFG" "$SOURCE"
    DONOR_MODEL="$MODEL"; DONOR_REGION="$REGION"; DONOR_VERSION="$VERSION"
    DONOR_PATCHES=("${PATCHES[@]}")

    info "2/4 target ($TARGET)"
    fetch "$TARGET_CFG" "$TARGET"
    TARGET_MODEL="$MODEL"; TARGET_REGION="$REGION"; TARGET_VERSION="$VERSION"

    info "3/4 patches"
    PATCHES=("${DONOR_PATCHES[@]}")  # always apply the donor's patch list
    patch_port

    info "4/4 repack"
    repack_img

    write_manifest
    info "done. images in $OUTPUT/super"
}
main
