#!/bin/bash
# Global config. Sourced by build.sh — don't run it directly.
# load_firmware_env() points the path vars at one firmware set; call it for
# the donor and again for the target before their download/unpack phases.

ROM_NAME="CosmicUI"
ROM_VERSION="1.2"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="$ROOT_DIR/workspace"
OUTPUT="$WORK_DIR/output"

PORT="$WORK_DIR/port"
PORT_ROOTFS="$PORT/rootfs"
PORT_METADATA="$PORT/metadata"

# default is none; the base config (target/<target>/<base>.sh) fills this in.
MODS=()

# point the firmware path vars at a given firmware set.
#   $1 = the dir name under workspace/firmwares (e.g. "s23fe")
# sets CURRENT_MODE, NODE_DIR, FIRMWARE, UNPACKED, ROOTFS, EXTRACTED, METADATA.
load_firmware_env() {
    local mode="$1"
    CURRENT_MODE="$mode"
    NODE_DIR="$WORK_DIR/firmwares/$mode"
    FIRMWARE="$NODE_DIR/downloads/firmware.zip"
    UNPACKED="$NODE_DIR/unpacked"
    ROOTFS="$NODE_DIR/rootfs"
    EXTRACTED="$NODE_DIR/extracted"
    METADATA="$NODE_DIR/metadata"
}

# SOURCE_* / TARGET_* paths are built by build.sh from the <base> and
# <target> args; load_firmware_env() only handles the "current" set.
