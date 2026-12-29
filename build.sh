#!/usr/bin/env bash
# Standalone Sailfish OS 5.2.0.23 (Hybris 18.1) builder for Realme SM7125
# (RMX2061, RMX2170, RMX3081). Uses the SailfishOS-miatoll droid-system layout
# (official mer-hybris/droid-system-device) built from our own hybris-18.1 tree.
#
# Usage (from the hybris-18.1 source root):
#   ./droid-config-realme-sm7125-common/build.sh [-d <RMX2061|RMX2170|RMX3081>]
#       [--variant <user|userdebug>] [--hal-only | --sdk-only | --package-only]

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TREE_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
TARGET_CODENAME="RMX2170"
export BUILD_VARIANT="${BUILD_VARIANT:-userdebug}"
MODE="all"
PLATFORM_SDK_ROOT="${PLATFORM_SDK_ROOT:-$TREE_ROOT/sailfishos}"

while [[ $# -gt 0 ]]; do
    case "$1" in
        -d|--device)
            TARGET_CODENAME="$2"
            shift 2
            ;;
        --variant)
            export BUILD_VARIANT="$2"
            shift 2
            ;;
        --hal-only)
            MODE="hal"
            shift
            ;;
        --sdk-only)
            MODE="sdk"
            shift
            ;;
        --package-only)
            MODE="package"
            shift
            ;;
        *)
            echo "Usage: $0 [-d <codename>] [--variant <user|userdebug>] [--hal-only|--sdk-only|--package-only]" >&2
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

