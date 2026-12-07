# Building CosmicUI with GitHub Actions

This workflow runs the existing build.sh pipeline, not a replacement for it.

1. On a dedicated, isolated Linux x86_64 build machine, install the dependencies in [porting.md](porting.md). In particular, use EROFS tools that support the extraction flags in scripts/firmware.sh, and a working samloader and lpunpack. The runner user needs noninteractive sudo because the existing build scripts restore filesystem attributes.
2. In repository Settings > Actions > Runners, register the machine with the custom label cosmicui-builder. Allow at least 100 GiB free in the workspace as an initial estimate; larger firmware may need more.
3. Enable Actions in repository settings if disabled. After merging the workflow to main, open Actions > Build CosmicUI > Run workflow, choose a55/s23fe, and run it on main.
4. On success, download CosmicUI-a55-s23fe from the run's Artifacts section. Check SHA256SUMS and build-info.txt before testing. Output images are not a signed OTA or an automatic release.

The workflow intentionally does not run for pull requests or arbitrary branches. Do not use a personal workstation or a runner containing credentials: the repository is public and the build uses sudo. Restrict runner access to trusted maintainers and use an isolated machine or disposable VM. Standard GitHub-hosted runners have insufficient guaranteed storage for this unmodified pipeline; a suitably provisioned runner is required.

Full device boot and feature validation remain manual. The workflow checks the rebuilt EROFS partitions and records hashes, not hardware compatibility.
