#!/usr/bin/env bash
# Build systems, openblas, and opencv for linux-armhf inside Docker.
#
# Default toolchain matches javacpp-presets tag 1.5.4 (ci/install-travis.sh):
#   raspberrypi/tools GCC 4.9.3 + userland on Ubuntu 16.04.
# Check out that tag before building for an older target:
#   git checkout 1.5.4
#
# Usage (from anywhere):
#   docker/linux-armhf/build-armhf.sh [command] [options]
#
# Commands:
#   build          Run Maven install in the container (default)
#   build-javacpp  Build javacpp-linux-armhf.jar (from ../javacpp)
#   docker         Build the Docker image only
#   shell          Interactive shell with repo mounted at /workspace
#   cppbuild       Run cppbuild.sh only (native libs, no JavaCPP/Maven JNI)
#
# Options:
#   --modern     Use Ubuntu 22.04 + gcc-arm-linux-gnueabihf (Dockerfile.modern)
#   --userland   (legacy only) Rebuild userland if missing; legacy image already includes it
#   --no-cache   docker build --no-cache
#   -j N         Parallel make jobs (default: 2 legacy, else nproc)
#
# Environment:
#   IMAGE_NAME   Docker image tag (default: javacpp-presets-linux-armhf)
#   MAVEN_ARGS   Extra arguments passed to mvn
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
JAVACPP_DIR="$(cd "$REPO_ROOT/../javacpp" 2>/dev/null && pwd || echo "")"
USE_MODERN=0
WITH_USERLAND=0
DOCKER_BUILD_EXTRA=()
COMMAND=build

usage() {
    sed -n '2,28p' "$0" | sed 's/^# \?//'
    exit "${1:-0}"
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help) usage 0 ;;
        build|build-javacpp|docker|shell|cppbuild) COMMAND="$1"; shift ;;
        --modern) USE_MODERN=1; shift ;;
        --userland) WITH_USERLAND=1; shift ;;
        --no-cache) DOCKER_BUILD_EXTRA+=(--no-cache); shift ;;
        -j)
            shift
            MAKEJ="${1:?-j requires a number}"
            shift
            ;;
        *) echo "Unknown option: $1" >&2; usage 1 ;;
    esac
done

if [[ "$USE_MODERN" -eq 1 ]]; then
    IMAGE_NAME="${IMAGE_NAME:-javacpp-presets-linux-armhf-modern}"
    DOCKERFILE="$SCRIPT_DIR/Dockerfile.modern"
    MAKEJ="${MAKEJ:-$(nproc 2>/dev/null || echo 4)}"
else
    IMAGE_NAME="${IMAGE_NAME:-javacpp-presets-linux-armhf}"
    DOCKERFILE="$SCRIPT_DIR/Dockerfile"
    MAKEJ="${MAKEJ:-2}"
fi

docker_build() {
    echo "Building image $IMAGE_NAME ($DOCKERFILE) ..."
    docker build "${DOCKER_BUILD_EXTRA[@]}" -t "$IMAGE_NAME" -f "$DOCKERFILE" "$SCRIPT_DIR"
}

docker_run() {
    local -a run_args=(
        --rm
        -e MAKEJ="$MAKEJ"
        -e MAVEN_OPTS="${MAVEN_OPTS:--Xss2m -Xmx4g}"
        -v "$REPO_ROOT:/workspace:rw"
        -w /workspace
    )
    if [[ -n "$JAVACPP_DIR" && -d "$JAVACPP_DIR" ]]; then
        run_args+=(-v "$JAVACPP_DIR:/workspace-javacpp:rw")
    fi
    if [[ -t 0 ]]; then
        run_args+=(-it)
    fi
    docker run "${run_args[@]}" "$IMAGE_NAME" "$@"
}

container_maven_options_modern() {
    printf '%s' \
        "-Djavacpp.platform.compiler=arm-linux-gnueabihf-g++ " \
        "-Djava.library.path=/usr/arm-linux-gnueabihf/lib/:/usr/lib/arm-linux-gnueabihf/\${USERLAND_PATH:+\${USERLAND_PATH}/build/lib/}" \
        " ${MAVEN_ARGS:-}"
}

container_legacy_preamble() {
    local extra_userland=""
    if [[ "$WITH_USERLAND" -eq 1 ]]; then
        extra_userland='source /usr/local/bin/setup-rpi-toolchain.sh && setup_userland'
    fi
    cat <<EOF
source /usr/local/bin/setup-rpi-toolchain.sh
${extra_userland}
MAVEN_OPTIONS="\$(maven_options_armhf)"
EOF
}

