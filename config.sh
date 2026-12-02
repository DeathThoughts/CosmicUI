#!/bin/bash
# global config; build.sh sources this. data only — helpers live in common.sh.
ROM_NAME="CosmicUI"
ROM_VERSION="1.2"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="$ROOT_DIR/workspace"
OUTPUT="$WORK_DIR/output"
PORT="$WORK_DIR/port"
PORT_ROOTFS="$PORT/rootfs"
PORT_METADATA="$PORT/metadata"
PATCHES=()