stage_hal() {
    cd "$TREE_ROOT"
    local ds_img_dir="$TREE_ROOT/out/droid-system-imgs/${HABUILD_DEVICE}"
    local out_dir="$TREE_ROOT/out/target/product/${HABUILD_DEVICE}"
    local dummy_anim="$TREE_ROOT/.sfos_dummy_bootanimation.zip"
    if [[ ! -f "$dummy_anim" ]]; then
        python3 -c 'import zipfile,sys; zipfile.ZipFile(sys.argv[1],"w").close()' "$dummy_anim"
    fi

    local need_ds_imgs=0
    for part in system vendor odm product system_ext; do
        if [[ ! -s "$ds_img_dir/${part}.img" ]]; then
            need_ds_imgs=1
            break
        fi
    done

    local hybris_patched=0
    if git -C "$TREE_ROOT/bionic" log -n 30 --format=%s 2>/dev/null | grep -qF "(hybris) Add support for get and list of properties."; then
        hybris_patched=1
    fi

    # Pass 1: Build stock LineageOS 18.1 images (system/vendor/odm/product/system_ext) WITHOUT hybris-patches,
    # matching SailfishOS-miatoll's droid-system base. hybris-patches empties TLS_SLOT_ART_THREAD_SELF in
    # bionic/libc/platform/bionic/tls_defines.h, which prevents ART (needed by systemimage) from compiling.
    if [[ "$need_ds_imgs" -eq 1 ]]; then
        if [[ "$hybris_patched" -eq 1 ]]; then
            echo "ERROR: hybris-patches is already applied, so ART cannot compile systemimage." >&2
            echo "       Reset bionic/build/frameworks/system (or run via gcp_script clean) and retry." >&2
            exit 1
        fi
        if [[ -L "$TREE_ROOT/external/chromium-webview/Android.mk" && ! -e "$TREE_ROOT/external/chromium-webview/Android.mk" ]]; then
            rm -f "$TREE_ROOT/external/chromium-webview/Android.mk"
        fi
        local pass1_patches=(
            "$SCRIPT_DIR/patches/0001-build-make-fs-config-generator-py3.patch"
            "$SCRIPT_DIR/patches/0003-frameworks-av-allow-codec2-without-omx.patch"
            "$SCRIPT_DIR/patches/0004-frameworks-av-disable-slow-jpeg-mode.patch"
            "$SCRIPT_DIR/patches/0005-frameworks-av-allow-graphic-metadata-buffer-64bit.patch"
            "$SCRIPT_DIR/patches/0006-frameworks-av-split-sps-pps-from-idr-codecconfig.patch"
        )
        local applied_pass1=()
        for p in "${pass1_patches[@]}"; do
            if [[ -f "$p" ]] && ! patch -p1 -R --dry-run -s -f -i "$p" >/dev/null 2>&1; then
                patch -p1 -N -s -f -i "$p"
                applied_pass1+=("$p")
            fi
        done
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
        # Restore repos before hybris-patches runs git am (Pass 2 re-applies via apply-patches.sh).
        for p in "${applied_pass1[@]}"; do
            patch -p1 -R -s -f -i "$p"
        done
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
    # Clone sailfish-fpd-community + fake_crypt (Keymaster 4.1 on Android 11) before applying patches
    # so patches/0008-fake-crypt-keymaster41.patch applies in the single flat apply-patches.sh pass.
    local fpd_dir="$TREE_ROOT/hybris/mw/sailfish-fpd-community"
    local fcrypt_dir="$TREE_ROOT/external/fake_crypt"
    mkdir -p "$TREE_ROOT/hybris/mw"
    [[ -d "$fpd_dir/.git" ]] || git clone --depth=1 https://github.com/sailfishos-open/sailfish-fpd-community.git "$fpd_dir"
    [[ -d "$fcrypt_dir/.git" ]] || git clone --depth=1 https://github.com/erfanoabdi/fake_crypt.git "$fcrypt_dir"

    echo ">>> Applying SM7125 Sailfish OS patches"
    bash "$SCRIPT_DIR/patches/apply-patches.sh" "$TREE_ROOT"

    # envsetup.sh references unbound vars (e.g. TOP); disable -u around Android shell helpers.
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

    # Guard against hybris-boot/Android.mk silently piping an empty cpio into gzip.
    local hb_img="$out_dir/hybris-boot.img"
    if [[ -f "$hb_img" ]]; then
        python3 - "$hb_img" <<'PY'
import struct, sys
p = sys.argv[1]
d = open(p, "rb").read(4096)
if d[:8] != b"ANDROID!":
    sys.exit(f"ERROR: {p} is not a valid Android boot image")
rs = struct.unpack_from("<I", d, 16)[0]
if rs < 65536:
    sys.exit(f"ERROR: {p} ramdisk is unexpectedly small ({rs} bytes); rebuild hybris-boot")
print(f">>> Verified {p} ramdisk size: {rs} bytes")
PY
    fi

    HABUILD_DEVICE="$HABUILD_DEVICE" bash "$fpd_dir/rpm/copy-hal.sh"

    local dm_ver="0.20260508.1"
    HABUILD_DEVICE="$HABUILD_DEVICE" bash "$TREE_ROOT/rpm/dhd/helpers/pack_source_droidmedia-localbuild.sh" "$dm_ver"
    mkdir -p "$TREE_ROOT/hybris/mw/droidmedia-localbuild/rpm"
    cp -f "$TREE_ROOT/rpm/dhd/helpers/droidmedia-localbuild.spec" "$TREE_ROOT/hybris/mw/droidmedia-localbuild/rpm/droidmedia.spec"
    sed -i \
        -e "s/0.0.0/${dm_ver}/" \
        -e "s/@PORT_ARCH@/${PORT_ARCH}/" \
        -e "s/@DEVICE@/${HABUILD_DEVICE}/" \
        "$TREE_ROOT/hybris/mw/droidmedia-localbuild/rpm/droidmedia.spec"
    mv -f "$TREE_ROOT/hybris/mw/droidmedia-${dm_ver}.tgz" "$TREE_ROOT/hybris/mw/droidmedia-localbuild/"
}

