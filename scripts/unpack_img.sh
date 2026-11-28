#!/bin/bash
# unpack_img() — split super.img into loose partition images and dump a
# unified_config-<part> metadata file (uid/gid/mode/selinux/caps) for each.
unpack_img() {
    if [ -d "$ROOTFS" ] && [ -n "$(ls -A "$ROOTFS" 2>/dev/null)" ]; then
        info "rootfs already at $ROOTFS"
        return 0
    fi

    if [ ! -f "$EXTRACTED/system.img" ] || [ ! -f "$EXTRACTED/vendor.img" ]; then
        [ -f "$UNPACKED/super.img" ] || die "no super.img in $UNPACKED — nothing to unpack"

        mkdir -p "$EXTRACTED"
        info "super.img -> raw"
        simg2img "$UNPACKED/super.img" "$UNPACKED/super.img.raw" \
            || { rm -f "$UNPACKED/super.img.raw"; die "simg2img failed on $UNPACKED/super.img"; }
        [ -s "$UNPACKED/super.img.raw" ] || { rm -f "$UNPACKED/super.img.raw"; die "simg2img made an empty raw image"; }

        info "Lpunpacking..."
        lpunpack "$UNPACKED/super.img.raw" "$EXTRACTED" \
            || { rm -f "$UNPACKED/super.img.raw"; die "lpunpack failed on $UNPACKED/super.img.raw"; }
        rm -f "$UNPACKED/super.img.raw"

        # drop slot_b, rename slot_a -> plain
        ( cd "$EXTRACTED" || exit 1
          rm -f ./*_b.img
          for f in ./*_a.img; do
              [ -f "$f" ] || continue
              mv -- "$f" "${f%_a.img}.img"
          done
        ) || die "could not normalize slot images in $EXTRACTED"
    fi

    mapfile -t IMAGES < <(find "$EXTRACTED" -maxdepth 1 -type f -name '*.img' | sort)
    [ "${#IMAGES[@]}" -gt 0 ] || die "no .img files in $EXTRACTED"

    mkdir -p "$ROOTFS" "$METADATA"

    fails=0
    for img in "${IMAGES[@]}"; do
        name="$(basename "$img" .img)"
        out="$ROOTFS/$name"

        case "$out" in
            "$ROOTFS"/*) ;;
            *) die "refusing to wipe unexpected path: $out" ;;
        esac
        sudo rm -rf "$out"
        mkdir -p "$out"

        cfg="$METADATA/unified_config-$name"
        : > "$cfg"

        info "unpacking $name..."
        if ! sudo fsck.erofs --extract="$out" --xattrs --force --overwrite --preserve "$img" >/dev/null; then
            warn "failed to unpack $name"
            sudo rm -rf "$out"; fails=$((fails + 1)); continue
        fi
        if [ -z "$(ls -A "$out" 2>/dev/null)" ]; then
            warn "$name extracted to nothing"
            sudo rm -rf "$out"; fails=$((fails + 1)); continue
        fi

        # record per-file metadata
        FLIST="$(mktemp)"
        sudo find "$out" > "$FLIST"
        while IFS= read -r p; do
            [ -z "$p" ] && continue
            read -r uid gid mode <<< "$(sudo stat -c '%u %g %a' "$p")"
            cap_raw="$(sudo getfattr -n security.capability --only-values -h --absolute-names "$p" 2>/dev/null | od -An -v -tx1 | tr -d ' \n')"
            [ -z "$cap_raw" ] && cap_raw="0x0" || cap_raw="0x$cap_raw"
            ctx="$(sudo getfattr -n security.selinux --only-values -h --absolute-names "$p" 2>/dev/null | tr -d '\0')"
            [ -z "$ctx" ] && ctx="u:object_r:unlabeled:s0"
            rel="${p#"$out"}"
            [ -z "$rel" ] && rel="/"
            printf '%s|%s|%s|%s|%s|%s\n' "$rel" "$uid" "$gid" "$mode" "$ctx" "$cap_raw" >> "$cfg"
        done < "$FLIST"
        rm -f "$FLIST"
        info "$name done"
    done

    [ "$fails" -eq 0 ] || die "$fails partition(s) failed to unpack"
}
