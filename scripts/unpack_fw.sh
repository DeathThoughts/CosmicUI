#!/bin/bash
# unpack_fw() — unpack firmware.zip into $UNPACKED:
#   pull out the AP_*.tar payload (if there is one), then gunzip *.lz4 in place.
unpack_fw() {
    if [ -d "$UNPACKED" ] && [ -n "$(ls -A "$UNPACKED" 2>/dev/null)" ]; then
        info "already unpacked at $UNPACKED"
        return 0
    fi

    [ -f "$FIRMWARE" ] || die "no firmware.zip at $FIRMWARE — download first"
    mkdir -p "$UNPACKED"

    # some packages wrap everything in an AP_*.tar(.md5); others are loose.
    AP_FILE="$(unzip -l "$FIRMWARE" | awk '{print $4}' | grep -m1 '^AP_')"
    if [ -n "$AP_FILE" ]; then
        info "extracting $AP_FILE"
        unzip -p "$FIRMWARE" "$AP_FILE" | tar -xC "$UNPACKED" \
            || die "couldn't extract $AP_FILE from $FIRMWARE"
    else
        info "no AP package, unpacking zip directly"
        unzip -j -q "$FIRMWARE" '*' -d "$UNPACKED" || die "couldn't unpack $FIRMWARE"
    fi

    # gunzip any lz4 payloads
    shopt -s nullglob
    LZ_FILES=("$UNPACKED"/*.lz4)
    shopt -u nullglob
    if [ "${#LZ_FILES[@]}" -gt 0 ]; then
        info "gunzipping ${#LZ_FILES[@]} lz4 file(s)..."
        for LZ_FILE in "${LZ_FILES[@]}"; do
            lz4 -d -f --rm "$LZ_FILE" "${LZ_FILE%.lz4}" >/dev/null \
                || die "lz4 failed on $LZ_FILE"
        done
    fi

    [ -n "$(ls -A "$UNPACKED" 2>/dev/null)" ] || die "unpack produced nothing in $UNPACKED"
    info "unpacked to $UNPACKED"
}
