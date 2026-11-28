#!/bin/bash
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
