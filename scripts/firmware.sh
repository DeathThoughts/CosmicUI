#!/bin/bash
# firmware prep: download the zip, unpack it, split super, extract partitions.

# pull the firmware zip via samloader; empty VERSION means latest
download_fw() {
    info "getting $NODE_DIR ($MODEL, CSC $REGION)"
    mkdir -p "$NODE_DIR/downloads"
    if [ -f "$FIRMWARE" ]; then
        info "have $FIRMWARE"
        return 0
    fi

    local ver
    if [ -n "$VERSION" ]; then
        ver="$VERSION"
    else
        info "no pin, checking latest"
        ver="$(samloader check-update -m "$MODEL" -r "$REGION" | tail -n1 | tr -d '\r')" \
            || die "could not resolve latest for $MODEL/$REGION"
        [ -n "$ver" ] || die "empty version for $MODEL/$REGION"
    fi

    info "downloading $ver"
    samloader download -m "$MODEL" -r "$REGION" -v "$ver" -o "$FIRMWARE" \
        || die "download failed ($MODEL/$REGION, $ver)"
    [ -s "$FIRMWARE" ] || { rm -f "$FIRMWARE"; die "$FIRMWARE missing or empty"; }
}

# unpack firmware.zip into $UNPACKED: AP_*.tar payload if present, then lz4
unpack_fw() {
    if [ -d "$UNPACKED" ] && [ -n "$(ls -A "$UNPACKED" 2>/dev/null)" ]; then
        info "have $UNPACKED"
        return 0
    fi
    [ -f "$FIRMWARE" ] || die "no firmware at $FIRMWARE"
    mkdir -p "$UNPACKED"

    local ap
    ap="$(unzip -l "$FIRMWARE" | awk '{print $4}' | grep -m1 '^AP_' || true)"
    if [ -n "$ap" ]; then
        info "extracting $ap"
        unzip -p "$FIRMWARE" "$ap" | tar -xC "$UNPACKED" || die "extract failed"
    else
        info "no AP pkg, unpacking zip directly"
        unzip -j -q "$FIRMWARE" '*' -d "$UNPACKED" || die "unpack failed"
    fi

    shopt -s nullglob
    local lz=("$UNPACKED"/*.lz4)
    shopt -u nullglob
    if [ ${#lz[@]} -gt 0 ]; then
        info "gunzipping ${#lz[@]}"
        local f
        for f in "${lz[@]}"; do
            lz4 -d -f --rm "$f" "${f%.lz4}" >/dev/null || die "lz4 failed: $f"
        done
    fi

    [ -n "$(ls -A "$UNPACKED" 2>/dev/null)" ] || die "unpack produced nothing"
    info "unpacked to $UNPACKED"
}

# make sure $EXTRACTED holds the raw partition images, splitting super.img if needed
ensure_extracted() {
    if [ -n "$(find "$EXTRACTED" -maxdepth 1 -type f -name '*.img' -print -quit 2>/dev/null)" ]; then
        return 0
    fi
    [ -f "$UNPACKED/super.img" ] || die "no super.img in $UNPACKED"
    mkdir -p "$EXTRACTED"

    info "super.img -> raw"
    simg2img "$UNPACKED/super.img" "$UNPACKED/super.img.raw" \
        || { rm -f "$UNPACKED/super.img.raw"; die "simg2img failed"; }
    [ -s "$UNPACKED/super.img.raw" ] || { rm -f "$UNPACKED/super.img.raw"; die "empty raw image"; }

    info "lpunpacking..."
    lpunpack "$UNPACKED/super.img.raw" "$EXTRACTED" \
        || { rm -f "$UNPACKED/super.img.raw"; die "lpunpack failed"; }
    rm -f "$UNPACKED/super.img.raw"

    # drop slot_b, flatten slot_a names
    ( cd "$EXTRACTED" || exit 1
      rm -f ./*_b.img
      for f in ./*_a.img; do [ -f "$f" ] && mv -- "$f" "${f%_a.img}.img"; done
    ) || die "slot normalize failed"
}

# extract one partition image into $ROOTFS/<name> and record its attrs
unpack_one() {
    local img="$1" name out cfg
    name="$(basename "$img" .img)"
    out="$ROOTFS/$name"
    case "$out" in "$ROOTFS"/*) ;; *) die "unexpected path: $out" ;; esac
    cfg="$METADATA/unified_config-$name"
    : > "$cfg"

    info "unpacking $name..."
    sudo rm -rf "$out"; mkdir -p "$out"
    if ! sudo fsck.erofs --extract="$out" --xattrs --force --overwrite --preserve "$img" >/dev/null; then
        warn "failed: $name"; sudo rm -rf "$out"; return 1
    fi
    if [ -z "$(ls -A "$out" 2>/dev/null)" ]; then
        warn "empty: $name"; sudo rm -rf "$out"; return 1
    fi
    record_attrs "$out" "$cfg"
    info "$name done"
    return 0
}

# extract every raw partition image into $ROOTFS
unpack_img() {
    if [ -d "$ROOTFS" ] && [ -n "$(ls -A "$ROOTFS" 2>/dev/null)" ]; then
        info "have $ROOTFS"
        return 0
    fi

    ensure_extracted
    local -a imgs
    mapfile -t imgs < <(find "$EXTRACTED" -maxdepth 1 -type f -name '*.img' | sort)
    [ ${#imgs[@]} -gt 0 ] || die "no .img in $EXTRACTED"

    mkdir -p "$ROOTFS" "$METADATA"
    local img fails=0
    for img in "${imgs[@]}"; do
        unpack_one "$img" || fails=$((fails + 1))
    done
    [ "$fails" -eq 0 ] || die "$fails partition(s) failed"
}

prepare_firmware() { download_fw; unpack_fw; unpack_img; }
