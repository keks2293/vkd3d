# vkd3d-proton build (x64, for Turnip/DGC testing)

Source: `https://github.com/keks2293/vkd3d-proton` (local checkout: `/var/home/armada/opencode/vkd3d-proton`).

## Local patch

`19a0b8c3 vkd3d: force raw VA root CBVs when EXT_dgc is enabled` fixes Qualcomm/Turnip DGC command signature rejection for non-raw-VA root descriptor CBV updates. It is needed for Teardown DGC testing on Turnip.

Patch file: `patches/vkd3d-proton/0001-vkd3d-force-raw-va-root-cbvs-when-EXT_dgc-is-enabled.patch` (exported from local commit).

## Build (Fedora, x86_64 container on arm64 host)

The build produces Windows x64 DLLs via MinGW. On an aarch64 host, use an amd64 Fedora container.

`vkd3d-notes/scripts/vkd3d-proton-mingw.Containerfile` installs only x64 MinGW toolchain. `package-release.sh --no-package` builds both x86 and x64, so it fails in this container unless i686 mingw is added. For x64-only builds, use Meson directly.

```bash
# From repo root: /var/home/armada/opencode
mkdir -p build/vkd3d-proton

podman build --platform linux/amd64 -t localhost/vkd3d-mingw-build \
  -f vkd3d-notes/scripts/vkd3d-proton-mingw.Containerfile .

podman run --rm --platform linux/amd64 --pull=never \
  -v "$PWD/vkd3d-proton:/src:Z" \
  -v "$PWD/build/vkd3d-proton:/out:Z" \
  localhost/vkd3d-mingw-build:latest \
  bash -lc 'set -euxo pipefail
    rm -rf /tmp/build /tmp/install
    meson setup /tmp/build /src \
      --cross-file /src/build-win64.txt \
      --buildtype release \
      --prefix /tmp/install \
      -Dbindir=x64 -Dlibdir=x64 \
      --strip
    ninja -C /tmp/build -j2
    meson install -C /tmp/build
    mkdir -p /out/x64
    cp -av /tmp/install/x64/d3d12.dll /tmp/install/x64/d3d12core.dll /out/x64/
    sha256sum /out/x64/d3d12.dll /out/x64/d3d12core.dll | tee /out/x64/SHA256SUMS
  '
```

Notes:
- `--pull=never` avoids Podman trying to pull `localhost/vkd3d-mingw-build:latest` from a registry; if needed, pass the local image ID instead.
- `-j2` keeps build load low (same policy as Mesa builds).
- For x86+x64 release packaging, use upstream `package-release.sh` in a container/image that includes both `mingw64-*` and `mingw32-*` toolchains.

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
