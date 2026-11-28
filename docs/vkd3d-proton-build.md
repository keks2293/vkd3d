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

## Build aarch64-windows (arm64 Proton/FEX)

arm64 Proton-CachyOS (`host_pe_arch=aarch64-windows`) copies `vkd3d-proton/aarch64-windows/*.dll` into prefix `drive_c/windows/system32`. For x64 games under FEX, the loaded d3d12/d3d12core PE in `system32` is **ARM64**, not x86_64. An x64 override will not be used.

`build-arm64x.txt` in vkd3d-proton is ARM64EC (`arm64ec-w64-mingw32-*`, `-marm64x`), not plain ARM64 PE. For plain aarch64-windows DLLs, use llvm-mingw toolchain with a Meson cross file:

```ini
[binaries]
c = 'aarch64-w64-mingw32-gcc'
cpp = 'aarch64-w64-mingw32-g++'
ar = 'aarch64-w64-mingw32-ar'
strip = 'aarch64-w64-mingw32-strip'
widl-mingw-tools-fallback = 'aarch64-w64-mingw32-widl'

[properties]
needs_exe_wrapper = true

[host_machine]
system = 'windows'
cpu_family = 'aarch64'
cpu = 'aarch64'
endian = 'little'
```

Container image can be based on Fedora + llvm-mingw release tarball (provides `aarch64-w64-mingw32-*`). Build with `meson setup --cross-file build-aarch64-w64-mingw32.txt -Dbindir=arm64 -Dlibdir=arm64`, install `arm64/d3d12.dll` and `arm64/d3d12core.dll`.

When overriding in arm64 Proton, replace only matching PE-arch files; do not copy x86_64 DLLs into `aarch64-windows` or `i386-windows` slots.

**Compatibility caveat (2026-11-28):** a plain llvm-mingw `aarch64-w64-mingw32` build produced loadable-looking `PE32+ ... MS Windows 6.00 (DLL), ARM64` files, but direct replacement of `prefix/drive_c/windows/system32/d3d12{,core}.dll` in Proton-CachyOS arm64/FEX caused early `C0000005` before vkd3d init; native Proton DLLs are `PE32+ ... for WINE (DLL), ARM64`. Do not assume llvm-mingw ARM64 DLLs are drop-in compatible; verify load/init, and prefer building with the same toolchain/flags as the target Proton/vkd3d-proton package.
