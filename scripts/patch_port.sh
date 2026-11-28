#!/bin/bash
# patch_port() — build the port tree: copy the donor rootfs + metadata into
# $PORT, drop in the loose partition images, then apply each MOD in order.
patch_port() {
    case "$PORT" in
        "$WORK_DIR"/port) ;;
        ""|*) die "refusing to wipe unexpected PORT path: '$PORT'" ;;
    esac

    info "wiping old port at $PORT"
    sudo rm -rf "$PORT"
    mkdir -p "$PORT_ROOTFS" "$PORT_METADATA"

    info "copying donor fw (rootfs + metadata)"
    sudo cp -a "$SOURCE_ROOTFS"/. "$PORT_ROOTFS/"
    sudo cp -a "$SOURCE_METADATA"/. "$PORT_METADATA/"

    # loose (non-super) images like boot, dtbo, recovery
    if [ -d "$SOURCE_UNPACKED" ]; then
        find "$SOURCE_UNPACKED" -maxdepth 1 -type f -name '*.img' \
            ! -name 'super.img' ! -name 'super.img.raw' -exec cp -- {} "$PORT/" \;
    fi

    for mod in "${MODS[@]}"; do
        dir="./mods/$mod"
        [ -d "$dir" ] || die "mod '$mod' not found (looked in $dir)"

        # merge any shipped unified_config-* metadata first (mod wins dupes)
        for cfg in "$dir"/unified_config-*; do
            [ -f "$cfg" ] || continue
            merge_metadata "$PORT_METADATA/$(basename "$cfg")" "$cfg"
            info "merged $mod metadata"
        done

        if [ -f "$dir/patch.sh" ]; then
            info "applying mod: $mod"
            # subshell + set -e so a half-applied mod can't poison the tree
            if ! ( set -e; source "$dir/patch.sh" ); then
                die "mod '$mod' failed"
            fi
        else
            info "mod $mod has no patch.sh (metadata only)"
        fi
    done

    info "all mods applied"
}
