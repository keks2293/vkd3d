# vkd3d-proton build (x64, for Turnip/DGC testing)

Source: `https://github.com/keks2293/vkd3d-proton` (local checkout: `/var/home/armada/opencode/vkd3d-proton`).

## Local patch

`19a0b8c3 vkd3d: force raw VA root CBVs when EXT_dgc is enabled` fixes Qualcomm/Turnip DGC command signature rejection for non-raw-VA root descriptor CBV updates. It is needed for Teardown DGC testing on Turnip.

Patch file: `patches/vkd3d-proton/0001-vkd3d-force-raw-va-root-cbvs-when-EXT_dgc-is-enabled.patch` (exported from local commit).

## Build (Fedora, x86_64 container on arm64 host)

The build produces Windows x64 DLLs via MinGW. On an aarch64 host, use an amd64 Fedora container. `package-release.sh` is the upstream-supported packaging path.

```bash
# From repo root: /var/home/armada/opencode
mkdir -p build/vkd3d-proton /tmp/opencode/vkd3d-build

podman build --platform linux/amd64 -t localhost/vkd3d-mingw-build -f vkd3d-notes/scripts/vkd3d-proton-mingw.Containerfile .

podman run --rm --platform linux/amd64 \
  -v "$PWD/vkd3d-proton:/src:Z" \
  -v "$PWD/build/vkd3d-proton:/out:Z" \
  localhost/vkd3d-mingw-build \
  bash -lc 'set -euxo pipefail
    rm -rf /tmp/build
    /src/package-release.sh dgc-patched /tmp/build --no-package
    mkdir -p /out/x64
    cp -av /tmp/build/vkd3d-proton-dgc-patched/x64/d3d12.dll \
           /tmp/build/vkd3d-proton-dgc-patched/x64/d3d12core.dll \
           /out/x64/
    sha256sum /out/x64/d3d12.dll /out/x64/d3d12core.dll | tee /out/x64/SHA256SUMS
  '
```

Expected output:
- `build/vkd3d-proton/x64/d3d12.dll`
- `build/vkd3d-proton/x64/d3d12core.dll`
- `build/vkd3d-proton/x64/SHA256SUMS`

## Use with dgc game runner

```bash
VKD3D_CONFIG=force_raw_va_cbv \
../dgc/scripts/run-game.sh \
  --exe "/run/media/armada/Slim/Games/Teardown (2022)/Teardown/teardown.exe" \
  --dll /var/home/armada/opencode/build/vkd3d-proton/x64 \
  --icd /var/home/armada/opencode/build/out-star/freedreno_icd.json \
  --hud mangohud \
  --timeout 300
```

Notes:
- `--dll` points to a file or directory; the runner uses `WINEDLLPATH`/`WINEDLLOVERRIDES` and never copies DLLs into the game directory.
- Keep `VKD3D_CONFIG=force_raw_va_cbv` while testing this Turnip DGC path.
- Build artifacts are Windows PE DLLs; do not commit them unless explicitly requested.
