# linux-armhf image using the javacpp-presets 1.5.4 toolchain:
#   raspberrypi/tools (GCC 4.9.3 Linaro) + raspberrypi/userland
# See ci/install-travis.sh at tag 1.5.4.
#
# Build with matching sources:
#   git checkout 1.5.4
#   docker/linux-armhf/build-armhf.sh build
#
# Modern Debian cross-GCC (Ubuntu 22.04): use Dockerfile.modern and --modern.

FROM ubuntu:16.04

ENV DEBIAN_FRONTEND=noninteractive \
    JAVA_HOME=/usr/lib/jvm/java-8-openjdk-amd64 \
    MAVEN_OPTS="-Xss2m -Xmx4g" \
    MAKEJ=2 \
    RPI_TOOLS_ROOT=/opt/rpi-tools \
    RPI_TOOLCHAIN=/opt/rpi-tools/arm-bcm2708/arm-rpi-4.9.3-linux-gnueabihf \
    USERLAND_PATH=/opt/userland-master \
    PATH=/opt/cmake-3.31.8-linux-x86_64/bin:/opt/apache-maven-3.9.6/bin:/opt/rpi-tools/arm-bcm2708/arm-rpi-4.9.3-linux-gnueabihf/bin:${PATH} \
    CMAKE=/opt/cmake-3.31.8-linux-x86_64/bin/cmake

# Host build tools + i386 runtime (install-travis.sh linux-armhf)
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates curl gnupg \
    && sed -i '/AddTrust_External_Root/d' /etc/ca-certificates.conf \
    && update-ca-certificates -f \
    && dpkg --add-architecture i386 \
    && apt-get update \
    && apt-get install -y --no-install-recommends \
        libc6:i386 libncurses5:i386 libstdc++6:i386 lib32z1 \
        build-essential pkg-config ccache clang \
        openjdk-8-jdk ant \
        python3 python3-minimal python3-dev python3-pip \
        swig git file wget unzip tar bzip2 gzip patch \
        autoconf-archive autogen automake make libtool \
        bison flex perl nasm yasm curl \
        libffi-dev zlib1g-dev \
        libasound2-dev freeglut3-dev libgtk2.0-dev libusb-dev \
    && rm -rf /var/lib/apt/lists/*

# OpenCV 4.13 gen_java.py needs Python 3.6+ (f-strings); Xenial python3 is 3.5.2
# Build a minimal Python 3.8 from source (deadsnakes PPA no longer supports Xenial)
RUN curl -fsSL -o /tmp/python.tar.xz \
        https://www.python.org/ftp/python/3.8.20/Python-3.8.20.tar.xz \
    && tar -xf /tmp/python.tar.xz -C /tmp \
    && cd /tmp/Python-3.8.20 \
    && ./configure --prefix=/opt/python3.8 --without-ensurepip --disable-test-modules >/dev/null \
    && make -j$(nproc) >/dev/null 2>&1 \
    && make install >/dev/null 2>&1 \
    && ln -sf /opt/python3.8/bin/python3.8 /usr/local/bin/python3.8 \
    && python3.8 --version \
    && rm -rf /tmp/python.tar.xz /tmp/Python-3.8.20

ENV PYTHON_DEFAULT_EXECUTABLE=/usr/local/bin/python3.8

# armhf headers/libs — ports.ubuntu.com only (ci/install-arm.sh xenial docker)
RUN dpkg --add-architecture armhf \
    && printf '%s\n' \
        'deb [arch=armhf] http://ports.ubuntu.com/ubuntu-ports xenial main restricted universe multiverse' \
        'deb [arch=armhf] http://ports.ubuntu.com/ubuntu-ports xenial-updates main restricted universe multiverse' \
        'deb [arch=armhf] http://ports.ubuntu.com/ubuntu-ports xenial-backports main restricted universe multiverse' \
        'deb [arch=armhf] http://ports.ubuntu.com/ubuntu-ports xenial-security main restricted universe multiverse' \
        >> /etc/apt/sources.list \
    && sed -i 's/deb http/deb [arch=amd64,i386] http/g' /etc/apt/sources.list \
    && sed -i 's/deb \[arch=amd64,i386\] http:\/\/security/deb [arch=amd64,i386] http:\/\/security/g' /etc/apt/sources.list \
    && apt-get update \
    && apt-get install -y --no-install-recommends \
        libgtk2.0-dev:armhf libasound2-dev:armhf libusb-dev:armhf \
        libusb-1.0-0-dev:armhf libffi-dev:armhf zlib1g-dev:armhf libxcb1-dev:armhf \
    && rm -rf /var/lib/apt/lists/*

# CMake 3.31.8 — OpenCV 4.13+ requires CMake 3.7+ (Xenial apt ships 3.5.1)
RUN curl -fsSL -o /tmp/cmake.tar.gz \
        https://github.com/Kitware/CMake/releases/download/v3.31.8/cmake-3.31.8-linux-x86_64.tar.gz \
    && tar -xzf /tmp/cmake.tar.gz -C /opt \
    && ln -sf /opt/cmake-3.31.8-linux-x86_64/bin/cmake /usr/bin/cmake \
    && ln -sf /opt/cmake-3.31.8-linux-x86_64/bin/ctest /usr/bin/ctest \
    && rm /tmp/cmake.tar.gz

# Maven 3.9.6 (3.6.3+ required; matches Dockerfile.modern / deploy-ubuntu)
RUN curl -fsSL -o /tmp/maven.tar.gz \
        https://repo1.maven.org/maven2/org/apache/maven/apache-maven/3.9.6/apache-maven-3.9.6-bin.tar.gz \
    && tar -xzf /tmp/maven.tar.gz -C /opt \
    && ln -sf /opt/apache-maven-3.9.6/bin/mvn /usr/bin/mvn \
    && rm /tmp/maven.tar.gz

COPY setup-rpi-toolchain.sh /usr/local/bin/setup-rpi-toolchain.sh
RUN chmod +x /usr/local/bin/setup-rpi-toolchain.sh \
    && /usr/local/bin/setup-rpi-toolchain.sh \
    && bash -c 'source /usr/local/bin/setup-rpi-toolchain.sh && setup_userland' \
    && arm-linux-gnueabihf-gcc --version | head -1

WORKDIR /workspace

# Default Maven flags (ci/install-travis.sh BUILD_COMPILER / BUILD_OPTIONS)
ENV MAVEN_OPTIONS="-Djavacpp.platform.compiler=arm-linux-gnueabihf-g++ -Djava.library.path=/opt/rpi-tools/arm-bcm2708/arm-rpi-4.9.3-linux-gnueabihf/arm-linux-gnueabihf/lib/:/opt/userland-master/build/lib/"
