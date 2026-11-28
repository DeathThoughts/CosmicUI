#!/bin/bash
# split super.img into partition images + dump unified_config-<part> per part
unpack_img() {
    if [ -d "$ROOTFS" ] && [ -n "$(ls -A "$ROOTFS" 2>/dev/null)" ]; then
        info "have $ROOTFS"
        return 0
    fi

    if [ ! -f "$EXTRACTED/system.img" ] || [ ! -f "$EXTRACTED/vendor.img" ]; then
        [ -f "$UNPACKED/super.img" ] || die "no super.img in $UNPACKED"
        mkdir -p "$EXTRACTED"

        info "super.img -> raw"
        simg2img "$UNPACKED/super.img" "$UNPACKED/super.img.raw" \
            || { rm -f "$UNPACKED/super.img.raw"; die "simg2img failed"; }
        [ -s "$UNPACKED/super.img.raw" ] || { rm -f "$UNPACKED/super.img.raw"; die "empty raw image"; }

        info "Lpunpacking..."
        lpunpack "$UNPACKED/super.img.raw" "$EXTRACTED" \
            || { rm -f "$UNPACKED/super.img.raw"; die "lpunpack failed"; }
        rm -f "$UNPACKED/super.img.raw"

        # drop slot_b, flatten slot_a names
        ( cd "$EXTRACTED" || exit 1
          rm -f ./*_b.img
          for f in ./*_a.img; do [ -f "$f" ] && mv -- "$f" "${f%_a.img}.img"; done
        ) || die "slot normalize failed"
    fi

    local imgs flist img name out cfg p uid gid mode cap ctx rel fails=0
    mapfile -t imgs < <(find "$EXTRACTED" -maxdepth 1 -type f -name '*.img' | sort)
    [ ${#imgs[@]} -gt 0 ] || die "no .img in $EXTRACTED"
    mkdir -p "$ROOTFS" "$METADATA"

    for img in "${imgs[@]}"; do
        name="$(basename "$img" .img)"
        out="$ROOTFS/$name"
        case "$out" in "$ROOTFS"/*) ;; *) die "unexpected path: $out" ;; esac
        sudo rm -rf "$out"; mkdir -p "$out"

        cfg="$METADATA/unified_config-$name"
        : > "$cfg"

        info "unpacking $name..."
        if ! sudo fsck.erofs --extract="$out" --xattrs --force --overwrite --preserve "$img" >/dev/null; then
            warn "failed: $name"; sudo rm -rf "$out"; fails=$((fails + 1)); continue
        fi
        if [ -z "$(ls -A "$out" 2>/dev/null)" ]; then
            warn "empty: $name"; sudo rm -rf "$out"; fails=$((fails + 1)); continue
        fi

        # record per-file metadata
        flist="$(mktemp)"
        sudo find "$out" > "$flist"
        while IFS= read -r p; do
            [ -n "$p" ] || continue
            read -r uid gid mode <<< "$(sudo stat -c '%u %g %a' "$p")"
            cap="$(sudo getfattr -n security.capability --only-values -h --absolute-names "$p" 2>/dev/null | od -An -v -tx1 | tr -d ' \n')"
            if [ -z "$cap" ]; then cap="0x0"; else cap="0x$cap"; fi
            ctx="$(sudo getfattr -n security.selinux --only-values -h --absolute-names "$p" 2>/dev/null | tr -d '\0')"
            [ -n "$ctx" ] || ctx="u:object_r:unlabeled:s0"
            rel="${p#"$out"}"; [ -n "$rel" ] || rel="/"
            printf '%s|%s|%s|%s|%s|%s\n' "$rel" "$uid" "$gid" "$mode" "$ctx" "$cap" >> "$cfg"
        done < "$flist"
        rm -f "$flist"
        info "$name done"
    done

    [ "$fails" -eq 0 ] || die "$fails partition(s) failed"
}
