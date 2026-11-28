# the graphics allocator is missing map/write on the camera dma-heap, so
# protected camera buffers stall with "Permission denied". append the rules.
CIL="$PORT_ROOTFS/vendor/etc/selinux/vendor_sepolicy.cil"
[ -f "$CIL" ] || { echo "camera-secure-heap: no $CIL"; return 0; }

# type suffix from the vendor's policy version (e.g. 34.0 -> _34_0)
ver="$(head -n1 "$PORT_ROOTFS/vendor/etc/selinux/plat_sepolicy_vers.txt" 2>/dev/null | tr -d '[:space:]')"
ver="${ver:-34.0}"; suf="_${ver//./_}"
echo "camera-secure-heap: policy $ver"

subj=hal_graphics_allocator_default
types="dmabuf_system_secure_heap_device${suf} dmabuf_heap_device${suf}"
perms="(chr_file (ioctl read write map open getattr lock))"

added=0
for t in $types; do
    grep -qF "$t" "$CIL" || { echo "camera-secure-heap: $t absent, skip"; continue; }
    grep -qE "(type $subj)" "$CIL" || break
    rule="(allow $subj $t $perms)"
    if grep -qxF "$rule" "$CIL"; then
        echo "camera-secure-heap: $t already granted"
    else
        echo "$rule" | sudo tee -a "$CIL" > /dev/null
        echo "camera-secure-heap: + $t"
        added=$((added + 1))
    fi
done
echo "camera-secure-heap: done ($added)"
