#!/bin/bash
# copy donor into $PORT, then apply each mod in order
patch_port() {
    case "$PORT" in "$WORK_DIR"/port) ;; *) die "unexpected PORT: $PORT" ;; esac

    info "wiping $PORT, copying donor"
    # one privileged pass: wipe + recreate + both copies, no PAM per call
    sudo bash -c 'set -e
rm -rf "$1"
mkdir -p "$2" "$3"
cp -a "$4"/. "$2"/
cp -a "$5"/. "$3"/
' _ "$PORT" "$PORT_ROOTFS" "$PORT_METADATA" "$SOURCE_ROOTFS" "$SOURCE_METADATA"

    # loose images (boot, dtbo, ...)
    if [ -d "$SOURCE_UNPACKED" ]; then
        find "$SOURCE_UNPACKED" -maxdepth 1 -type f -name '*.img' \
            ! -name 'super.img' ! -name 'super.img.raw' -exec cp -- {} "$PORT/" \;
    fi

    local mod dir cfg
    for mod in "${MODS[@]}"; do
        dir="./mods/$mod"
        [ -d "$dir" ] || die "mod '$mod' not found"

        for cfg in "$dir"/unified_config-*; do
            [ -f "$cfg" ] || continue
            merge_metadata "$PORT_METADATA/$(basename "$cfg")" "$cfg"
        done

        if [ -f "$dir/patch.sh" ]; then
            info "mod: $mod"
            # subshell so a failed mod can't half-poison the tree
            ( set -e; source "$dir/patch.sh" ) || die "mod '$mod' failed"
        else
            info "mod: $mod (metadata only)"
        fi
    done

    info "all mods applied"
}
