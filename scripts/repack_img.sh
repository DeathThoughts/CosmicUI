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
        # one privileged process owns the whole pass (like extraction):
        # chown/chmod/setfattr run as root inside, no PAM check per line
        sudo bash -c '
while IFS="|" read -r rel uid gid mode ctx caps; do
    [ -n "$rel" ] || continue
    path="$1$rel"
    [ -e "$path" ] || [ -L "$path" ] || continue
    chown -h "$uid:$gid" "$path" || echo "WARNING: chown: $path" >&2
    chmod -h "$mode" "$path" 2>/dev/null || true
    # xattrs cannot live on the link itself: setfattr follows to the
    # target, whose own line writes its label - skip links
    [ -L "$path" ] && continue
    [ -n "$ctx" ] && setfattr -n security.selinux -v "$ctx" "$path" 2>/dev/null
    if [ "$caps" != "0x0" ]; then
        # 16-byte blob must land byte-exact: argv cannot carry NULs and
        # setfattr has no stdin mode. cold path, stock data has none.
        command -v python3 >/dev/null || { echo "ERROR: python3 needed for file capabilities" >&2; exit 1; }
        python3 -c "import os, sys
os.setxattr(sys.argv[1], \"security.capability\", bytes.fromhex(sys.argv[2][2:]), follow_symlinks=False)" \
            "$path" "$caps" || echo "WARNING: caps: $path" >&2
    fi
done < "$2"
' _ "$PORT_ROOTFS" "$cfg"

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