prepare_droid_system() {
    export PATH="$PATH:/usr/sbin:/sbin"
    local ds_dir="$TREE_ROOT/hybris/droid-system"
    local dsd_dir="$ds_dir/droid-system-device"
    local out_dir="$TREE_ROOT/out/target/product/${HABUILD_DEVICE}"
    local spec="$ds_dir/rpm/droid-system-${DEVICE}.spec"

    mkdir -p "$ds_dir/rpm" "$ds_dir/sparse/system_root"
    [[ -d "$dsd_dir/.git" ]] || git clone --depth=1 https://github.com/mer-hybris/droid-system-device.git "$dsd_dir"
    cp -f "$SCRIPT_DIR/rpm/droid-system-sm7125.inc" "$ds_dir/rpm/droid-system-sm7125.inc"
    cp -f "$SCRIPT_DIR/rpm/droid-system-${DEVICE}.spec" "$spec"

    # Stage clean /system_root/{system,vendor,odm,product,system_ext} from the built ext4 images
    # (not $out_dir/$part, which carries host build UIDs instead of Android fs_config UIDs/GIDs/caps).
    sudo rm -rf "$ds_dir/sparse/system_root"
    mkdir -p "$ds_dir/sparse/system_root"
    local tmp_ds post_rules
    tmp_ds="$(mktemp -d)"
    post_rules="$(mktemp)"
    printf '\n# rest of this file is autogenerated. do not edit\n%%post\n' >> "$spec"

    local ds_img_dir="$TREE_ROOT/out/droid-system-imgs/${HABUILD_DEVICE}"
    for part in system vendor odm product system_ext; do
        local img="$ds_img_dir/${part}.img"
        [[ -f "$img" ]] || img="$out_dir/${part}.img"
        local dst="$ds_dir/sparse/system_root/$part"
        if [[ ! -f "$img" ]]; then
            echo "WARNING: $img not found, skipping $part" >&2
            continue
        fi
        local raw_img="$img"
        local magic
        magic="$(od -An -tx4 -N4 "$img" 2>/dev/null | tr -d ' \n' || true)"
        if [[ "$magic" == "ed26ff3a" ]]; then
            raw_img="$tmp_ds/${part}.raw.img"
            simg2img "$img" "$raw_img"
        fi
        local mnt="$tmp_ds/mnt_${part}"
        mkdir -p "$mnt" "$dst"
        sudo mount -t ext4 -o loop,ro "$raw_img" "$mnt"
        # Android 11 system.img is system-as-root ($mnt/system/{apex,bin,etc,lib,lib64,...}).
        # Unwrap it so /system_root/system binds cleanly to /system and remove-unused-system.sh
        # actually strips app/, priv-app/, fonts/, framework/, media/, overlay/, tts/, *.apk.
        local src_root="$mnt"
        if [[ "$part" == "system" && -d "$mnt/system/bin" ]]; then
            src_root="$mnt/system"
        fi
        local rc=0
        (
            set -euo pipefail
            sudo rsync -a --exclude="lost+found" "$src_root/" "$dst/"
            # Strip unused Android APKs, fonts, frameworks, media, and iptables using official droid-system-device helper.
            if [[ -f "$dsd_dir/helpers/remove-unused-system.sh" ]]; then
                sudo env TREE_SPARSE="$dst" bash "$dsd_dir/helpers/remove-unused-system.sh"
            fi
            if [[ -f "$dsd_dir/helpers/general-patches.sh" ]]; then
                sudo env TREE_SPARSE="$dst" bash "$dsd_dir/helpers/general-patches.sh" >/dev/null || true
            fi
            # Record real Android UID/GID ownership, setuid/setgid modes, and Linux caps from the mounted image into %post.
            (cd "$src_root" && sudo find . -mindepth 1 \( -uid +0 -o -gid +0 \) \( -type f -o -type d -o -type s \) \
                -printf "[ -e /system_root/$part/%P ] && chown %U:%G /system_root/$part/%P ||:\n" 2>/dev/null) \
                | LC_ALL=C sort >> "$post_rules"
            (cd "$src_root" && sudo find . -mindepth 1 -type f -perm /6000 \
                -printf "[ -e /system_root/$part/%P ] && chmod %m /system_root/$part/%P ||:\n" 2>/dev/null) \
                | LC_ALL=C sort >> "$post_rules"
            if command -v getcap >/dev/null 2>&1; then
                (cd "$src_root" && sudo getcap -r . 2>/dev/null || true) \
                    | awk -v p="$part" 'NF >= 2 { path=$1; sub(/^\.\//, "", path); cap=$2; if (cap == "=") cap=$3; if (path != "" && cap != "") print "[ -e /system_root/" p "/" path " ] && setcap " cap " /system_root/" p "/" path " ||:" }' \
                    | LC_ALL=C sort >> "$post_rules"
            fi
            # Make staged tree readable by non-root rpmbuild inside sfossdk while keeping go mode bits intact.
            sudo chown -R "$(id -u):$(id -g)" "$dst"
            sudo chmod -R u+rwX "$dst"
        ) || rc=$?
        sudo umount "$mnt" || true
        [[ "$raw_img" != "$img" ]] && rm -f "$raw_img"
        if [[ "$rc" -ne 0 ]]; then
            rm -rf "$tmp_ds" "$post_rules"
            exit "$rc"
        fi
    done
    rm -rf "$tmp_ds"
    if [[ -s "$post_rules" ]]; then
        cat "$post_rules" >> "$spec"
    fi
    rm -f "$post_rules"

    # Ensure Qualcomm firmware mountpoint dirs exist under /system_root/vendor.
    mkdir -p "$ds_dir/sparse/system_root/vendor/dsp" \
             "$ds_dir/sparse/system_root/vendor/bt_firmware" \
             "$ds_dir/sparse/system_root/vendor/firmware_mnt"
    # Ensure /system_root/vendor/odm points to /odm (separate odm partition bind-mounted at /odm).
    if [[ -d "$ds_dir/sparse/system_root/odm" ]]; then
        rm -rf "$ds_dir/sparse/system_root/vendor/odm"
        ln -sf /odm "$ds_dir/sparse/system_root/vendor/odm"
    fi

    # Symlink required ART/VNDK libraries into /odm/lib{,64} (matching SailfishOS-miatoll's
    # 0001-Add-required-odm-libraries.patch) so vendor daemons like qseecomd resolve
    # libandroidicu.so (needed by libxml2.so) and audio/power libs in the default namespace.
    local libdir apex_art_lib apex_vndk_lib libname
    for libdir in lib lib64; do
        mkdir -p "$ds_dir/sparse/system_root/odm/$libdir"
        for libname in libandroidicu.so libicui18n.so libicuuc.so libnativehelper.so; do
            apex_art_lib="/apex/com.android.art/$libdir/$libname"
            [[ -e "$ds_dir/sparse/system_root/odm/$libdir/$libname" || -L "$ds_dir/sparse/system_root/odm/$libdir/$libname" ]] \
                || ln -sf "$apex_art_lib" "$ds_dir/sparse/system_root/odm/$libdir/$libname"
        done
        for libname in android.hardware.power-V1-ndk_platform.so libaudioroute.so libbase.so libcutils.so libtinyalsa.so; do
            apex_vndk_lib="/apex/com.android.vndk.v30/$libdir/$libname"
            [[ -e "$ds_dir/sparse/system_root/odm/$libdir/$libname" || -L "$ds_dir/sparse/system_root/odm/$libdir/$libname" ]] \
                || ln -sf "$apex_vndk_lib" "$ds_dir/sparse/system_root/odm/$libdir/$libname"
        done
    done

    # Allow madvise in dspservice seccomp policy (required by jemalloc under MALLOC_SVELTE).
    local dsp_pol="$ds_dir/sparse/system_root/vendor/etc/seccomp_policy/vendor.qti.hardware.dsp.policy"
    if [[ -f "$dsp_pol" ]] && ! grep -q '^madvise:' "$dsp_pol"; then
        echo 'madvise: 1' >> "$dsp_pol"
    fi

    # Populate /etc/selinux/minimum/ from the device's own precompiled Android 11
    # SELinux policy (version 30) and contexts so systemd loads policy.30 in permissive
    # mode and Android servicemanager/vndservicemanager pass selinux_status_open(true).
    local sr="$ds_dir/sparse/system_root"
    if [[ -f "$sr/odm/etc/selinux/precompiled_sepolicy" ]]; then
        local se_out="$ds_dir/sparse/etc/selinux/minimum"
        rm -rf "$se_out"
        mkdir -p "$se_out/policy" "$se_out/contexts/files"
        cp -f "$sr/odm/etc/selinux/precompiled_sepolicy" "$se_out/policy/policy.30"
        cat > "$se_out/contexts/dbus_contexts" <<'EOF'
<!DOCTYPE busconfig PUBLIC "-//freedesktop//DTD D-BUS Bus Configuration 1.0//EN" "http://www.freedesktop.org/standards/dbus/1.0/busconfig.dtd">
<busconfig>
<selinux>
</selinux>
</busconfig>
EOF
        cp -f "$sr/system/etc/selinux/plat_file_contexts" "$se_out/contexts/files/plat_file_contexts"
        cp -f "$sr/vendor/etc/selinux/vendor_file_contexts" "$se_out/contexts/files/vendor_file_contexts"
        cat "$sr/system/etc/selinux/plat_file_contexts" \
            "$sr/system_ext/etc/selinux/system_ext_file_contexts" \
            "$sr/product/etc/selinux/product_file_contexts" \
            "$sr/vendor/etc/selinux/vendor_file_contexts" > "$se_out/contexts/files/file_contexts"
        cp -f "$sr/system/etc/selinux/plat_property_contexts" "$se_out/contexts/files/plat_property_contexts"
        cp -f "$sr/vendor/etc/selinux/vendor_property_contexts" "$se_out/contexts/files/vendor_property_contexts"
        cat "$sr/system/etc/selinux/plat_service_contexts" \
            "$sr/system_ext/etc/selinux/system_ext_service_contexts" \
            "$sr/product/etc/selinux/product_service_contexts" \
            "$sr/vendor/etc/selinux/vendor_service_contexts" > "$se_out/contexts/files/service_contexts"
        cp -f "$sr/vendor/etc/selinux/vndservice_contexts" "$se_out/contexts/files/vndservice_contexts"
        cp -f "$sr/vendor/etc/selinux/vendor_seapp_contexts" "$se_out/contexts/files/vendor_seapp_contexts"
    fi
    [[ -d "$ds_dir/.git" ]] || git -C "$ds_dir" init -q
}

