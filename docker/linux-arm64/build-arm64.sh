#!/usr/bin/env bash
# Build systems, openblas, and opencv for linux-arm64 inside Docker.
#
# Default toolchain matches javacpp-presets ci/install-arm.sh on Ubuntu 16.04:
#   gcc-aarch64-linux-gnu cross compiler + ports.ubuntu.com arm64 dev libs.
#
# Usage (from anywhere):
#   docker/linux-arm64/build-arm64.sh [command] [options]
#
# Commands:
#   build          Run Maven install in the container (default)
#   build-javacpp  Build javacpp-linux-arm64.jar (from ../javacpp)
#   docker         Build the Docker image only
#   shell          Interactive shell with repo mounted at /workspace
#   cppbuild       Run cppbuild.sh only (native libs, no JavaCPP/Maven JNI)
#
# Options:
#   --modern     Use Ubuntu 22.04 + gcc-aarch64-linux-gnu (Dockerfile.modern)
#   --no-cache   docker build --no-cache
#   -j N         Parallel make jobs (default: 2 legacy, else nproc)
#
# Environment:
#   IMAGE_NAME   Docker image tag (default: javacpp-presets-linux-arm64)
#   MAVEN_ARGS   Extra arguments passed to mvn
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
JAVACPP_DIR="$(cd "$REPO_ROOT/../javacpp" 2>/dev/null && pwd || echo "")"
USE_MODERN=0
DOCKER_BUILD_EXTRA=()
COMMAND=build

usage() {
    sed -n '2,26p' "$0" | sed 's/^# \?//'
    exit "${1:-0}"
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help) usage 0 ;;
        build|build-javacpp|docker|shell|cppbuild) COMMAND="$1"; shift ;;
        --modern) USE_MODERN=1; shift ;;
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
    IMAGE_NAME="${IMAGE_NAME:-javacpp-presets-linux-arm64-modern}"
    DOCKERFILE="$SCRIPT_DIR/Dockerfile.modern"
    MAKEJ="${MAKEJ:-$(nproc 2>/dev/null || echo 4)}"
else
    IMAGE_NAME="${IMAGE_NAME:-javacpp-presets-linux-arm64}"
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

container_maven_options() {
    printf '%s' \
        "-Djavacpp.platform.compiler=aarch64-linux-gnu-g++ " \
        "-Djava.library.path=/usr/aarch64-linux-gnu/lib/:/usr/lib/aarch64-linux-gnu/" \
        " ${MAVEN_ARGS:-}"
}

container_legacy_preamble() {
    cat <<EOF
source /usr/local/bin/setup-aarch64-toolchain.sh
MAVEN_OPTIONS="\$(maven_options_arm64)"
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
MAVEN_OPTIONS=\"$(container_maven_options)\"
echo \"MAVEN_OPTIONS=\$MAVEN_OPTIONS\"
mvn install -B -U --projects .,systems,openblas,opencv -Djavacpp.platform=linux-arm64 \$MAVEN_OPTIONS
"
        else
            docker_run bash -ec "
set -euo pipefail
export MAKEJ=$MAKEJ
$(container_legacy_preamble)
echo \"MAVEN_OPTIONS=\$MAVEN_OPTIONS\"
mvn install -B -U --projects .,systems,openblas,opencv -Djavacpp.platform=linux-arm64 \$MAVEN_OPTIONS
"
        fi
        ;;
    cppbuild)
        docker_build
        docker_run bash -ec "
set -euo pipefail
export MAKEJ=$MAKEJ
bash cppbuild.sh -platform linux-arm64 install systems openblas opencv
"
        ;;
    shell)
        docker_build
        if [[ "$USE_MODERN" -eq 1 ]]; then
            docker_run bash -ec "
export MAKEJ=$MAKEJ
export MAVEN_OPTIONS=\"$(container_maven_options)\"
echo 'Modern toolchain (Ubuntu cross-GCC). Repo at /workspace.'
exec bash
"
        else
            docker_run bash -ec "
export MAKEJ=$MAKEJ
source /usr/local/bin/setup-aarch64-toolchain.sh
export MAVEN_OPTIONS=\"\$(maven_options_arm64)\"
echo 'Legacy Xenial toolchain (gcc-aarch64-linux-gnu). Repo at /workspace.'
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
  -Djavacpp.platform=linux-arm64 \
  -Djavacpp.platform.compiler=aarch64-linux-gnu-g++ \
  -Djava.library.path=/usr/aarch64-linux-gnu/lib/:/usr/lib/aarch64-linux-gnu/
echo 'Done. Artifacts:'
ls -la target/*linux-arm64* 2>/dev/null || echo '(none found in target/)'
"
        else
            docker_run bash -ec "
set -euo pipefail
export MAKEJ=$MAKEJ
$(container_legacy_preamble)
cd /workspace-javacpp
mvn install -B -U -Dmaven.test.skip=true -Dinvoker.skip=true \
  -Djavacpp.platform=linux-arm64 \$MAVEN_OPTIONS
echo 'Done. Artifacts:'
ls -la target/*linux-arm64* 2>/dev/null || echo '(none found in target/)'
"
        fi
        ;;
    *)
        usage 1
        ;;
esac
