#!/bin/bash
# apply recorded attrs, repack each partition as erofs into $OUTPUT/super
repack_img() {
    case "$OUTPUT" in "$WORK_DIR"/output) ;; *) die "unexpected OUTPUT: $OUTPUT" ;; esac
    sudo rm -rf "$OUTPUT"; mkdir -p "$OUTPUT/super"

    local parts
    mapfile -t parts < <(find "$PORT_ROOTFS" -mindepth 1 -maxdepth 1 -type d -exec basename -- {} \; | sort)
    [ ${#parts[@]} -gt 0 ] || die "no partitions in $PORT_ROOTFS"

    local part src img cfg rel uid gid mode ctx caps path
    for part in "${parts[@]}"; do
        src="$PORT_ROOTFS/$part"
        img="$OUTPUT/super/$part.img"
        cfg="$PORT_METADATA/unified_config-$part"
        [ -f "$cfg" ] || die "no metadata for '$part'"

        info "attrs [$part]"
        while IFS='|' read -r rel uid gid mode ctx caps; do
            [ -n "$rel" ] || continue
            path="$src"
            [ "$rel" != "/" ] && path="$src$rel"
            if [ -e "$path" ] || [ -L "$path" ]; then
                sudo chown -h "$uid:$gid" "$path"
                sudo chmod -h "$mode" "$path" 2>/dev/null || true
                [ -L "$path" ] && sudo chmod -f "$mode" "$path" 2>/dev/null || true
                sudo setfattr -hn security.selinux -v "${ctx}\0" "$path" 2>/dev/null || true
                if [ "$caps" != "0x0" ] && [ "$caps" != "0x00000000" ]; then
                    printf '%s' "${caps#0x}" | xxd -r -p \
                        | sudo setfattr -hn security.capability -v - "$path" || warn "caps: $path"
                fi
            fi
        done < "$cfg"

        info "erofs [$part]"
        rm -f "$img"
        sudo mkfs.erofs -z lz4hc,9 -b 4096 -T 1640995200 --mount-point="/$part" "$img" "$src/" \
            || die "mkfs.erofs failed [$part]"
        [ -s "$img" ] || die "no output [$part]"
        info "[$part] done"
    done

    find "$PORT" -maxdepth 1 -type f -name '*.img' -exec cp -- {} "$OUTPUT/" \;
    info "repacked into $OUTPUT/super"
}
