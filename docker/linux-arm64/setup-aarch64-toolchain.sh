#!/usr/bin/env bash
# Ubuntu cross-GCC toolchain for linux-arm64 (javacpp-presets ci/install-arm.sh style).
set -euo pipefail

export PATH="/usr/bin:${PATH}"

export MAVEN_COMPILER_ARM64="-Djavacpp.platform.compiler=aarch64-linux-gnu-g++-xenial"
export MAVEN_LIBRARY_PATH_ARM64="-Djava.library.path=/usr/aarch64-linux-gnu/lib/:/usr/lib/aarch64-linux-gnu/"

maven_options_arm64() {
    printf '%s %s %s' \
        "${MAVEN_COMPILER_ARM64}" "${MAVEN_LIBRARY_PATH_ARM64}" "${MAVEN_ARGS:-}"
}
