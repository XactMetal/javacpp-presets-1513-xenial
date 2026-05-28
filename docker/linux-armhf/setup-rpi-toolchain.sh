#!/usr/bin/env bash
# Raspberry Pi GCC 4.9.3 cross toolchain (javacpp-presets tag 1.5.4 / ci/install-travis.sh).
# Source this file or run it once in the container image build.
set -euo pipefail

RPI_TOOLS_ROOT="${RPI_TOOLS_ROOT:-/opt/rpi-tools}"
RPI_TOOLCHAIN="${RPI_TOOLCHAIN:-${RPI_TOOLS_ROOT}/arm-bcm2708/arm-rpi-4.9.3-linux-gnueabihf}"
RPI_GFORTRAN_SRC="${RPI_TOOLS_ROOT}/arm-bcm2708/gcc-linaro-arm-linux-gnueabihf-raspbian/bin/arm-linux-gnueabihf-gfortran"
RPI_GFORTRAN_LIB="${RPI_TOOLS_ROOT}/arm-bcm2708/gcc-linaro-arm-linux-gnueabihf-raspbian/arm-linux-gnueabihf/lib"

if [[ ! -x "${RPI_TOOLCHAIN}/bin/arm-linux-gnueabihf-gcc" ]]; then
    echo "Installing raspberrypi/tools into ${RPI_TOOLS_ROOT} ..."
    mkdir -p "${RPI_TOOLS_ROOT}"
    curl -fsSL https://github.com/raspberrypi/tools/archive/master.tar.gz \
        | tar -xz --strip-components=1 -C "${RPI_TOOLS_ROOT}"
fi

mkdir -p "${RPI_TOOLCHAIN}/bin" "${RPI_TOOLCHAIN}/arm-linux-gnueabihf/lib"
ln -sf "${RPI_GFORTRAN_SRC}" "${RPI_TOOLCHAIN}/bin/arm-linux-gnueabihf-gfortran"
ln -sf "${RPI_GFORTRAN_LIB}"/libgfortran* "${RPI_TOOLCHAIN}/arm-linux-gnueabihf/lib/"

export PATH="${RPI_TOOLCHAIN}/bin:${PATH}"
export RPI_TOOLS_ROOT RPI_TOOLCHAIN

# ci/install-travis.sh (1.5.4)
export MAVEN_COMPILER_ARMHF="-Djavacpp.platform.compiler=arm-linux-gnueabihf-g++"
export MAVEN_LIBRARY_PATH_ARMHF="-Djava.library.path=${RPI_TOOLCHAIN}/arm-linux-gnueabihf/lib/"

setup_userland() {
    local userland="${USERLAND_PATH:-/opt/userland-master}"
    if [[ -f "${userland}/build/lib/libbcm_host.so" ]]; then
        export USERLAND_PATH="$userland"
        return 0
    fi
    echo "Installing raspberrypi/userland into ${userland} ..."
    if [[ ! -f "${userland}/interface/vmcs_host/CMakeLists.txt" ]]; then
        rm -rf "${userland}"
        mkdir -p "${userland}"
        curl -fsSL https://github.com/raspberrypi/userland/archive/master.tar.gz \
            | tar -xz --strip-components=1 -C "${userland}"
    fi
    # https://github.com/raspberrypi/userland/issues/603
    sed -i -e 's/"${INSTALL_TARGETS} vcilcs"/${INSTALL_TARGETS} vcilcs/g' \
        "${userland}/interface/vmcs_host/CMakeLists.txt"
    (cd "$userland" && bash buildme)
    export USERLAND_PATH="$userland"
}

maven_options_armhf() {
    local libpath="${RPI_TOOLCHAIN}/arm-linux-gnueabihf/lib/"
    if [[ -n "${USERLAND_PATH:-}" && -d "${USERLAND_PATH}/build/lib" ]]; then
        libpath="${libpath}:${USERLAND_PATH}/build/lib/"
    fi
    printf '%s -Djava.library.path=%s %s' \
        "${MAVEN_COMPILER_ARMHF}" "$libpath" "${MAVEN_ARGS:-}"
}
