# porting

Pick a target device and a base (donor) firmware, stack your mods, and build.
For writing mods see modding.md.

Dependencies (build.sh checks them all up front and fails fast):
samloader, curl, lz4, unzip, tar, simg2img, lpunpack, fsck.erofs,
mkfs.erofs, getfattr, setfattr, find, awk, tac, sed, sudo.

Steps:

1. make target/<dev>/ (lowercase)
2. target/<dev>/config.sh — the target's identity:

       MODEL="SM-A556B"
       REGION="EUX"
       VERSION="A556BXXSABYI1"     # leave empty to pull the latest

3. pick a base ROM that's closest to your phone
4. target/<dev>/<base>.sh — the donor's identity plus your mod list:

       MODEL="SM-S711B"
       REGION="EUX"
       VERSION=""
       MODS=("vendor-replacement" "selinux-mappings" ... "camera-secure-heap")

5. build:

       ./build.sh a55 s23fe

It only downloads/unpacks a firmware if it isn't already in
workspace/firmwares/, so re-running after a mod tweak is fast. Rebuilt
partition images land in workspace/output/super/, loose images in
workspace/output/.

Test the result on the phone. When something breaks, fix it in a mod, not a
one-off hack (see modding.md), so your fixes stay reusable and reproducible.

Every build writes workspace/output/build-info.txt — rom, target/base,
git commit + dirty flag, and the exact MODS list. Keep it next to the
flashed image so you can always trace a result back to its inputs.
