# writing patches

A patch is a small dir that makes one change to the port tree. When you find a
device bug while testing, the fix goes in a patch so the next rebuild stays
clean and reproducible.

A patch dir has, optionally:

    patches/<name>/patch.sh           the actual change
    patches/<name>/unified_config-p   extra metadata lines for partition p

Shared patches live at the top level, device-specific ones under patches/<device>/.

You declare a patch in the base config (target/<dev>/<base>.sh) in apply order:

    PATCHES=("vendor-replacement" "selinux-mappings" ... "a55/camera-lib-fix")

Later patches win on the same file or metadata path, so run the stock
replacement patches first and device fixes after. A listed patch that isn't on
disk is a hard error.

How one runs, in patch_port():

1. every unified_config-* in the dir is merged into the port metadata —
   port lines first, patch lines appended, duplicate paths keep the last.
2. patch.sh is sourced in a subshell with set -e; if it exits nonzero the
   build stops. Use `return 0` to bail out and still count as success.

Inside patch.sh you have: ROOT_DIR, WORK_DIR, OUTPUT, PORT, PORT_ROOTFS,
PORT_METADATA, SOURCE_*, TARGET_*, MODEL, REGION, VERSION, ROM_NAME,
ROM_VERSION, and the info/warn/die/merge_metadata helpers from lib.sh.

Conventions: use sudo for anything under PORT_ROOTFS (it's root-owned),
plain redirects are fine in PORT_METADATA; guard your inputs and make a
missing optional file a warn + return 0, not a crash; end with a status line.

unified_config format — one line per file, relative to the firmware node's
rootfs/ dir. The partition dir is part of the path, so a cfg path is the
same spelling as the on-disk path:

    <rootfs-rel-path>|uid|gid|mode|selinux|caps
    /system/system/etc/vintf/manifest.xml|0|0|644|u:object_r:system_file:s0|0x0

uid/gid are numbers, never names. selinux is the label text as-is
(e.g. u:object_r:system_file:s0), empty means "leave it alone"; caps is
0x + hex of the 16-byte kernel_cap_t, or 0x0 for none. caps are recorded
for reference but not re-applied by repack - writing a 16-byte binary
blob would need an extra tool, and stock builds carry none (all 0x0).

The partition is the file suffix (unified_config-vendor feeds vendor.img).
repack applies these before mkfs.erofs, so anything you add needs an entry
or it gets default labels. Lines for paths that don't exist on disk are
skipped, so deleting a file never needs pruning.

patches/chrome-64 is the minimal pattern (delete a dir + prune its metadata).

Check a patch without a full build with `bash -n patches/<name>/patch.sh`.
Re-running ./build.sh reuses workspace/firmwares (download/unpack no-op),
so you're testing the patch phase. It writes workspace/output/build-info.txt
with the date, rom, target/base, git commit + dirty flag, and the exact PATCHES
list.
