#!/usr/bin/env bash
# Standalone Sailfish OS (Hybris 18.1) builder for Realme SM7125
# (RMX2061, RMX2170, RMX3081). Uses the SailfishOS-miatoll droid-system layout
# (official mer-hybris/droid-system-device) built from our own hybris-18.1 tree.
#
# Usage (from the hybris-18.1 source root):
#   ./droid-config-realme-sm7125-common/build.sh [-d <RMX2061|RMX2170|RMX3081>]
#       [--variant <user|userdebug>] [--rebuild-system] [--refresh-sdk]
#       [--hal-only | --sdk-only | --package-only]

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TREE_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
TARGET_CODENAME="RMX2170"
export BUILD_VARIANT="${BUILD_VARIANT:-userdebug}"
MODE="all"
REBUILD_SYSTEM="${FORCE_REBUILD_SYSTEM:-0}"
REFRESH_SDK="${SFOS_REFRESH_SDK:-0}"
PLATFORM_SDK_ROOT="${PLATFORM_SDK_ROOT:-$TREE_ROOT/sailfishos}"

while [[ $# -gt 0 ]]; do
    case "$1" in
        -d|--device)
            [[ $# -ge 2 ]] || { echo "ERROR: $1 requires a device codename." >&2; exit 1; }
            TARGET_CODENAME="$2"
            shift 2
            ;;
        --variant)
            [[ $# -ge 2 ]] || { echo "ERROR: $1 requires a variant (user|userdebug)." >&2; exit 1; }
            export BUILD_VARIANT="$2"
            shift 2
            ;;
        --rebuild-system) REBUILD_SYSTEM=1; shift ;;
        --refresh-sdk) REFRESH_SDK=1; shift ;;
        --hal-only) MODE="hal"; shift ;;
        --sdk-only) MODE="sdk"; shift ;;
        --package-only) MODE="package"; shift ;;
        *)
            echo "Usage: $0 [-d <codename>] [--variant <user|userdebug>] [--rebuild-system] [--refresh-sdk] [--hal-only|--sdk-only|--package-only]" >&2
            exit 1
            ;;
    esac
done

case "$BUILD_VARIANT" in
    user|userdebug) ;;
    *)
        echo "ERROR: Invalid BUILD_VARIANT '$BUILD_VARIANT' (expected user or userdebug)." >&2
        exit 1
        ;;
esac

HADK_ENV="$SCRIPT_DIR/hadk.env-${TARGET_CODENAME}"
if [[ ! -f "$HADK_ENV" ]]; then
    echo "ERROR: $HADK_ENV not found." >&2
    exit 1
fi
# shellcheck disable=SC1090
source "$HADK_ENV"

# shellcheck source=scripts/helpers.sh
source "$SCRIPT_DIR/scripts/helpers.sh"

