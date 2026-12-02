#!/bin/bash
# apply recorded attrs, repack each partition as erofs into $OUTPUT/super
repack_img() {
    case "$OUTPUT" in "$WORK_DIR"/output) ;; *) die "unexpected OUTPUT: $OUTPUT" ;; esac
    sudo rm -rf "$OUTPUT"; mkdir -p "$OUTPUT/super"

    local parts
    mapfile -t parts < <(find "$PORT_ROOTFS" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort)
    [ ${#parts[@]} -gt 0 ] || die "no partitions in $PORT_ROOTFS"

    local part src img cfg
    for part in "${parts[@]}"; do
        src="$PORT_ROOTFS/$part"
        img="$OUTPUT/super/$part.img"
        cfg="$PORT_METADATA/unified_config-$part"
        [ -f "$cfg" ] || die "no metadata for '$part'"

        info "attrs [$part]"
        while IFS='|' read -r rel uid gid mode ctx caps; do
            [ -n "$rel" ] || continue
            path="$PORT_ROOTFS$rel"
            [ -e "$path" ] || [ -L "$path" ] || continue
            sudo chown -h "$uid:$gid" "$path" || warn "chown: $path"
            sudo chmod -h "$mode" "$path" 2>/dev/null || true
            if [ -L "$path" ]; then
                continue
            fi
            if [ -n "$ctx" ]; then
                sudo setfattr -n security.selinux -v "$ctx" "$path" 2>/dev/null || true
            fi
            if [ "$caps" != "0x0" ]; then
                # a capability is a 16-byte binary blob; argv can't carry NULs
                # and setfattr has no stdin mode, so this cold path (stock
                # data has none) shells to python3 to write it byte-exact.
                command -v python3 >/dev/null || { warn "python3 missing, cannot set caps: $path"; continue; }
                sudo python3 -c 'import os, sys
os.setxattr(sys.argv[1], "security.capability", bytes.fromhex(sys.argv[2][2:]), follow_symlinks=False)' \
                    "$path" "$caps" || warn "caps: $path"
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
