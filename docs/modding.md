# writing mods

A mod is a small dir that makes one change to the port tree. When you find a
device bug while testing, the fix goes in a mod so the next rebuild stays
clean and reproducible.

A mod dir has, optionally:

    mods/<name>/patch.sh           the actual change
    mods/<name>/unified_config-p   extra metadata lines for partition p

Shared mods live at the top level, device-specific ones under mods/<device>/.

You declare a mod in the base config (target/<dev>/<base>.sh) in apply order:

    MODS=("vendor-replacement" "selinux-mappings" ... "a55/camera-lib-fix")

Later mods win on the same file or metadata path, so run the stock
replacement mods first and device fixes after. A listed mod that isn't on
disk is a hard error.

How one runs, in patch_port():

1. every unified_config-* in the dir is merged into the port metadata —
   port lines first, mod lines appended, duplicate paths keep the last.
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
0x + hex of the 16-byte kernel_cap_t, or 0x0 for none.

The partition is the file suffix (unified_config-vendor feeds vendor.img).
repack applies these before mkfs.erofs, so anything you add needs an entry
or it gets default labels. Lines for paths that don't exist on disk are
skipped, so deleting a file never needs pruning.

mods/chrome-64 is the minimal pattern (delete a dir + prune its metadata).

Check a mod without a full build with `bash -n mods/<name>/patch.sh`.
Re-running ./build.sh reuses workspace/firmwares (download/unpack no-op),
so you're testing the mod phase. It writes workspace/output/build-info.txt
with the date, rom, target/base, git commit + dirty flag, and the exact MODS
list.
