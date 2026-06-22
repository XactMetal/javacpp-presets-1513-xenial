# Cross-compiling JavaCPP presets for Xact targets

This directory contains Docker-based builds for **linux-armhf** (XM200C / Udoo) and **linux-arm64** (XM200G / Toradex) using a **legacy Ubuntu 16.04 (Xenial)** cross-compiler environment. The goal is to produce `.so` libraries with an older glibc/libstdc++ ABI that runs fine on older Linux images.

## Prerequisites

- Docker
- This repo checked out on branch **`xact`** (1.5.13-based presets with `cppbuild.sh` patches)
- Sibling [`javacpp`](../javacpp) repo at `../javacpp` (for `build-javacpp` commands)

```bash
git clone --branch 1.5.13 https://github.com/bytedeco/javacpp.git ../javacpp
```

## Quick start

### armhf (32-bit ARM, XM200C)

```bash
# Full build: systems + openblas + opencv → *-linux-armhf.jar under each module's target/
./docker/linux-armhf/build-armhf.sh build

# Native libs only (no Maven / JNI generation)
./docker/linux-armhf/build-armhf.sh cppbuild

# Interactive shell inside the container
./docker/linux-armhf/build-armhf.sh shell
```

### arm64 (64-bit ARM, XM200G / Toradex)

```bash
./docker/linux-arm64/build-arm64.sh build
./docker/linux-arm64/build-arm64.sh cppbuild
./docker/linux-arm64/build-arm64.sh shell
```

## What gets built

Each `build` command runs:

```bash
mvn install -B -U --projects .,systems,openblas,opencv -Djavacpp.platform=linux-<arch>
```

Maven order matters: **openblas must build before opencv** (opencv links against the preset OpenBLAS install path).

Outputs (per module):

| Artifact | Example |
|----------|---------|
| Platform JAR (native `.so` inside) | `opencv/target/opencv-4.13.0-1.5.13-linux-armhf.jar` |
| JNI stubs | `libjniopencv_*.so`, `libjniopenblas*.so` |
| OpenCV / OpenBLAS libs | `libopencv_*.so.413`, `libopenblas.so.0` |

Copy the three platform JARs to the update server:

- `javacpp-*-linux-<arch>.jar`
- `openblas-*-linux-<arch>.jar`
- `opencv-*-linux-<arch>.jar`

## Toolchain details

### armhf (legacy default)

| Component | Source |
|-----------|--------|
| Base image | `ubuntu:16.04` |
| Cross GCC | [raspberrypi/tools](https://github.com/raspberrypi/tools) GCC **4.9.3** (`arm-rpi-4.9.3-linux-gnueabihf`) |
| Userland | [raspberrypi/userland](https://github.com/raspberrypi/userland) (optional BCM libs) |
| armhf sysroot | `ports.ubuntu.com` xenial `armhf` dev packages |
| CMake | 3.31.8 (binary install; Xenial apt is too old for OpenCV 4.13) |
| Python | 3.8.20 (built from source; Xenial python3 is 3.5.2, OpenCV 4.13 `gen_java.py` needs 3.6+) |
| Maven | 3.9.6 |

Based on javacpp-presets tag **1.5.4** `ci/install-travis.sh` (linux-armhf section).

Compiler flags are set via:

```bash
-Djavacpp.platform.compiler=arm-linux-gnueabihf-g++
-Djava.library.path=$RPI_TOOLCHAIN/arm-linux-gnueabihf/lib/[:$USERLAND_PATH/build/lib/]
```

### arm64 (legacy default)

| Component | Source |
|-----------|--------|
| Base image | `ubuntu:16.04` |
| Cross GCC | `gcc-aarch64-linux-gnu` / `g++-aarch64-linux-gnu` from Xenial apt |
| arm64 sysroot | `ports.ubuntu.com` xenial `arm64` dev packages |
| CMake | 3.31.8 |
| Python | 3.8.20 (same reason as armhf) |
| Maven | 3.9.6 |

Based on javacpp-presets `ci/install-arm.sh` (linux-arm64 Xenial docker path).

**Toradex i.MX8 Target:** 4× Cortex-A53 + 2× Cortex-A72 (i.MX8), `armv8-a` with ASIMD/NEON only — no dotprod, fp16, or bf16. OpenCV is built with `-march=armv8-a` and empty `CPU_DISPATCH`.

Compiler flags:

```bash
-Djavacpp.platform.compiler=aarch64-linux-gnu-g++
-Djava.library.path=/usr/aarch64-linux-gnu/lib/:/usr/lib/aarch64-linux-gnu/
```

## Xact-specific cppbuild patches

Branch `xact` extends `opencv/cppbuild.sh` for both embedded targets:

- **Python 3.6+** check and `PYTHON_DEFAULT_EXECUTABLE` for OpenCV Java bindings generation
- **OpenBLAS rpath** flags so opencv links against the preset-built `openblas` tree, not the host sysroot
- **armhf**: `-std=gnu99` for the legacy GCC 4.9.3 C compiler

Build openblas before opencv if running `cppbuild` manually:

```bash
bash cppbuild.sh -platform linux-arm64 install systems openblas
bash cppbuild.sh -platform linux-arm64 install opencv
```

## Publishing workflow

1. Build on branch `xact`:
   ```bash
   ./docker/linux-armhf/build-armhf.sh build
   ./docker/linux-arm64/build-arm64.sh build
   ```
2. Collect JARs from `javacpp/target/`, `openblas/target/`, `opencv/target/`.

## Directory layout

```
docker/
  README.md                 ← this file
  linux-armhf/
    Dockerfile              ← Xenial + RPi GCC 4.9.3 (production)
    Dockerfile.modern       ← Ubuntu 22.04 cross-GCC (reference)
    build-armhf.sh
    setup-rpi-toolchain.sh
  linux-arm64/
    Dockerfile              ← Xenial + gcc-aarch64-linux-gnu (production)
    Dockerfile.modern       ← Ubuntu 22.04 cross-GCC (reference)
    build-arm64.sh
    setup-aarch64-toolchain.sh
    aarch64-linux-gnu-g++-xenial  ← strips -mno-outline-atomics for GCC 5.x
```
