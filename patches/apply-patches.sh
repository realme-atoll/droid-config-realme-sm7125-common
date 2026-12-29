#!/usr/bin/env bash
# Idempotently apply Sailfish OS / Hybris 18.1 adaptation patches to the source root.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TREE_ROOT="${1:-$(cd "$SCRIPT_DIR/.." && pwd)}"

if [[ ! -d "$TREE_ROOT/build" ]]; then
    echo "[droid-config-sm7125] Skipping patches: '$TREE_ROOT' does not look like a Hybris 18.1 source root."
    exit 0
fi

cd "$TREE_ROOT"

# mer-hybris hybris-18.1 links external/chromium-webview/Android.mk -> patches/Android.mk,
# which upstream LineageOS main renamed to os_pickup.mk; Sailfish OS does not build Android webview.
if [[ -L "$TREE_ROOT/external/chromium-webview/Android.mk" && ! -e "$TREE_ROOT/external/chromium-webview/Android.mk" ]]; then
    echo "[droid-config-sm7125] Removing dangling external/chromium-webview/Android.mk symlink"
    rm -f "$TREE_ROOT/external/chromium-webview/Android.mk"
fi

# Install SM7125 mountpoint fixup override.
# hybris/hybris-boot/Android.mk checks hybris/fixup-mountpoints first, while
# droid-hal-device.inc invokes hybris/hybris-boot/fixup-mountpoints directly.
if [[ -f "$SCRIPT_DIR/../fixup-mountpoints" && -d "$TREE_ROOT/hybris" ]]; then
    echo "[droid-config-sm7125] Installing hybris/fixup-mountpoints"
    install -m 0755 "$SCRIPT_DIR/../fixup-mountpoints" "$TREE_ROOT/hybris/fixup-mountpoints"
    if [[ -d "$TREE_ROOT/hybris/hybris-boot" ]]; then
        install -m 0755 "$SCRIPT_DIR/../fixup-mountpoints" "$TREE_ROOT/hybris/hybris-boot/fixup-mountpoints"
    fi
fi

shopt -s nullglob
patches=("$SCRIPT_DIR"/*.patch)
if [[ ${#patches[@]} -eq 0 ]]; then
    echo "[droid-config-sm7125] No Sailfish-specific patches in $SCRIPT_DIR"
    exit 0
fi

for p in "${patches[@]}"; do
    name="$(basename "$p")"
    if [[ "$name" == *-fake-crypt-* && ! -d "$TREE_ROOT/external/fake_crypt" ]]; then
        echo "[droid-config-sm7125] Skipping $name (external/fake_crypt not cloned yet)"
        continue
    fi
    if [[ "$name" == *-sailfish-fpd-community-* && ! -d "$TREE_ROOT/hybris/mw/sailfish-fpd-community" ]]; then
        echo "[droid-config-sm7125] Skipping $name (hybris/mw/sailfish-fpd-community not cloned yet)"
        continue
    fi
    if patch -p1 -R --dry-run -s -f -i "$p" >/dev/null 2>&1; then
        echo "[droid-config-sm7125] Already applied: $name"
    elif patch -p1 --dry-run -s -f -i "$p" >/dev/null 2>&1; then
        echo "[droid-config-sm7125] Applying: $name"
        patch -p1 -N -s -f -i "$p"
    else
        echo "[droid-config-sm7125] ERROR: Failed to apply $name cleanly at $TREE_ROOT" >&2
        exit 1
    fi
done

echo "[droid-config-sm7125] All patches verified."
