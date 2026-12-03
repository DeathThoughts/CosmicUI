#!/bin/bash

TARGET_XML_PATH="${TARGET_XML_PATH:-/system/system/etc/floating_feature.xml}"
FILE="$PORT_ROOTFS$TARGET_XML_PATH"

[ -f "$FILE" ] || { echo "floating-features: $FILE not found"; return 0; }

_ff_esc() {
    printf '%s' "$1" | sed -e 's/[&\\|]/\\&/g'
}

ff_set() {
    local tag="$1" val
    val="$(_ff_esc "$2")"
    sudo sed -i -E "s|(<${tag}>)[^<]*(</${tag}>)|\1${val}\2|g" "$FILE"
    echo "ff: set $tag"
}

ff_del() {
    local tag="$1"
    sudo sed -i -E "/<${tag}>/d" "$FILE"
    echo "ff: del $tag"
}      echo "ff: deleted"
}
