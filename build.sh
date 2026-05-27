#!/bin/bash
set -e

OUTPUT_DIR="$(pwd)/output"
IMAGE_NAME="jetson-airgap-builder"

echo "==== [1/3] Setting up local architecture cross-compilers ===="
# Automatically detect system architecture
ARCH=$(uname -m)
BUILD_FLAGS=""

if [ "$ARCH" != "aarch64" ] && [ "$ARCH" != "arm64" ]; then
    echo "Detected non-ARM64 build host ($ARCH). Enrolling QEMU-Static emulation layers..."
    docker run --rm --privileged multiarch/qemu-user-static --reset -p yes
    BUILD_FLAGS="--platform linux/arm64"
else
    echo "Detected native ARM64 build host ($ARCH). Proceeding with high-speed native compilation."
    # Explicitly enforce the target platform flag for Docker on macOS
    BUILD_FLAGS="--platform linux/arm64"
fi

echo "==== [2/3] Executing environment build engine ===="
mkdir -p "$OUTPUT_DIR"
docker build $BUILD_FLAGS -t $IMAGE_NAME .

echo "==== [3/3] Exporting fully packaged tarball asset ===="
docker run $BUILD_FLAGS --rm -v "$OUTPUT_DIR":/output $IMAGE_NAME

echo "=========================================================="
echo " SUCCESS: Your air-gapped environment file is ready:"
echo " -> $OUTPUT_DIR/opft_dependencies_bundle.tar.gz"
echo "=========================================================="