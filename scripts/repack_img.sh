#!/bin/bash
# repack_img() — apply the recorded ownership/selinux/caps onto the port tree,
# then repack every partition as an erofs image into $OUTPUT/super, and copy
# the loose partition images over too.
repack_img() {
    case "$OUTPUT" in
        "$WORK_DIR"/output) ;;
        ""|*) die "refusing to wipe unexpected OUTPUT path: '$OUTPUT'" ;;
    esac

    sudo rm -rf "$OUTPUT"
    mkdir -p "$OUTPUT/super"

    mapfile -t PARTS < <(find "$PORT_ROOTFS" -mindepth 1 -maxdepth 1 -type d -exec basename -- {} \; | sort)
    [ "${#PARTS[@]}" -gt 0 ] || die "no partitions in $PORT_ROOTFS — did patch_port run?"

    for part in "${PARTS[@]}"; do
        src="$PORT_ROOTFS/$part"
        img="$OUTPUT/super/$part.img"
        cfg="$PORT_METADATA/unified_config-$part"

        # never build an image without a label table
        [ -f "$cfg" ] || die "no metadata for '$part' ($cfg) — refusing to build unlabeled"

        info "applying attrs to [$part]"
        while IFS='|' read -r rel uid gid mode ctx caps; do
            [ -z "$rel" ] && continue
            path="$src"
            [ "$rel" != "/" ] && path="$src$rel"

            if [ -e "$path" ] || [ -L "$path" ]; then
                sudo chown -h "$uid:$gid" "$path"
                sudo chmod -h "$mode" "$path" 2>/dev/null || true
                [ -L "$path" ] && sudo chmod -f "$mode" "$path" 2>/dev/null || true
                sudo setfattr -hn security.selinux -v "${ctx}\0" "$path" 2>/dev/null || true

                if [ "$caps" != "0x0" ] && [ "$caps" != "0x00000000" ]; then
                    hex="${caps#0x}"
                    if ! printf '%s' "$hex" | xxd -r -p | sudo setfattr -hn security.capability -v - "$path"; then
                        warn "could not set caps on $path"
                    fi
                fi
            fi
        done < "$cfg"

        info "erofs [$part]"
        rm -f "$img"
        sudo mkfs.erofs -z lz4hc,9 -b 4096 -T 1640995200 --mount-point="/$part" "$img" "$src/" \
            || die "mkfs.erofs failed for [$part]"
        [ -s "$img" ] || die "mkfs.erofs made no output for [$part]"
        info "[$part] repacked"
    done

    # loose images (boot, dtbo, ...) straight through
    find "$PORT" -maxdepth 1 -type f -name '*.img' -exec cp -- {} "$OUTPUT/" \;

    info "all partitions repacked into $OUTPUT/super"
}
