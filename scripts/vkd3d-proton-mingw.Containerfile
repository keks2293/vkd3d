FROM registry.fedoraproject.org/fedora:44

RUN dnf -y --setopt=install_weak_deps=False install \
    git \
    meson \
    ninja-build \
    glslang \
    mingw64-gcc \
    mingw64-gcc-c++ \
    mingw64-winpthreads-static \
    mingw64-headers \
    mingw-w64-tools \
    python3 \
    which \
    ca-certificates \
  && dnf clean all

WORKDIR /work
