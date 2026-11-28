#!/bin/bash
# Give the vendor graphics allocator the perms it's missing on the camera
# dma-heap, so PROTECTED camera buffers can actually be allocated.
#
# What's wrong: the donor camera stack asks the allocator for a protected
# buffer. The allocator (domain hal_graphics_allocator_default) then opens
# /dev/dma_heap/secure_camera-secure and tries to mmap() it. That node falls
# through to the catch-all label dmabuf_heap_device, and the allocator's only
# grant there is "(ioctl read open)" — no map, no write. So the mmap gets a
# SELinux "Permission denied" and camera preview / protected capture stalls.
#
# Fix: append the missing chr_file perms to the vendor sepolicy, the same way
# a55/unify-vendor adds CIL rules. The versioned type suffix is pulled from
# the vendor's plat_sepolicy_vers.txt, and each rule is only written if the
# type name is actually used in this CIL, so it stays compilable across ROMs.

CIL="$PORT_ROOTFS/vendor/etc/selinux/vendor_sepolicy.cil"
VERS_TXT="$PORT_ROOTFS/vendor/etc/selinux/plat_sepolicy_vers.txt"

[ -f "$CIL" ] || { echo "camera-secure-heap: no $CIL, skipping."; return 0; }

SEPVERS="$(head -n1 "$VERS_TXT" 2>/dev/null | tr -d '[:space:]')"
SEPVERS="${SEPVERS:-34.0}"
SUF="_${SEPVERS//./_}"
echo "camera-secure-heap: policy $SEPVERS, appending allocator heap perms"

# The one domain that's actually failing.
SUBJ=hal_graphics_allocator_default

# Heap types the secure_camera node can end up labeled as: the specific
# secure one, plus the catch-all it actually falls into.
TYPES="dmabuf_system_secure_heap_device${SUF} dmabuf_heap_device${SUF}"

# Full chr_file set — covers open + ioctl (heap alloc) + map/write (buffer).
PERMS="(chr_file (ioctl read write map open getattr lock))"

added=0
for t in $TYPES; do
    # only touch types that exist in this build's CIL
    grep -qF "$t" "$CIL" || { echo "camera-secure-heap: $t not present, skip"; continue; }
    # and the subject must be a real defined type
    grep -qE "(type $SUBJ)" "$CIL" || break
    rule="(allow $SUBJ $t $PERMS)"
    if grep -qxF "$rule" "$CIL"; then
        echo "camera-secure-heap: $t already granted"
    else
        echo "$rule" | sudo tee -a "$CIL" > /dev/null
        echo "camera-secure-heap: + $SUBJ -> $t"
        added=$((added + 1))
    fi
done
echo "camera-secure-heap: done ($added new rule(s))"