stage_sdk() {
    local sdk_chroot="$PLATFORM_SDK_ROOT/sdks/sfossdk/sdk-chroot"
    if [[ ! -x "$sdk_chroot" ]]; then
        echo "ERROR: Sailfish Platform SDK not found at $sdk_chroot" >&2
        exit 1
    fi

    mkdir -p "$TREE_ROOT/rpm" "$TREE_ROOT/hybris/droid-configs/rpm" "$TREE_ROOT/hybris/droid-hal-version-${DEVICE}/rpm"
    [[ -d "$TREE_ROOT/rpm/dhd/.git" ]] || git clone --depth=1 https://github.com/mer-hybris/droid-hal-device.git "$TREE_ROOT/rpm/dhd"
    [[ -d "$TREE_ROOT/hybris/droid-configs/droid-configs-device/.git" ]] || git clone --depth=1 https://github.com/mer-hybris/droid-hal-configs.git "$TREE_ROOT/hybris/droid-configs/droid-configs-device"
    [[ -d "$TREE_ROOT/hybris/droid-hal-version-${DEVICE}/droid-hal-version/.git" ]] || git clone --depth=1 https://github.com/mer-hybris/droid-hal-version.git "$TREE_ROOT/hybris/droid-hal-version-${DEVICE}/droid-hal-version"

    # With OVERRIDE_TARGET_FLATTEN_APEX=true on Android 11, bionic lives under system/apex/com.android.runtime
    # (no .release suffix). Teach droid-hal-device.inc to check that path before falling back to system/lib/bionic.
    local dhd_inc="$TREE_ROOT/rpm/dhd/droid-hal-device.inc"
    if [[ -f "$dhd_inc" ]]; then
        python3 - "$dhd_inc" <<'PY'
import sys
p = sys.argv[1]
txt = open(p, "r", encoding="utf-8").read()
needle = '    if [ ! -f "$art_path/$apex_path/lib/bionic/libc.so" ]; then\n        art_path=%{android_root}/out/target/product/%{device}\n        apex_path=system/\n    fi\n'
insert = (
    '    if [ ! -f "$art_path/$apex_path/lib/bionic/libc.so" ]; then\n'
    '        art_path=%{android_root}/out/target/product/%{device}/system\n'
    '        apex_path=apex/com.android.runtime\n'
    '    fi\n'
)
if needle in txt and 'art_path=%{android_root}/out/target/product/%{device}/system\n        apex_path=apex/com.android.runtime\n' not in txt:
    open(p, "w", encoding="utf-8").write(txt.replace(needle, insert + needle, 1))
PY
    fi

    cp -f "$SCRIPT_DIR/rpm/droid-hal-sm7125.inc" "$TREE_ROOT/rpm/droid-hal-sm7125.inc"
    cp -f "$SCRIPT_DIR/rpm/droid-hal-${HABUILD_DEVICE}.spec" "$TREE_ROOT/rpm/droid-hal-${HABUILD_DEVICE}.spec"
    cp -f "$SCRIPT_DIR/rpm/droid-config-sm7125.inc" "$TREE_ROOT/hybris/droid-configs/rpm/droid-config-sm7125.inc"
    cp -f "$SCRIPT_DIR/rpm/droid-config-${DEVICE}.spec" "$TREE_ROOT/hybris/droid-configs/rpm/droid-config-${DEVICE}.spec"
    rm -rf "$TREE_ROOT/hybris/droid-configs/patterns" "$TREE_ROOT/hybris/droid-configs/sparse"
    cp -a "$SCRIPT_DIR/patterns" "$TREE_ROOT/hybris/droid-configs/patterns"
    cp -a "$SCRIPT_DIR/sparse" "$TREE_ROOT/hybris/droid-configs/sparse"
    local has_udfps=0
    local ov
    for ov in ${DEVICE_OVERLAYS:-}; do
        [[ "$ov" == "udfps" ]] && has_udfps=1
        if [[ -d "$SCRIPT_DIR/device-overlays/${ov}/sparse" ]]; then
            cp -a "$SCRIPT_DIR/device-overlays/${ov}/sparse/." "$TREE_ROOT/hybris/droid-configs/sparse/"
        fi
    done
    if [[ -d "$SCRIPT_DIR/device-overlays/${HABUILD_DEVICE}/sparse" ]]; then
        cp -a "$SCRIPT_DIR/device-overlays/${HABUILD_DEVICE}/sparse/." "$TREE_ROOT/hybris/droid-configs/sparse/"
    fi
    cp -f "$SCRIPT_DIR/rpm/droid-hal-version-sm7125.inc" "$TREE_ROOT/hybris/droid-hal-version-${DEVICE}/rpm/droid-hal-version-sm7125.inc"
    cp -f "$SCRIPT_DIR/rpm/droid-hal-version-${DEVICE}.spec" "$TREE_ROOT/hybris/droid-hal-version-${DEVICE}/rpm/droid-hal-version-${DEVICE}.spec"

    prepare_droid_system

    for r in "$TREE_ROOT/rpm" "$TREE_ROOT/hybris/droid-configs" "$TREE_ROOT/hybris/droid-hal-version-${DEVICE}"; do
        [[ -d "$r/.git" ]] || git -C "$r" init -q
    done

    "$sdk_chroot" bash -lc "
        set -euo pipefail
        export ANDROID_ROOT='/parentroot${TREE_ROOT}'
        source \"\$ANDROID_ROOT/droid-config-realme-sm7125-common/hadk.env-${HABUILD_DEVICE}\"
        cd \"\$ANDROID_ROOT\"
        if [ ! -e /srv/mer/targets/\${VENDOR}-\${DEVICE}-\${PORT_ARCH}/usr/bin/python ] && [ -e /srv/mer/targets/\${VENDOR}-\${DEVICE}-\${PORT_ARCH}/usr/bin/python3 ]; then
            sudo ln -sf python3 /srv/mer/targets/\${VENDOR}-\${DEVICE}-\${PORT_ARCH}/usr/bin/python
        fi
        LOCAL_REPO=\"\$ANDROID_ROOT/droid-local-repo/\$DEVICE\"
        # dhd expects \$LOCAL_REPO as a plaindir repo (no repodata/), otherwise zypper --plus-repo
        # sees unsigned repodata/repomd.xml and fails signature verification.
        rm -rf \"\$LOCAL_REPO/repodata\"
        bash rpm/dhd/helpers/build_packages.sh --droid-hal
        bash rpm/dhd/helpers/build_packages.sh --build=hybris/droid-system --spec=rpm/droid-system-\${DEVICE}.spec --no-auto-version
        bash rpm/dhd/helpers/build_packages.sh --build=hybris/mw/droidmedia-localbuild --no-auto-version --do-not-install
        bash rpm/dhd/helpers/build_packages.sh --build=hybris/mw/sailfish-fpd-community --spec=rpm/droid-biometry-fp.spec --do-not-install
        bash rpm/dhd/helpers/build_packages.sh --build=hybris/mw/sailfish-fpd-community --spec=rpm/droid-fake-crypt.spec --do-not-install
        sb2 -t \"\${VENDOR}-\${DEVICE}-\${PORT_ARCH}\" -m sdk-install -R zypper --no-gpg-checks --non-interactive --plus-repo \"\$LOCAL_REPO\" install --allow-unsigned-rpm --force-resolution droid-biometry-fp || true
        bash rpm/dhd/helpers/build_packages.sh --build=hybris/mw/sailfish-fpd-community --spec=rpm/sailfish-fpd-community.spec --no-auto-version || true
        if [ "${has_udfps}" = "1" ]; then
            PLUGIN_SRC=\"\$ANDROID_ROOT/droid-config-realme-sm7125-common/device-overlays/udfps/qml-plugin\"
            if [ -f \"\$PLUGIN_SRC/sm7125udfps.pro\" ]; then
                sb2 -t \"\${VENDOR}-\${DEVICE}-\${PORT_ARCH}\" -m sdk-install -R zypper --no-gpg-checks --non-interactive install qt5-qtdeclarative-devel || true
                PLUGIN_BUILD=\"\$HOME/sm7125udfps-build\"
                rm -rf \"\$PLUGIN_BUILD\" && mkdir -p \"\$PLUGIN_BUILD\"
                sb2 -t \"\${VENDOR}-\${DEVICE}-\${PORT_ARCH}\" bash -c \"cd '\$PLUGIN_BUILD' && (qmake-qt5 '\$PLUGIN_SRC/sm7125udfps.pro' 2>/dev/null || qmake '\$PLUGIN_SRC/sm7125udfps.pro') && make -j\\\$(nproc)\"
                mkdir -p \"\$ANDROID_ROOT/hybris/droid-configs/sparse/usr/lib64/qt5/qml/Sm7125/Udfps\"
                cp -f \"\$PLUGIN_BUILD/libsm7125udfps.so\" \"\$ANDROID_ROOT/hybris/droid-configs/sparse/usr/lib64/qt5/qml/Sm7125/Udfps/\"
            fi
        fi
        bash rpm/dhd/helpers/build_packages.sh --configs
        yes a | bash rpm/dhd/helpers/build_packages.sh --mw || true
        sb2 -t \"\${VENDOR}-\${DEVICE}-\${PORT_ARCH}\" -m sdk-install -R zypper --no-gpg-checks --non-interactive --plus-repo \"\$LOCAL_REPO\" install --allow-unsigned-rpm --force-resolution \
            droid-system-\${DEVICE} \
            droidmedia gstreamer1.0-droid droidmedia-flashlight jolla-settings-system-flashlight \
            droid-biometry-fp droid-fake-crypt sailfish-fpd-community sailfish-devicelock-fpd \
            droid-hal-\${DEVICE} droid-hal-\${DEVICE}-kernel droid-hal-\${DEVICE}-kernel-modules droid-hal-\${DEVICE}-img-boot droid-hal-\${DEVICE}-img-recovery \
            droid-config-\${DEVICE} droid-config-\${DEVICE}-sailfish droid-config-\${DEVICE}-preinit-plugin droid-config-\${DEVICE}-pulseaudio-settings \
            mce-plugin-libhybris pulseaudio-modules-droid qt5-qpa-hwcomposer-plugin \
            ngfd-plugin-native-vibrator hybris-libsensorfw-qt5-binder qtscenegraph-adaptation || true
        bash rpm/dhd/helpers/build_packages.sh --version
        bash rpm/dhd/helpers/build_packages.sh --mic
    "
}

stage_package() {
    local out_dir="$TREE_ROOT/out/target/product/${HABUILD_DEVICE}"
    local rootfs_tar
    rootfs_tar="$(ls -1t "$TREE_ROOT"/SailfishOS*-"${DEVICE}"*/sfe-"${DEVICE}"-*.tar.bz2 2>/dev/null | head -n1 || true)"
    if [[ -z "$rootfs_tar" ]]; then
        echo "ERROR: No Sailfish OS rootfs tarball found under $TREE_ROOT/SailfishOS*-${DEVICE}*/" >&2
        exit 1
    fi
    local stamp out_zip stage
    stamp="$(date +%Y%m%d)"
    out_zip="$out_dir/SailfishOS-${RELEASE}-Hybris18.1-${HABUILD_DEVICE}-${stamp}-recovery.zip"
    stage="$TREE_ROOT/.sfos_pkg_stage_${HABUILD_DEVICE}"
    rm -rf "$stage"
    mkdir -p "$stage/META-INF/com/google/android" "$stage/images"

    cp -f "$out_dir/hybris-boot.img" "$stage/images/boot.img"
    cp -f "$out_dir/dtbo.img" "$stage/images/dtbo.img"
    cp -f "$rootfs_tar" "$stage/sailfishos-rootfs.tar.bz2"

    local rootfs_bytes min_kb
    rootfs_bytes="$(stat -c%s "$stage/sailfishos-rootfs.tar.bz2" 2>/dev/null || stat -f%z "$stage/sailfishos-rootfs.tar.bz2")"
    min_kb=$(( rootfs_bytes / 1024 + 262144 ))

    cat > "$stage/META-INF/com/google/android/updater-script" <<'EOF'
# Sailfish OS Recovery Installer
EOF

    sed \
        -e "s|__RELEASE__|${RELEASE}|g" \
        -e "s|__DEVICE__|${HABUILD_DEVICE}|g" \
        -e "s|__MIN_KB__|${min_kb}|g" \
        "$SCRIPT_DIR/templates/update-binary.sh.tmpl" \
        > "$stage/META-INF/com/google/android/update-binary"
    chmod 0755 "$stage/META-INF/com/google/android/update-binary"

    sed \
        -e "s|__RELEASE__|${RELEASE}|g" \
        -e "s|__DEVICE__|${HABUILD_DEVICE}|g" \
        "$SCRIPT_DIR/templates/FLASH_INSTRUCTIONS_RECOVERY.txt.tmpl" \
        > "$stage/FLASH_INSTRUCTIONS.txt"

    (cd "$stage" && zip -r -1 "$out_zip" META-INF images sailfishos-rootfs.tar.bz2 FLASH_INSTRUCTIONS.txt)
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
