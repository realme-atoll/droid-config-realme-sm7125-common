#!/usr/bin/env bash
# Standalone Sailfish OS (Hybris 18.1) HAL/boot builder for Realme SM7125 (RMX2061, RMX2170, RMX3081).
#
# Usage (from the hybris-18.1 source root):
#   ./droid-config-realme-sm7125-common/build.sh [-d <codename>] [--hal-only]

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TREE_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
TARGET_CODENAME="RMX2170"

while [[ $# -gt 0 ]]; do
    case "$1" in
        -d|--device)
            TARGET_CODENAME="$2"
            shift 2
            ;;
        --hal-only)
            shift
            ;;
        *)
            echo "Usage: $0 [-d <codename>] [--hal-only]" >&2
            exit 1
            ;;
    esac
done

HADK_ENV="$SCRIPT_DIR/hadk.env-${TARGET_CODENAME}"
if [[ ! -f "$HADK_ENV" ]]; then
    echo "ERROR: $HADK_ENV not found." >&2
    exit 1
fi

# shellcheck disable=SC1090
source "$HADK_ENV"

cd "$TREE_ROOT"

if [[ -f "$TREE_ROOT/hybris-patches/apply-patches.sh" ]]; then
    echo ">>> Applying mer-hybris hybris-patches"
    bash "$TREE_ROOT/hybris-patches/apply-patches.sh" --mb
fi
echo ">>> Applying SM7125 Sailfish OS patches"
bash "$SCRIPT_DIR/patches/apply-patches.sh" "$TREE_ROOT"

set +u
# shellcheck disable=SC1091
source build/envsetup.sh
lunch "$HABUILD_TARGET"
export ALLOW_MISSING_DEPENDENCIES=true
export LC_ALL="C.UTF-8"
# shellcheck disable=SC2086
m -j"$(nproc)" $HYBRIS_TARGETS
set -u

echo ">>> Optional targets (if synced): systemimage vendorimage odmimage droidmedia libui_compat_layer"
echo ">>> Build outputs in: $TREE_ROOT/out/target/product/${DEVICE}"
ls -lh "$TREE_ROOT/out/target/product/${DEVICE}"/{hybris-boot.img,dtbo.img,boot.img} 2>/dev/null || true
