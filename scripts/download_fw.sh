#!/bin/bash
# download_fw() — grab the firmware zip for CURRENT_MODE via samloader.
# MODEL/REGION/VERSION come from the sourced config; VERSION empty = latest.
download_fw() {
    info "Getting $CURRENT_MODE firmware ($MODEL, CSC $REGION)"
    mkdir -p "$NODE_DIR/downloads"

    # already got it? skip.
    if [ -f "$FIRMWARE" ]; then
        info "already have $FIRMWARE"
        return 0
    fi

    if [ -n "$VERSION" ]; then
        VERSION_TO_DOWNLOAD="$VERSION"
        info "pinned to $VERSION"
    else
        info "no pin, checking latest..."
        VERSION_TO_DOWNLOAD="$(samloader check-update -m "$MODEL" -r "$REGION" | tail -n1 | tr -d '\r')" \
            || die "could not resolve latest version for $MODEL/$REGION"
        [ -n "$VERSION_TO_DOWNLOAD" ] || die "samloader came back empty for $MODEL/$REGION"
        info "latest is $VERSION_TO_DOWNLOAD"
    fi

    info "downloading (can take a bit)..."
    samloader download -m "$MODEL" -r "$REGION" -v "$VERSION_TO_DOWNLOAD" -o "$FIRMWARE" \
        || die "samloader download failed for $MODEL/$REGION ($VERSION_TO_DOWNLOAD)"
    [ -s "$FIRMWARE" ] || { rm -f "$FIRMWARE"; die "$FIRMWARE is missing or empty"; }

    info "got $FIRMWARE"
}