stage_hal() {
    cd "$TREE_ROOT"
    local hal_marker="$TREE_ROOT/out/.hal_done_sailfish_${HABUILD_DEVICE}"
    rm -f "$hal_marker"
    local ds_img_dir="$TREE_ROOT/out/droid-system-imgs/${HABUILD_DEVICE}"
    local out_dir="$TREE_ROOT/out/target/product/${HABUILD_DEVICE}"
    local dummy_anim="$TREE_ROOT/.sfos_dummy_bootanimation.zip"
    [[ -f "$dummy_anim" ]] || python3 "$SCRIPT_DIR/scripts/sfos_tools.py" empty-zip "$dummy_anim"

    local stamp_file="$ds_img_dir/.pass1_stamp"
    local pass1_stamp
    pass1_stamp="$(compute_pass1_stamp "$SCRIPT_DIR/patches/pass1"/*.patch)"

    local need_ds_imgs=0
    if [[ "$REBUILD_SYSTEM" -eq 1 ]]; then
        need_ds_imgs=1
    else
        for part in system vendor odm product system_ext; do
            [[ -s "$ds_img_dir/${part}.img" ]] || { need_ds_imgs=1; break; }
        done
    fi

    local hybris_patched=0
    if git -C "$TREE_ROOT/bionic" log -n 30 --format=%s 2>/dev/null | grep -qF "(hybris) Add support for get and list of properties."; then
        hybris_patched=1
    fi

    if [[ "$need_ds_imgs" -eq 0 ]]; then
        local cached_stamp
        cached_stamp="$(cat "$stamp_file" 2>/dev/null || true)"
        if [[ "$cached_stamp" != "$pass1_stamp" ]]; then
            if [[ "$hybris_patched" -eq 0 ]]; then
                echo ">>> Pass 1 inputs changed (or stamp missing); rebuilding droid-system images..."
                need_ds_imgs=1
            else
                echo "WARNING: Pass 1 stamp differs from current HEAD (hybris-patches already applied); reusing cached droid-system images." >&2
            fi
        fi
    fi

    # Pass 1: Build stock LineageOS 18.1 images WITHOUT hybris-patches (hybris-patches
    # empties TLS_SLOT_ART_THREAD_SELF, which prevents ART from compiling systemimage).
    if [[ "$need_ds_imgs" -eq 1 ]]; then
        if [[ "$hybris_patched" -eq 1 ]]; then
            echo "ERROR: hybris-patches is already applied, so ART cannot compile systemimage." >&2
            echo "       Reset bionic/build/frameworks/system (or run via gcp_script clean) and retry." >&2
            exit 1
        fi
        if [[ -L "$TREE_ROOT/external/chromium-webview/Android.mk" && ! -e "$TREE_ROOT/external/chromium-webview/Android.mk" ]]; then
            rm -f "$TREE_ROOT/external/chromium-webview/Android.mk"
        fi
        bash "$SCRIPT_DIR/patches/apply-patches.sh" "$TREE_ROOT" --group pass1
        echo ">>> Pass 1/2: Building unpatched LineageOS 18.1 droid-system images (flattened APEX)..."
        set +u
        # shellcheck disable=SC1091
        source build/envsetup.sh
        lunch "$HABUILD_TARGET"
        export ALLOW_MISSING_DEPENDENCIES=true
        export SKIP_ABI_CHECKS=true
        export OVERRIDE_TARGET_FLATTEN_APEX=true
        export TARGET_BOOTANIMATION="$dummy_anim"
        export LC_ALL="C.UTF-8"
        m -j"$(nproc)" systemimage vendorimage odmimage productimage systemextimage
        set -u
        mkdir -p "$ds_img_dir"
        for part in system vendor odm product system_ext; do
            cp -f "$out_dir/${part}.img" "$ds_img_dir/${part}.img"
        done
        printf '%s\n' "$pass1_stamp" > "$stamp_file"
        bash "$SCRIPT_DIR/patches/apply-patches.sh" "$TREE_ROOT" --group pass1 --revert
    else
        echo ">>> Using cached droid-system images in $ds_img_dir"
    fi

    # Pass 2: Apply mer-hybris hybris-patches + SM7125 patches and build hybris-hal/boot/dtbo.
    if [[ -f "$TREE_ROOT/hybris-patches/apply-patches.sh" ]]; then
        if [[ "$hybris_patched" -eq 1 ]]; then
            echo ">>> mer-hybris hybris-patches already applied; skipping"
        else
            echo ">>> Applying mer-hybris hybris-patches"
            bash "$TREE_ROOT/hybris-patches/apply-patches.sh" --mb
        fi
    fi
    local fpd_dir="$TREE_ROOT/hybris/mw/sailfish-fpd-community"
    local fcrypt_dir="$TREE_ROOT/external/fake_crypt"
    mkdir -p "$TREE_ROOT/hybris/mw"
    sync_helper_repo "$fpd_dir" "https://github.com/sailfishos-open/sailfish-fpd-community.git"
    sync_helper_repo "$fcrypt_dir" "https://github.com/erfanoabdi/fake_crypt.git"

    echo ">>> Applying SM7125 Sailfish OS patches"
    bash "$SCRIPT_DIR/patches/apply-patches.sh" "$TREE_ROOT"

    echo ">>> Pass 2/2: Building hybris targets ($HYBRIS_TARGETS libdroidmedia libminisf minimediaservice minisfservice libbiometry_fp_api fake_crypt)..."
    set +u
    # shellcheck disable=SC1091
    source build/envsetup.sh
    lunch "$HABUILD_TARGET"
    export ALLOW_MISSING_DEPENDENCIES=true
    export SKIP_ABI_CHECKS=true
    export OVERRIDE_TARGET_FLATTEN_APEX=true
    export TARGET_BOOTANIMATION="$dummy_anim"
    export LC_ALL="C.UTF-8"
    # shellcheck disable=SC2086
    m -j"$(nproc)" $HYBRIS_TARGETS libdroidmedia libminisf minimediaservice minisfservice libbiometry_fp_api fake_crypt
    set -u

    local hb_img="$out_dir/hybris-boot.img"
    [[ -f "$hb_img" ]] && python3 "$SCRIPT_DIR/scripts/sfos_tools.py" verify-bootimg "$hb_img"

    HABUILD_DEVICE="$HABUILD_DEVICE" bash "$fpd_dir/rpm/copy-hal.sh"
    mkdir -p "$TREE_ROOT/out"
    cp -f "$fpd_dir/droid-biometry-fp-0.0.0.tgz" "$TREE_ROOT/out/.droid-biometry-fp-0.0.0-${HABUILD_DEVICE}.tgz"

    local dm_ver="0.20260508.1"
    mkdir -p "$TREE_ROOT/rpm"
    sync_helper_repo "$TREE_ROOT/rpm/dhd" "https://github.com/mer-hybris/droid-hal-device.git"
    HABUILD_DEVICE="$HABUILD_DEVICE" bash "$TREE_ROOT/rpm/dhd/helpers/pack_source_droidmedia-localbuild.sh" "$dm_ver"
    mkdir -p "$TREE_ROOT/hybris/mw/droidmedia-localbuild/rpm"
    cp -f "$TREE_ROOT/rpm/dhd/helpers/droidmedia-localbuild.spec" "$TREE_ROOT/hybris/mw/droidmedia-localbuild/rpm/droidmedia.spec"
    sed -i \
        -e "s/0.0.0/${dm_ver}/" \
        -e "s/@PORT_ARCH@/${PORT_ARCH}/" \
        -e "s/@DEVICE@/${HABUILD_DEVICE}/" \
        "$TREE_ROOT/hybris/mw/droidmedia-localbuild/rpm/droidmedia.spec"
    mv -f "$TREE_ROOT/hybris/mw/droidmedia-${dm_ver}.tgz" "$TREE_ROOT/hybris/mw/droidmedia-localbuild/"
    mkdir -p "$TREE_ROOT/out"
    printf 'os_type=sailfish\ndevice=%s\nvariant=%s\n' "$HABUILD_DEVICE" "$BUILD_VARIANT" > "$hal_marker"
}

