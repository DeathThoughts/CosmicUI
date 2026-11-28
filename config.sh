#!/bin/bash
# global config; build.sh sources it. load_firmware_env <name> points the
# CURRENT_* path vars at one firmware set (call it for donor, then target).
ROM_NAME="CosmicUI"
ROM_VERSION="1.2"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="$ROOT_DIR/workspace"
OUTPUT="$WORK_DIR/output"

PORT="$WORK_DIR/port"
PORT_ROOTFS="$PORT/rootfs"
PORT_METADATA="$PORT/metadata"

MODS=()

# point CURRENT_* path vars at the firmware set in $1 (a dir under firmwares)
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
