# Samsung's secure-camera dma-heap protects its preallocated pool through
# TEE/PPMP the first time a buffer is allocated. If the TEE trustlets are not
# visible, ppmp_smc() fails and DMA_HEAP_IOCTL_ALLOC comes back as EACCES:
#
#   alloc_dma_heap Allocation failure for /dev/dma_heap/secure_camera-secure
#       (460800, 0x800, 0x10013) failed: Permission denied
#
# SELinux already allows the allocator to open and ioctl this heap (there is
# no ioctl xperm restriction), so map/write rules cannot fix it. The real
# dependency is /vendor/tee: init.a55x.unify.rc bind-mounts the tree named by
# ro.boot.bootloader, which only works for the exact bootloader strings baked
# into the image. When it does not match, /vendor/tee stays empty and every
# secure camera/face allocation fails with EACCES.
#
# Keep a target TEE tree at the mount point as a fallback. A matching
# bootloader tree still wins (the bind mount overlays this directory at
# early-init), but a version mismatch no longer leaves TEE without trustlets.
#
# Note: the boot chain must still be the target's. Donor boot/vendor_boot/dtbo
# carries a different reserved-memory/secure_camera layout and will keep
# failing here no matter what userspace does.

VENDOR="$PORT_ROOTFS/vendor"
FW="$VENDOR/firmware/tee"
BOOTLOADER="${VERSION%%/*}"

src=""
if [ -n "$BOOTLOADER" ] && [ -d "$FW/$BOOTLOADER" ]; then
    src="$FW/$BOOTLOADER"
else
    # VERSION was empty at build time, or the pinned bootloader moved: prefer
    # the target model's tree.
    for d in "$FW"/A556B*; do
        [ -d "$d" ] && { src="$d"; break; }
    done
fi

# unify-vendor also handles the empty-VERSION case by placing the tree
# directly under $FW.
if [ -z "$src" ] && [ -f "$FW/00000000-0000-0000-0000-000000010081" ]; then
    src="$FW"
fi

if [ -z "$src" ] || [ ! -d "$src" ]; then
    echo "camera-secure-heap: no TEE tree under $FW — skipping"
    return 0
fi

sudo mkdir -p "$VENDOR/tee"
sudo cp -a "$src/." "$VENDOR/tee/"
echo "camera-secure-heap: staged ${src##*/} as /vendor/tee fallback"

# Give the fallback the same tee_file context as the versioned copy. The
# target metadata carries those lines, but unify-vendor removes /vendor/tee
# children so the mount point can be replaced at boot.
CFG="$PORT_METADATA/unified_config-vendor"
if [ ! -f "$CFG" ]; then
    echo "camera-secure-heap: no $CFG — labels may be wrong"
    return 0
fi

if ! grep -q "^/vendor/tee/" "$CFG"; then
    prefix="/vendor/firmware/tee"
    [ "$src" != "$FW" ] && prefix="$prefix/${src##*/}"

    tmp="$(mktemp)"
    awk -F'|' -v OFS='|' -v p="$prefix" -v q="/vendor/tee" '
        index($1, p) == 1 && $1 != p { $1 = q substr($1, length(p) + 1); print }
    ' "$CFG" > "$tmp"
    if [ -s "$tmp" ]; then
        cat "$tmp" >> "$CFG"
        echo "camera-secure-heap: restored /vendor/tee metadata"
    fi
    rm -f "$tmp"
fi
