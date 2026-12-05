# CosmicUI Agent Guide

Samsung firmware port engine. `build.sh` combines a donor (base) firmware's
partition rootfs, the target device's loose images, and an ordered patch stack,
then repacks each partition as an unsigned erofs image. There is no test suite,
linter, or CI: a full build is the only verification.

## Commands

- Build: `./build.sh <target> <base>` (e.g. `./build.sh a55 s23fe`). Fails fast
  if `samloader`, `simg2img`, `lpunpack`, `fsck.erofs`, `mkfs.erofs`, or other
  required tools are missing.
- Syntax-check a patch: `bash -n patches/<name>/patch.sh`. Patches are sourced,
  not executed, so there is no isolated runner; re-run the build to test one.
- Cached firmware trees are root-owned: use `sudo` to inspect
  `workspace/firmwares/*/`.
- Search only `patches/`, `scripts/`, `target/`, `docs/` — `workspace/` is a
  100+ GB root-owned cache and `nothing/` is manual scratch; repo-wide
  grep/glob hits permission errors and huge trees.
- Rebuilds are cheap: firmwares are cached, and `workspace/port` plus
  `workspace/output` are wiped and regenerated every run.

## Pipeline (`build.sh`)

1. Source `config.sh` + `scripts/*.sh`, then fetch the donor: samloader
   download → unzip AP → lz4 → simg2img `super` → lpunpack → `fsck.erofs`
   extract → `record_attrs`.
2. Fetch the target the same way.
3. `patch_port`: wipe `workspace/port`, copy donor rootfs/metadata, copy target
   loose images, then for each declared patch merge its `unified_config-*` and
   source its `patch.sh`.
4. `repack_img`: apply metadata, then
   `mkfs.erofs -z lz4hc,9 -b 4096 -T 1640995200 --mount-point=/$part` per
   partition; copy loose images; write `workspace/output/build-info.txt`.

Only slot A partitions are extracted (`*_b.img` dropped, `*_a.img` renamed).
No `super.img` is assembled: output is per-partition images plus loose images,
all unsigned. `vbmeta-patch` disables AVB by writing flags `0x03` at offset 123.

## Configuration

- `target/<dev>/config.sh` — target identity (`MODEL`, `REGION`, `VERSION`).
- `target/<dev>/<base>.sh` — donor identity plus ordered `PATCHES`.
- Both are shell snippets sourced by `fetch()`; donor first, target second, so
  during patches `MODEL`/`REGION`/`VERSION` are the **target's** values.
  `VERSION` may be a full 4-part Samsung string; patches use
  `${VERSION%%/*}` for the bootloader.
- Empty `VERSION` resolves the latest firmware via `samloader check-update`.
- A `PATCHES` entry with no `patches/<name>/` directory aborts the build.
- Later patches win on the same file/metadata path. Keep stock-replacement
  patches first; in the a55 base, `a55/unify-vendor` must precede
  `camera-secure-heap`.

## Critical rules

- Loose images (boot, dtbo, init_boot, vendor_boot, vbmeta, recovery) always
  come from the target, never the donor. Donor kernels/DT/TEE break boot and
  secure-camera allocation; keep the target boot chain on the same firmware
  version as the rest of the build.
- Patches must not edit target/base configs; identity and patch order are
  changed by hand in `target/`.
- Patch `unified_config-*` files are merged before that patch's `patch.sh`
  runs, so the script can prune or extend the metadata it added.
- Every top-level dir under `PORT_ROOTFS` is repacked as `<part>.img` and
  needs `PORT_METADATA/unified_config-<part>`, or repack dies. Metadata paths
  that no longer exist are skipped, so deleting files needs no pruning.

## Writing a patch

- `patches/<name>/patch.sh` and/or `unified_config-<partition>`; metadata-only
  patches need no script.
- Runs as `( set -e; source patch.sh )` in a subshell: use `return 0` to skip
  gracefully, not `exit 0`. `cd` does not leak to later patches.
- Available: `ROOT_DIR`, `WORK_DIR`, `OUTPUT`, `PORT`, `PORT_ROOTFS`,
  `PORT_METADATA`, `SOURCE_*`, `TARGET_*`, `MODEL`, `REGION`, `VERSION`,
  `ROM_NAME`, `ROM_VERSION`; helpers `info`, `warn`, `die`, `merge_metadata`.
- Use `sudo` under `PORT_ROOTFS`; plain redirects are fine for `PORT_METADATA`.
- Resolve bundled assets from `BASH_SOURCE`, not `$PWD` (see
  `patches/a55/unify-vendor/patch.sh`).
- `scripts/utils.sh` is a sourced fragment, not a library: it checks for
  `floating_feature.xml` at source time, before the port exists, and may
  return before defining `ff_set`/`ff_del`. Do not assume those helpers exist.

## Metadata format

`<path>|<uid>|<gid>|<mode>|<selinux>|<caps>`, e.g.
`/system/system/etc/hosts|0|0|644|u:object_r:system_file:s0|0x0`.

- Paths start with `/` and match the on-disk rootfs path (files inside
  `system` are `/system/system/...`).
- uid/gid numeric; selinux raw label or empty (leave alone); caps `0x` + hex
  16-byte `kernel_cap_t`, or `0x0`.
- Duplicate paths keep the last line. Repack applies attrs before mkfs.

## Caching gotchas

- Changing `MODEL`/`REGION`/`VERSION` does not invalidate
  `workspace/firmwares/<node>/`; delete that node directory to re-download and
  re-extract. Non-empty `unpacked`/`extracted`/`rootfs` trees are reused.
- Firmware metadata is recorded during extraction, so it is stale after a
  firmware change.
- `workspace/` and `nothing/` are gitignored; never commit images or firmware.

See `docs/porting.md` and `docs/patching.md` for the human-facing workflow.