stage_sdk() {
    resolve_latest_sailfish_release
    ensure_platform_sdk
    local sdk_chroot="$PLATFORM_SDK_ROOT/sdks/sfossdk/sdk-chroot"

    mkdir -p "$TREE_ROOT/rpm" "$TREE_ROOT/hybris/droid-configs/rpm" "$TREE_ROOT/hybris/droid-hal-version-${DEVICE}/rpm"
    sync_helper_repo "$TREE_ROOT/rpm/dhd" "https://github.com/mer-hybris/droid-hal-device.git"
    sync_helper_repo "$TREE_ROOT/hybris/droid-configs/droid-configs-device" "https://github.com/mer-hybris/droid-hal-configs.git"
    sync_helper_repo "$TREE_ROOT/hybris/droid-hal-version-${DEVICE}/droid-hal-version" "https://github.com/mer-hybris/droid-hal-version.git"
    local fpd_dir="$TREE_ROOT/hybris/mw/sailfish-fpd-community"
    local fpd_tgz_bak="$TREE_ROOT/out/.droid-biometry-fp-0.0.0-${HABUILD_DEVICE}.tgz"
    local fpd_owner_file="$fpd_dir/.droid-biometry-fp.device"
    local fpd_tmp_tgz=""
    local script_base
    script_base="$(basename "$SCRIPT_DIR")"
    mkdir -p "$TREE_ROOT/hybris/mw" "$TREE_ROOT/out"
    if [[ -f "$fpd_dir/droid-biometry-fp-0.0.0.tgz" ]] \
        && [[ "$(cat "$fpd_owner_file" 2>/dev/null || true)" == "$HABUILD_DEVICE" ]]; then
        fpd_tmp_tgz="$(mktemp)"
        cp -f "$fpd_dir/droid-biometry-fp-0.0.0.tgz" "$fpd_tmp_tgz"
        cp -f "$fpd_dir/droid-biometry-fp-0.0.0.tgz" "$fpd_tgz_bak"
    fi
    if ! sync_helper_repo "$fpd_dir" "https://github.com/sailfishos-open/sailfish-fpd-community.git"; then
        [[ -n "$fpd_tmp_tgz" ]] && rm -f "$fpd_tmp_tgz"
        exit 1
    fi
    if [[ -n "$fpd_tmp_tgz" ]]; then
        cp -f "$fpd_tmp_tgz" "$fpd_dir/droid-biometry-fp-0.0.0.tgz"
        rm -f "$fpd_tmp_tgz"
        printf '%s\n' "$HABUILD_DEVICE" > "$fpd_owner_file"
    elif [[ -f "$fpd_tgz_bak" ]]; then
        cp -f "$fpd_tgz_bak" "$fpd_dir/droid-biometry-fp-0.0.0.tgz"
        printf '%s\n' "$HABUILD_DEVICE" > "$fpd_owner_file"
    elif [[ -f "$TREE_ROOT/out/target/product/${HABUILD_DEVICE}/system/lib64/libbiometry_fp_api.so" || -f "$TREE_ROOT/out/target/product/${HABUILD_DEVICE}/system/lib/libbiometry_fp_api.so" ]]; then
        HABUILD_DEVICE="$HABUILD_DEVICE" bash "$fpd_dir/rpm/copy-hal.sh"
        cp -f "$fpd_dir/droid-biometry-fp-0.0.0.tgz" "$fpd_tgz_bak"
        printf '%s\n' "$HABUILD_DEVICE" > "$fpd_owner_file"
    else
        echo "ERROR: droid-biometry-fp-0.0.0.tgz and libbiometry_fp_api.so are missing; run --hal-only (option 1) to rebuild." >&2
        exit 1
    fi
    bash "$SCRIPT_DIR/patches/apply-patches.sh" "$TREE_ROOT" --only 0004-sailfish-fpd-community-user0-fpdata.patch

    local dhd_inc="$TREE_ROOT/rpm/dhd/droid-hal-device.inc"
    [[ -f "$dhd_inc" ]] && python3 "$SCRIPT_DIR/scripts/sfos_tools.py" patch-dhd-inc "$dhd_inc"

    cp -f "$SCRIPT_DIR/rpm/droid-hal-sm7125.inc" "$TREE_ROOT/rpm/droid-hal-sm7125.inc"
    cp -f "$SCRIPT_DIR/rpm/droid-hal-${HABUILD_DEVICE}.spec" "$TREE_ROOT/rpm/droid-hal-${HABUILD_DEVICE}.spec"
    cp -f "$SCRIPT_DIR/rpm/droid-config-sm7125.inc" "$TREE_ROOT/hybris/droid-configs/rpm/droid-config-sm7125.inc"
    cp -f "$SCRIPT_DIR/rpm/droid-config-${DEVICE}.spec" "$TREE_ROOT/hybris/droid-configs/rpm/droid-config-${DEVICE}.spec"
    rm -rf "$TREE_ROOT/hybris/droid-configs/patterns" "$TREE_ROOT/hybris/droid-configs/sparse"
    cp -a "$SCRIPT_DIR/patterns" "$TREE_ROOT/hybris/droid-configs/patterns"
    cp -a "$SCRIPT_DIR/sparse" "$TREE_ROOT/hybris/droid-configs/sparse"
    local has_udfps=0 ov
    for ov in ${DEVICE_OVERLAYS:-}; do
        [[ "$ov" == "udfps" ]] && has_udfps=1
        [[ -d "$SCRIPT_DIR/device-overlays/${ov}/sparse" ]] \
            && cp -a "$SCRIPT_DIR/device-overlays/${ov}/sparse/." "$TREE_ROOT/hybris/droid-configs/sparse/"
    done
    [[ -d "$SCRIPT_DIR/device-overlays/${HABUILD_DEVICE}/sparse" ]] \
        && cp -a "$SCRIPT_DIR/device-overlays/${HABUILD_DEVICE}/sparse/." "$TREE_ROOT/hybris/droid-configs/sparse/"
    cp -f "$SCRIPT_DIR/rpm/droid-hal-version-sm7125.inc" "$TREE_ROOT/hybris/droid-hal-version-${DEVICE}/rpm/droid-hal-version-sm7125.inc"
    cp -f "$SCRIPT_DIR/rpm/droid-hal-version-${DEVICE}.spec" "$TREE_ROOT/hybris/droid-hal-version-${DEVICE}/rpm/droid-hal-version-${DEVICE}.spec"

    prepare_droid_system

    # gcp_script syncs with --no-tags, which leaves external/libhybris without tags
    # (causing dhd's get_package_version() to fail running `git fetch --unshallow`).
    if [[ "${SFOS_OFFLINE:-0}" != "1" ]] \
        && git -C "$TREE_ROOT/external/libhybris" rev-parse --git-dir >/dev/null 2>&1 \
        && [[ -z "$(git -C "$TREE_ROOT/external/libhybris" tag -l 2>/dev/null)" ]]; then
        local libh_remote
        libh_remote="$(git -C "$TREE_ROOT/external/libhybris" remote | head -n1 || true)"
        echo ">>> Fetching tags for external/libhybris (required by dhd get_package_version)..."
        git -C "$TREE_ROOT/external/libhybris" fetch --tags --no-recurse-submodules "${libh_remote:-https://github.com/mer-hybris/libhybris.git}"
    fi

    for r in "$TREE_ROOT/rpm" "$TREE_ROOT/hybris/droid-configs" "$TREE_ROOT/hybris/droid-hal-version-${DEVICE}"; do
        [[ -d "$r/.git" ]] || git -C "$r" init -q
    done

    "$sdk_chroot" bash -lc "
        set -euo pipefail
        export ANDROID_ROOT='/parentroot${TREE_ROOT}'
        export RELEASE='${RELEASE}'
        source \"\$ANDROID_ROOT/${script_base}/hadk.env-${HABUILD_DEVICE}\"
        export RELEASE='${RELEASE}'
        cd \"\$ANDROID_ROOT\"
        if [ ! -e /srv/mer/targets/\${VENDOR}-\${DEVICE}-\${PORT_ARCH}/usr/bin/python ] && [ -e /srv/mer/targets/\${VENDOR}-\${DEVICE}-\${PORT_ARCH}/usr/bin/python3 ]; then
            sudo ln -sf python3 /srv/mer/targets/\${VENDOR}-\${DEVICE}-\${PORT_ARCH}/usr/bin/python
        fi
        LOCAL_REPO=\"\$ANDROID_ROOT/droid-local-repo/\$DEVICE\"
        rm -rf \"\$LOCAL_REPO/repodata\"
        bash rpm/dhd/helpers/build_packages.sh --droid-hal
        bash rpm/dhd/helpers/build_packages.sh --build=hybris/droid-system --spec=rpm/droid-system-\${DEVICE}.spec --no-auto-version
        bash rpm/dhd/helpers/build_packages.sh --build=hybris/mw/droidmedia-localbuild --no-auto-version --do-not-install
        bash rpm/dhd/helpers/build_packages.sh --build=hybris/mw/sailfish-fpd-community --spec=rpm/droid-biometry-fp.spec --do-not-install
        bash rpm/dhd/helpers/build_packages.sh --build=hybris/mw/sailfish-fpd-community --spec=rpm/droid-fake-crypt.spec --do-not-install
        sb2 -t \"\${VENDOR}-\${DEVICE}-\${PORT_ARCH}\" -m sdk-install -R zypper --no-gpg-checks --non-interactive --plus-repo \"\$LOCAL_REPO\" install --allow-unsigned-rpm --force-resolution droid-biometry-fp || true
        yes a | bash rpm/dhd/helpers/build_packages.sh --mw || true
        bash rpm/dhd/helpers/build_packages.sh --build=hybris/mw/sailfish-fpd-community --spec=rpm/sailfish-fpd-community.spec --no-auto-version || true
        MTP_SHIM_SRC=\"\$ANDROID_ROOT/${script_base}/mtp-nofalloc/sm7125_mtp_nofalloc.c\"
        if [ -f \"\$MTP_SHIM_SRC\" ]; then
            mkdir -p \"\$ANDROID_ROOT/hybris/droid-configs/sparse/usr/lib64\"
            sb2 -t \"\${VENDOR}-\${DEVICE}-\${PORT_ARCH}\" gcc -O2 -shared -fPIC -Wall -Wextra -Werror \
                -o \"\$ANDROID_ROOT/hybris/droid-configs/sparse/usr/lib64/libsm7125mtp-nofalloc.so\" \
                \"\$MTP_SHIM_SRC\" -pthread -ldl
        fi
        if [ "${has_udfps}" = "1" ]; then
            PLUGIN_SRC=\"\$ANDROID_ROOT/${script_base}/device-overlays/udfps/qml-plugin\"
            if [ -f \"\$PLUGIN_SRC/sm7125udfps.pro\" ]; then
                sb2 -t \"\${VENDOR}-\${DEVICE}-\${PORT_ARCH}\" -m sdk-install -R zypper --no-gpg-checks --non-interactive install qt5-qtdeclarative-devel qt5-qtdeclarative-qtquick-devel || true
                PLUGIN_BUILD=\"\$HOME/sm7125udfps-build\"
                rm -rf \"\$PLUGIN_BUILD\" && mkdir -p \"\$PLUGIN_BUILD\"
                sb2 -t \"\${VENDOR}-\${DEVICE}-\${PORT_ARCH}\" bash -c \"cd '\$PLUGIN_BUILD' && (qmake-qt5 '\$PLUGIN_SRC/sm7125udfps.pro' 2>/dev/null || qmake '\$PLUGIN_SRC/sm7125udfps.pro') && make -j\\\$(nproc)\"
                mkdir -p \"\$ANDROID_ROOT/hybris/droid-configs/sparse/usr/lib64/qt5/qml/Sm7125/Udfps\"
                cp -f \"\$PLUGIN_BUILD/libsm7125udfps.so\" \"\$ANDROID_ROOT/hybris/droid-configs/sparse/usr/lib64/qt5/qml/Sm7125/Udfps/\"
            fi
        fi
        bash rpm/dhd/helpers/build_packages.sh --configs
        sb2 -t \"\${VENDOR}-\${DEVICE}-\${PORT_ARCH}\" -m sdk-install -R zypper --no-gpg-checks --non-interactive --plus-repo \"\$LOCAL_REPO\" install --allow-unsigned-rpm --force-resolution \
            droid-system-\${DEVICE} \
            droidmedia gstreamer1.0-droid droidmedia-flashlight jolla-settings-system-flashlight \
            droid-biometry-fp droid-fake-crypt sailfish-fpd-community sailfish-devicelock-fpd \
            droid-hal-\${DEVICE} droid-hal-\${DEVICE}-kernel droid-hal-\${DEVICE}-kernel-modules droid-hal-\${DEVICE}-img-boot droid-hal-\${DEVICE}-img-recovery \
            droid-config-\${DEVICE} droid-config-\${DEVICE}-sailfish droid-config-\${DEVICE}-preinit-plugin droid-config-\${DEVICE}-pulseaudio-settings \
            mce-plugin-libhybris pulseaudio-modules-droid qt5-qpa-hwcomposer-plugin \
            ngfd-plugin-native-vibrator hybris-libsensorfw-qt5-binder qtscenegraph-adaptation || true
        bash rpm/dhd/helpers/build_packages.sh --version
        # Remove previous root-owned mic output so mic never blocks on the overwrite Y/n prompt
        sudo rm -rf \"\$ANDROID_ROOT\"/SailfishOS*-\"\${DEVICE}\"*/
        bash rpm/dhd/helpers/build_packages.sh --mic
    "
}

stage_package() {
    local out_dir="$TREE_ROOT/out/target/product/${HABUILD_DEVICE}"
    local rootfs_tar
    rootfs_tar="$(ls -1t "$TREE_ROOT"/SailfishOS*-"${DEVICE}"*/sfe-"${DEVICE}"-*.tar.bz2 2>/dev/null | head -n1 || true)"
    [[ -n "$rootfs_tar" ]] || { echo "ERROR: No Sailfish OS rootfs tarball found under $TREE_ROOT/SailfishOS*-${DEVICE}*/" >&2; exit 1; }
    local stamp pkg_release out_zip stage tar_base
    tar_base="$(basename "$rootfs_tar")"
    pkg_release="${tar_base#"sfe-${DEVICE}-"}"
    pkg_release="${pkg_release%"${EXTRA_NAME}.tar.bz2"}"
    if [[ -z "$pkg_release" || "$pkg_release" == *.tar.bz2 || "$pkg_release" == "$tar_base" ]]; then
        resolve_latest_sailfish_release
        pkg_release="$RELEASE"
    fi
    stamp="$(date +%Y%m%d)"
    out_zip="$out_dir/SailfishOS-${pkg_release}-Hybris18.1-${HABUILD_DEVICE}-${stamp}-recovery.zip"
    stage="$TREE_ROOT/.sfos_pkg_stage_${HABUILD_DEVICE}"
    rm -rf "$stage"
    mkdir -p "$stage/META-INF/com/google/android" "$stage/images"

    cp -f "$out_dir/hybris-boot.img" "$stage/images/boot.img"
    cp -f "$out_dir/dtbo.img" "$stage/images/dtbo.img"

    # Repack bzip2 -> gzip at the tar-stream level (no untar/retar, preserves all
    # metadata/owners/modes/symlinks/xattrs) and store uncompressed in the zip so
    # recovery streams straight through pigz/gzip instead of single-threaded bzip2.
    local -a bz_dec=(bzip2 -dc) gz_enc=(gzip -6)
    if command -v lbzip2 >/dev/null 2>&1; then
        bz_dec=(lbzip2 -dc)
    elif command -v pbzip2 >/dev/null 2>&1; then
        bz_dec=(pbzip2 -dc)
    fi
    if command -v pigz >/dev/null 2>&1; then
        gz_enc=(pigz -6)
    fi
    echo ">>> Repacking $(basename "$rootfs_tar") -> sailfishos-rootfs.tar.gz (${bz_dec[0]} | ${gz_enc[0]})..."
    "${bz_dec[@]}" "$rootfs_tar" | "${gz_enc[@]}" > "$stage/sailfishos-rootfs.tar.gz"

    # Rootfs is streamed directly in recovery, so staging only needs room for the
    # largest partition image (boot.img / dtbo.img) plus headroom.
    local max_img_bytes=0 f sz min_kb
    for f in "$stage/images/"*; do
        [[ -f "$f" ]] || continue
        sz="$(stat -c%s "$f" 2>/dev/null || stat -f%z "$f")"
        (( sz > max_img_bytes )) && max_img_bytes="$sz"
    done
    min_kb=$(( max_img_bytes / 1024 + 65536 ))
    (( min_kb < 196608 )) && min_kb=196608

    printf '# Sailfish OS Recovery Installer\n' > "$stage/META-INF/com/google/android/updater-script"
    sed -e "s|__RELEASE__|${pkg_release}|g" -e "s|__DEVICE__|${HABUILD_DEVICE}|g" -e "s|__MIN_KB__|${min_kb}|g" \
        "$SCRIPT_DIR/templates/update-binary.sh.tmpl" > "$stage/META-INF/com/google/android/update-binary"
    chmod 0755 "$stage/META-INF/com/google/android/update-binary"
    sed -e "s|__RELEASE__|${pkg_release}|g" -e "s|__DEVICE__|${HABUILD_DEVICE}|g" \
        "$SCRIPT_DIR/templates/FLASH_INSTRUCTIONS_RECOVERY.txt.tmpl" > "$stage/FLASH_INSTRUCTIONS.txt"

    rm -f "$out_zip"
    (
        cd "$stage"
        zip -r -1 "$out_zip" META-INF images FLASH_INSTRUCTIONS.txt
        zip -0 "$out_zip" sailfishos-rootfs.tar.gz
    )
    rm -rf "$stage"
    echo ">>> Recovery-flashable Sailfish OS zip ready: $out_zip"
    ls -lh "$out_zip"
}

case "$MODE" in
    hal) stage_hal ;;
    sdk) stage_sdk ;;
    package) stage_package ;;
    all) stage_hal; stage_sdk; stage_package ;;
esac
