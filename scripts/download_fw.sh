#!/bin/bash
# fetch CURRENT_MODE firmware with samloader; empty VERSION means latest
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
