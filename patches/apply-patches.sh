#!/usr/bin/env bash
# Idempotently apply (or revert) SM7125 Sailfish OS / Hybris 18.1 patches.
# Usage: apply-patches.sh [tree_root] [--group pass1|pass2] [--only <name>] [--revert]
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TREE_ROOT=""
GROUP=""
ONLY=""
REVERT=0

while [[ $# -gt 0 ]]; do
    case "$1" in
        --group)
            [[ $# -ge 2 ]] || { echo "ERROR: --group requires a value." >&2; exit 1; }
            GROUP="$2"
            shift 2
            ;;
        --only)
            [[ $# -ge 2 ]] || { echo "ERROR: --only requires a value." >&2; exit 1; }
            ONLY="$2"
            shift 2
            ;;
        --revert)
            REVERT=1
            shift
            ;;
        -h|--help)
            echo "Usage: $0 [tree_root] [--group pass1|pass2] [--only <patch-filename>] [--revert]"
            exit 0
            ;;
        *)
            [[ -z "$TREE_ROOT" ]] || { echo "ERROR: Unexpected argument '$1'" >&2; exit 1; }
            TREE_ROOT="$1"
            shift
            ;;
    esac
done

TREE_ROOT="${TREE_ROOT:-$(cd "$SCRIPT_DIR/../.." && pwd)}"

if [[ ! -d "$TREE_ROOT/build" ]]; then
    echo "[droid-config-sm7125] Skipping patches: '$TREE_ROOT' does not look like a Hybris 18.1 source root."
    exit 0
fi

cd "$TREE_ROOT"

if [[ "$REVERT" -eq 0 && -z "$ONLY" && "$GROUP" != "pass1" ]]; then
    # mer-hybris hybris-18.1 links external/chromium-webview/Android.mk -> patches/Android.mk,
    # which upstream LineageOS main renamed to os_pickup.mk; Sailfish OS does not build Android webview.
    if [[ -L "$TREE_ROOT/external/chromium-webview/Android.mk" && ! -e "$TREE_ROOT/external/chromium-webview/Android.mk" ]]; then
        echo "[droid-config-sm7125] Removing dangling external/chromium-webview/Android.mk symlink"
        rm -f "$TREE_ROOT/external/chromium-webview/Android.mk"
    fi

    # Install SM7125 mountpoint fixup override.
    # hybris/hybris-boot/Android.mk checks hybris/fixup-mountpoints first, while
    # droid-hal-device.inc invokes hybris/hybris-boot/fixup-mountpoints directly.
    if [[ -d "$TREE_ROOT/hybris" ]]; then
        fixup="$SCRIPT_DIR/../hybris/fixup-mountpoints"
        echo "[droid-config-sm7125] Installing hybris/fixup-mountpoints"
        install -m 0755 "$fixup" "$TREE_ROOT/hybris/fixup-mountpoints"
        if [[ -d "$TREE_ROOT/hybris/hybris-boot" ]]; then
            install -m 0755 "$fixup" "$TREE_ROOT/hybris/hybris-boot/fixup-mountpoints"
        fi
    fi
fi

shopt -s nullglob
patches=()
if [[ -n "$GROUP" ]]; then
    [[ -d "$SCRIPT_DIR/$GROUP" ]] || { echo ">>> [PATCH] ERROR: Unknown patch group '$GROUP'" >&2; exit 1; }
    patches=("$SCRIPT_DIR/$GROUP"/*.patch)
else
    patches=("$SCRIPT_DIR"/*.patch "$SCRIPT_DIR"/pass1/*.patch "$SCRIPT_DIR"/pass2/*.patch)
fi

if [[ -n "$ONLY" ]]; then
    filtered=()
    for p in "${patches[@]}"; do
        [[ "$(basename "$p")" == *"$ONLY"* ]] && filtered+=("$p")
    done
    if [[ ${#filtered[@]} -eq 0 ]]; then
        echo ">>> [PATCH] ERROR: No patch matches --only $ONLY" >&2
        exit 1
    fi
    patches=("${filtered[@]}")
fi

if [[ ${#patches[@]} -eq 0 ]]; then
    echo ">>> [PATCH] No matching patches found."
    exit 0
fi

if [[ "$REVERT" -eq 1 ]]; then
    total="${#patches[@]}"
    idx=0
    for (( i=total-1; i>=0; i-- )); do
        idx=$((idx + 1))
        p="${patches[$i]}"
        name="$(basename "$p")"
        if patch -p1 -R --dry-run -s -f -i "$p" >/dev/null 2>&1; then
            if patch -p1 -R -s -f -i "$p"; then
                echo ">>> [PATCH] Reverted (${idx}/${total}): $name"
            else
                echo ">>> [PATCH] Failed (${idx}/${total}): $name" >&2
                exit 1
            fi
        else
            echo ">>> [PATCH] Already reverted (${idx}/${total}): $name"
        fi
    done
    exit 0
fi

total="${#patches[@]}"
idx=0
for p in "${patches[@]}"; do
    idx=$((idx + 1))
    name="$(basename "$p")"
    if [[ "$name" == *-fake-crypt-* && ! -d "$TREE_ROOT/external/fake_crypt" ]]; then
        echo ">>> [PATCH] Skipped (${idx}/${total}): $name (external/fake_crypt not cloned)"
        continue
    fi
    if [[ "$name" == *-sailfish-fpd-community-* && ! -d "$TREE_ROOT/hybris/mw/sailfish-fpd-community" ]]; then
        echo ">>> [PATCH] Skipped (${idx}/${total}): $name (hybris/mw/sailfish-fpd-community not cloned)"
        continue
    fi
    if patch -p1 -R --dry-run -s -f -i "$p" >/dev/null 2>&1; then
        echo ">>> [PATCH] Already applied (${idx}/${total}): $name"
    elif patch -p1 --dry-run -s -f -i "$p" >/dev/null 2>&1; then
        if patch -p1 -N -s -f -i "$p"; then
            echo ">>> [PATCH] Applied (${idx}/${total}): $name"
        else
            echo ">>> [PATCH] Failed (${idx}/${total}): $name" >&2
            exit 1
        fi
    else
        echo ">>> [PATCH] Failed (${idx}/${total}): $name" >&2
        exit 1
    fi
done