container_modern_userland() {
    if [[ "$WITH_USERLAND" -ne 1 ]]; then
        return
    fi
    cat <<'EOF'
if [[ ! -d /tmp/userland-master/build/lib ]]; then
  curl -fsSL -o /tmp/userland-master.tar.gz https://github.com/raspberrypi/userland/archive/master.tar.gz
  tar -xzf /tmp/userland-master.tar.gz -C /tmp
  (cd /tmp/userland-master && bash buildme)
fi
export USERLAND_PATH=/tmp/userland-master
EOF
}

case "$COMMAND" in
    docker)
        docker_build
        ;;
    build)
        docker_build
        if [[ "$USE_MODERN" -eq 1 ]]; then
            docker_run bash -ec "
set -euo pipefail
export MAKEJ=$MAKEJ
$(container_modern_userland)
MAVEN_OPTIONS=\"$(container_maven_options_modern)\"
echo \"MAVEN_OPTIONS=\$MAVEN_OPTIONS\"
mvn install -B -U --projects .,systems,openblas,opencv -Djavacpp.platform=linux-armhf \$MAVEN_OPTIONS
"
        else
            docker_run bash -ec "
set -euo pipefail
export MAKEJ=$MAKEJ
$(container_legacy_preamble)
echo \"MAVEN_OPTIONS=\$MAVEN_OPTIONS\"
mvn install -B -U --projects .,systems,openblas,opencv -Djavacpp.platform=linux-armhf \$MAVEN_OPTIONS
"
        fi
        ;;
    cppbuild)
        docker_build
        if [[ "$USE_MODERN" -eq 1 ]]; then
            docker_run bash -ec "
set -euo pipefail
export MAKEJ=$MAKEJ
bash cppbuild.sh -platform linux-armhf install systems openblas opencv
"
        else
            docker_run bash -ec "
set -euo pipefail
export MAKEJ=$MAKEJ
source /usr/local/bin/setup-rpi-toolchain.sh
bash cppbuild.sh -platform linux-armhf install systems openblas opencv
"
        fi
        ;;
    shell)
        docker_build
        if [[ "$USE_MODERN" -eq 1 ]]; then
            docker_run bash -ec "
export MAKEJ=$MAKEJ
export MAVEN_OPTIONS=\"-Djavacpp.platform.compiler=arm-linux-gnueabihf-g++ -Djava.library.path=/usr/arm-linux-gnueabihf/lib/:/usr/lib/arm-linux-gnueabihf/\"
echo 'Modern toolchain (Ubuntu cross-GCC). Repo at /workspace.'
exec bash
"
        else
            docker_run bash -ec "
export MAKEJ=$MAKEJ
source /usr/local/bin/setup-rpi-toolchain.sh
export MAVEN_OPTIONS=\"\$(maven_options_armhf)\"
echo 'Legacy 1.5.4 toolchain (raspberrypi/tools GCC 4.9.3). Repo at /workspace.'
echo \"MAVEN_OPTIONS=\$MAVEN_OPTIONS\"
exec bash
"
        fi
        ;;
    build-javacpp)
        if [[ -z "$JAVACPP_DIR" || ! -f "$JAVACPP_DIR/pom.xml" ]]; then
            echo "Error: javacpp repo not found at $REPO_ROOT/../javacpp" >&2
            echo "Clone it with: git clone --branch 1.5.13 https://github.com/bytedeco/javacpp.git $REPO_ROOT/../javacpp" >&2
            exit 1
        fi
        docker_build
        if [[ "$USE_MODERN" -eq 1 ]]; then
            docker_run bash -ec "
set -euo pipefail
export MAKEJ=$MAKEJ
cd /workspace-javacpp
mvn install -B -U -Dmaven.test.skip=true -Dinvoker.skip=true \
  -Djavacpp.platform=linux-armhf \
  -Djavacpp.platform.compiler=arm-linux-gnueabihf-g++ \
  -Djava.library.path=/usr/arm-linux-gnueabihf/lib/:/usr/lib/arm-linux-gnueabihf/
echo 'Done. Artifacts:'
ls -la target/*linux-armhf* 2>/dev/null || echo '(none found in target/)'
"
        else
            docker_run bash -ec "
set -euo pipefail
export MAKEJ=$MAKEJ
source /usr/local/bin/setup-rpi-toolchain.sh
cd /workspace-javacpp
mvn install -B -U -Dmaven.test.skip=true -Dinvoker.skip=true \
  -Djavacpp.platform=linux-armhf \
  -Djavacpp.platform.compiler=arm-linux-gnueabihf-g++ \
  -Djava.library.path=\$RPI_TOOLCHAIN/arm-linux-gnueabihf/lib/
echo 'Done. Artifacts:'
ls -la target/*linux-armhf* 2>/dev/null || echo '(none found in target/)'
"
        fi
        ;;
    *)
        usage 1
        ;;
esac
