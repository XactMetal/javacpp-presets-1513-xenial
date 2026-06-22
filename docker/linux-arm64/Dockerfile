# linux-arm64 image using Ubuntu 16.04 cross-GCC (javacpp-presets ci/install-arm.sh).
# Matches the legacy Xenial workflow used for armhf, but with gcc-aarch64-linux-gnu.
#
# Build:
#   docker/linux-arm64/build-arm64.sh build

FROM ubuntu:16.04

ENV DEBIAN_FRONTEND=noninteractive \
    JAVA_HOME=/usr/lib/jvm/java-8-openjdk-amd64 \
    MAVEN_OPTS="-Xss2m -Xmx4g" \
    MAKEJ=2 \
    PATH=/opt/cmake-3.31.8-linux-x86_64/bin:/opt/apache-maven-3.9.6/bin:${PATH} \
    CMAKE=/opt/cmake-3.31.8-linux-x86_64/bin/cmake

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates curl gnupg \
    && sed -i '/AddTrust_External_Root/d' /etc/ca-certificates.conf \
    && update-ca-certificates -f \
    && apt-get update \
    && apt-get install -y --no-install-recommends \
        build-essential pkg-config ccache clang \
        gcc-aarch64-linux-gnu g++-aarch64-linux-gnu gfortran-aarch64-linux-gnu \
        linux-libc-dev-arm64-cross binutils-multiarch \
        openjdk-8-jdk ant \
        python3 python3-minimal python3-dev python3-pip \
        swig git file wget unzip tar bzip2 gzip patch \
        autoconf-archive autogen automake make libtool \
        bison flex perl nasm yasm curl \
        libffi-dev zlib1g-dev \
        libasound2-dev freeglut3-dev libgtk2.0-dev libusb-dev \
    && rm -rf /var/lib/apt/lists/*

# OpenCV 4.13 gen_java.py needs Python 3.6+ (Xenial python3 is 3.5.2)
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

# arm64 headers/libs — ports.ubuntu.com (ci/install-arm.sh xenial docker)
RUN dpkg --add-architecture arm64 \
    && printf '%s\n' \
        'deb [arch=arm64] http://ports.ubuntu.com/ubuntu-ports xenial main restricted universe multiverse' \
        'deb [arch=arm64] http://ports.ubuntu.com/ubuntu-ports xenial-updates main restricted universe multiverse' \
        'deb [arch=arm64] http://ports.ubuntu.com/ubuntu-ports xenial-backports main restricted universe multiverse' \
        'deb [arch=arm64] http://ports.ubuntu.com/ubuntu-ports xenial-security main restricted universe multiverse' \
        >> /etc/apt/sources.list \
    && sed -i 's/deb http/deb [arch=amd64] http/g' /etc/apt/sources.list \
    && apt-get update \
    && apt-get install -y --no-install-recommends \
        libgtk2.0-dev:arm64 libasound2-dev:arm64 libusb-dev:arm64 \
        libusb-1.0-0-dev:arm64 libffi-dev:arm64 zlib1g-dev:arm64 libxcb1-dev:arm64 \
    && rm -rf /var/lib/apt/lists/*

# CMake 3.31.8 — OpenCV 4.13+ requires CMake 3.7+ (Xenial apt ships 3.5.1)
RUN curl -fsSL -o /tmp/cmake.tar.gz \
        https://github.com/Kitware/CMake/releases/download/v3.31.8/cmake-3.31.8-linux-x86_64.tar.gz \
    && tar -xzf /tmp/cmake.tar.gz -C /opt \
    && ln -sf /opt/cmake-3.31.8-linux-x86_64/bin/cmake /usr/bin/cmake \
    && ln -sf /opt/cmake-3.31.8-linux-x86_64/bin/ctest /usr/bin/ctest \
    && rm /tmp/cmake.tar.gz

# Maven 3.9.6
RUN curl -fsSL -o /tmp/maven.tar.gz \
        https://repo1.maven.org/maven2/org/apache/maven/apache-maven/3.9.6/apache-maven-3.9.6-bin.tar.gz \
    && tar -xzf /tmp/maven.tar.gz -C /opt \
    && ln -sf /opt/apache-maven-3.9.6/bin/mvn /usr/bin/mvn \
    && rm /tmp/maven.tar.gz

COPY aarch64-linux-gnu-g++-xenial /usr/local/bin/aarch64-linux-gnu-g++-xenial
COPY setup-aarch64-toolchain.sh /usr/local/bin/setup-aarch64-toolchain.sh
RUN chmod +x /usr/local/bin/aarch64-linux-gnu-g++-xenial /usr/local/bin/setup-aarch64-toolchain.sh \
    && aarch64-linux-gnu-gcc --version | head -1

WORKDIR /workspace

ENV MAVEN_OPTIONS="-Djavacpp.platform.compiler=aarch64-linux-gnu-g++-xenial -Djava.library.path=/usr/aarch64-linux-gnu/lib/:/usr/lib/aarch64-linux-gnu/"
