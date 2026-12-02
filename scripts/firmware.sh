#!/bin/bash
# firmware prep module: pull the zip, unpack it, split super into images.
# the functions operate on the CURRENT_* path vars set by load_firmware_env.

# pull the firmware zip via samloader; empty VERSION means latest
download_fw() {
    info "getting $CURRENT_MODE ($MODEL, CSC $REGION)"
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
    ap="$(unzip -l "$FIRMWARE" | awk '{print $4}' | grep -m1 '^AP_')"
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

# split super.img into partition images + dump unified_config-<part> per part
unpack_img() {
    local imgs img fails=0 names name
    if [ ! -d "$ROOTFS" ] || [ -z "$(ls -A "$ROOTFS" 2>/dev/null)" ]; then
        ensure_extracted
        mapfile -t imgs < <(find "$EXTRACTED" -maxdepth 1 -type f -name '*.img' | sort)
        [ ${#imgs[@]} -gt 0 ] || die "no .img in $EXTRACTED"
        mkdir -p "$ROOTFS" "$METADATA"
        for img in "${imgs[@]}"; do
            unpack_one "$img" || fails=$((fails + 1))
        done
        [ "$fails" -eq 0 ] || die "$fails partition(s) failed"
        return 0
    fi

    # tree is cached; metadata is a derivative of it, so re-record any
    # part whose config went missing instead of re-extracting everything
    mkdir -p "$METADATA"
    mapfile -t names < <(find "$ROOTFS" -mindepth 1 -maxdepth 1 -type d -printf '%f\n')
    for name in "${names[@]}"; do
        [ -s "$METADATA/unified_config-$name" ] || {
            info "re-recording $name"
            record_attrs "$ROOTFS/$name" "$METADATA/unified_config-$name"
        }
    done
    info "have $ROOTFS"
}

# make sure $EXTRACTED holds the raw partition images, splitting super.img if needed
ensure_extracted() {
    [ -f "$EXTRACTED/system.img" ] && [ -f "$EXTRACTED/vendor.img" ] && return 0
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

# dump rel|uid|gid|mode|selinux|cap for every entry under $1 into $2.
# rel is relative to the node's rootfs dir ($1's parent, partition dir
# included), so a cfg path IS the on-disk path under rootfs/ - one spelling.
# uid/gid are numbers (%U/%G), never names: %u resolves against the *build
# host's* passwd db, so uid 2000 would come out as whatever local user
# owns it. labels stay readable text (the tag itself); caps stay hex
# because a capability really is a 16-byte binary blob.
record_attrs() {
    local out="$1" cfg="$2" pfx num sel cap
    pfx="${out%/*}"
    num="$(mktemp)"; sel="$(mktemp)"; cap="$(mktemp)"
    # -printf is lstat, so symlinks report their own link mode (matches
    # repack's chown -h / chmod -h). getfattr dumps each xattr recursively;
    # it exits non-zero when some file lacks the attribute, but the dump is
    # still complete, so keep going. each temp file holds only its own
    # attribute, so awk just joins the three streams.
    sudo find "$out" -printf '%p|%U|%G|%m\n' > "$num"
    sudo getfattr -R -n security.selinux    -h --absolute-names "$out" > "$sel" 2>/dev/null || true
    sudo getfattr -R -n security.capability -e hex -h --absolute-names "$out" > "$cap" 2>/dev/null || true
    awk -v PFX="$pfx" '
      /^# file: /               { cur = substr($0, 9); next }
      /^security\.selinux="/    { v = substr($0, index($0, "=") + 2); sub(/"$/, "", v); sel[cur] = v; next }
      /^security\.capability=/  { cap[cur] = substr($0, index($0, "=") + 1); next }
      !index($0, "|") { next }   # blank lines between getfattr blocks
      {
        split($0, a, "|"); p = a[1]
        c = (p in sel) ? sel[p] : ""
        k = (p in cap) ? cap[p] : "0x0"
        rel = (substr(p, 1, length(PFX)) == PFX) ? substr(p, length(PFX) + 1) : p
        printf "%s|%s|%s|%s|%s|%s\n", rel, a[2], a[3], a[4], c, k
      }
    ' "$sel" "$cap" "$num" > "$cfg"
    rm -f "$num" "$sel" "$cap"
}

# run the whole prep for the current firmware set
prepare_firmware() { download_fw; unpack_fw; unpack_img; }
