#!/bin/bash
# copy the donor into $PORT, then apply each declared patch in order

patch_port() {
    case "$PORT" in "$WORK_DIR"/port) ;; *) die "unexpected PORT: $PORT" ;; esac

    info "wiping $PORT"
    sudo rm -rf "$PORT" && mkdir -p "$PORT_ROOTFS" "$PORT_METADATA"

    info "copying donor"
    sudo cp -a "$SOURCE_ROOTFS"/. "$PORT_ROOTFS/"
    sudo cp -a "$SOURCE_METADATA"/. "$PORT_METADATA/"

    # Loose images (boot, dtbo, init_boot, vendor_boot, vbmeta, ...) always
    # come from the target. The donor's kernel/DT cannot boot this device and
    # its reserved-memory layout (including secure_camera) does not match the
    # target TEE, so copying them here silently ships an unbootable or broken
    # boot chain.
    if [ -d "$TARGET_UNPACKED" ]; then
        find "$TARGET_UNPACKED" -maxdepth 1 -type f -name '*.img' \
            ! -name 'super.img' ! -name 'super.img.raw' \
            ! -name 'super_empty.img' ! -name 'userdata.img' \
            -exec cp -f -- {} "$PORT/" \;
    fi

    [ ${#PATCHES[@]} -gt 0 ] || { info "no patches to apply"; return 0; }

    local patch dir cfg
    for patch in "${PATCHES[@]}"; do
        dir="$ROOT_DIR/patches/$patch"
        [ -d "$dir" ] || die "patch '$patch' not found"

        for cfg in "$dir"/unified_config-*; do
            [ -f "$cfg" ] || continue
            merge_metadata "$PORT_METADATA/${cfg##*/}" "$cfg"
        done

        if [ -f "$dir/patch.sh" ]; then
            info "patch: $patch"
            # isolate env changes so a failed patch doesn't leak state
            ( set -e; source "$dir/patch.sh" ) || die "patch '$patch' failed"
        else
            info "patch: $patch (metadata only)"
        fi
    done

    info "all patches applied"
}
