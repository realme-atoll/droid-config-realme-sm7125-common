# Shared shell helpers for droid-config-realme-sm7125-common/build.sh.
# Sourced by build.sh after SCRIPT_DIR, TREE_ROOT, PLATFORM_SDK_ROOT,
# BUILD_VARIANT, REFRESH_SDK, and hadk.env-<CODENAME> are loaded.

_SYNCED_HELPER_REPOS=""

sync_helper_repo() {
    local dir="$1" url="$2"
    case " $_SYNCED_HELPER_REPOS " in
        *" $dir "*) return 0 ;;
    esac
    if [[ ! -d "$dir/.git" ]]; then
        echo ">>> Cloning $url -> $dir"
        git clone --depth=1 "$url" "$dir"
    elif [[ "${SFOS_OFFLINE:-0}" != "1" ]]; then
        echo ">>> Updating $dir from $url"
        local remote="origin"
        git -C "$dir" remote get-url origin >/dev/null 2>&1 || remote="$url"
        if git -C "$dir" fetch --depth=1 "$remote"; then
            git -C "$dir" reset --hard FETCH_HEAD
            git -C "$dir" clean -fd
        else
            echo "WARNING: failed to fetch $url; keeping existing checkout in $dir" >&2
        fi
    fi
    _SYNCED_HELPER_REPOS="${_SYNCED_HELPER_REPOS} $dir"
}

compute_pass1_stamp() {
    local r p
    {
        printf 'variant=%s\n' "$BUILD_VARIANT"
        printf 'target=%s\n' "$HABUILD_TARGET"
        for r in \
            "bionic" "build/make" "build/soong" \
            "frameworks/av" "frameworks/base" "frameworks/native" "system/core" \
            "device/realme/${HABUILD_DEVICE}" "device/realme/sm7125-common" \
            "vendor/realme/${HABUILD_DEVICE}" "vendor/realme/sm7125-common" \
            "kernel/realme/sm7125"; do
            printf 'repo:%s=%s\n' "$r" "$(git -C "$TREE_ROOT/$r" rev-parse HEAD 2>/dev/null || echo missing)"
        done
        for p in "$@"; do
            if [[ -f "$p" ]]; then
                sha256sum "$p" | awk -v n="$(basename "$p")" '{print "patch:" n "=" $1}'
            fi
        done
    } | sha256sum | awk '{print $1}'
}

prepare_recovery_filesystems() {
    local release="$2" files="$1/sailfish" images="$1/images"
    local image tool info blocks
    local PATH="$PATH:/usr/sbin:/sbin"
    local -x LC_ALL=C
    for tool in mke2fs debugfs dumpe2fs tune2fs e2fsck; do
        command -v "$tool" >/dev/null || { echo "Missing $tool (install e2fsprogs)" >&2; return 1; }
    done

    # OrangeFox checks for 50 MiB of used blocks on system. Keep a matching
    # boot/DTBO recovery pair there, independent of the rootfs on userdata.
    mkdir "$files"
    ln "$images/boot.img" "$images/dtbo.img" "$files/"
    printf 'Sailfish OS %s for %s\n' "$release" "$HABUILD_DEVICE" > "$files/sailfish-release"
    image="$images/system.img"
    # Leave room for the largest supported pair (64 + 24 MiB) in 96 MiB.
    mke2fs -q -F -t ext4 -b 4096 -m 0 -N 128 -J size=4 -L sailfish -d "$files" "$image" 24576
    # Reserve the full 64 MiB boot slot. Unwritten extents count as used
    # without changing the file length or the original boot image bytes.
    debugfs -w -R 'fallocate /boot.img 0 16383' "$image" >/dev/null
    blocks="$(debugfs -R 'stat /boot.img' "$image" 2>/dev/null | awk '/Blockcount:/ {print $NF}')"
    [[ ${blocks:-0} -ge 131072 ]] || { echo "Failed to reserve Sailfish boot slot" >&2; return 1; }
    mke2fs -q -F -t ext4 -b 4096 -L dummy "$images/dummy-ext4.img" 4096
    for image in "$images/system.img" "$images/dummy-ext4.img"; do
        info="$(dumpe2fs -h "$image" 2>/dev/null)"
        if [[ "$info" == *orphan_file* ]]; then
            tune2fs -O '^orphan_file' "$image" >/dev/null
        fi
        e2fsck -fn "$image" >/dev/null
    done
}

resolve_latest_sailfish_release() {
    if [[ -n "${SFOS_RELEASE:-}" ]]; then
        export RELEASE="$SFOS_RELEASE"
        echo ">>> Using pinned Sailfish OS release (SFOS_RELEASE): $RELEASE"
        return 0
    fi
    if [[ "${SFOS_OFFLINE:-0}" == "1" ]]; then
        export RELEASE
        echo ">>> Using Sailfish OS release (SFOS_OFFLINE=1): $RELEASE"
        return 0
    fi
    local latest=""
    latest="$(python3 "$SCRIPT_DIR/scripts/resolve_release.py" "$PORT_ARCH" 2>/dev/null || true)"
    if [[ -n "$latest" ]]; then
        if [[ "$latest" != "$RELEASE" ]]; then
            echo ">>> Upgrading Sailfish OS release: $RELEASE -> $latest"
        else
            echo ">>> Latest Sailfish OS release: $latest"
        fi
        export RELEASE="$latest"
    else
        echo "WARNING: Could not query latest Sailfish OS release; keeping $RELEASE." >&2
    fi
}

check_system_images() {
    local part
    for part in system vendor odm product system_ext; do
        if [[ ! -s "$1/$part.img" ]]; then
            echo "Missing or empty Pass 1 image: $1/$part.img" >&2
            return 1
        fi
    done
}

# A partial clean can leave a valid HAL marker but remove the libraries
# that the SDK repacks. Match the upstream media helper's ABI selection.
check_sdk_inputs() {
    local out="$TREE_ROOT/out"
    local system="$out/target/product/$HABUILD_DEVICE/system"
    local marker="$out/.hal_done_sailfish_$HABUILD_DEVICE"
    local lib=lib file
    [[ -f "$marker" ]] && grep -Fxq "variant=$BUILD_VARIANT" "$marker" || return 1
    check_system_images "$out/droid-system-imgs/$HABUILD_DEVICE" || return 1
    if [[ -f "$system/lib64/libdroidmedia.so" ]]; then
        lib=lib64
    fi
    for file in "$lib/libdroidmedia.so" "$lib/libminisf.so" bin/minimediaservice bin/minisfservice; do
        if [[ ! -s "$system/$file" ]]; then
            echo "Missing or empty HAL output: $system/$file" >&2
            return 1
        fi
    done
}

# Keep the HADK package paths relative to ANDROID_ROOT. The checkout holds
# multiple models, but the generated config tree belongs to one target.
stage_hadk_sources() {
    local config=hybris/droid-configs
    local system=hybris/droid-system
    local version="hybris/droid-hal-version-$DEVICE"
    local src="$SCRIPT_DIR/$config"
    local dst="$TREE_ROOT/$config"
    local ov

    mkdir -p "$TREE_ROOT/rpm" "$dst/rpm" "$TREE_ROOT/$version/rpm" "$TREE_ROOT/$system/rpm"
    cp -f "$SCRIPT_DIR/rpm/droid-hal-sm7125.inc" \
          "$SCRIPT_DIR/rpm/droid-hal-$HABUILD_DEVICE.spec" "$TREE_ROOT/rpm/"
    cp -f "$src/rpm/droid-config-sm7125.inc" \
          "$src/rpm/droid-config-$DEVICE.spec" "$dst/rpm/"
    cp -f "$SCRIPT_DIR/$version/rpm/droid-hal-version-$DEVICE.spec" "$TREE_ROOT/$version/rpm/"
    cp -f "$SCRIPT_DIR/$system/rpm/droid-system-sm7125.inc" \
          "$SCRIPT_DIR/$system/rpm/droid-system-$DEVICE.spec" "$TREE_ROOT/$system/rpm/"

    # Replace generated inputs without touching the upstream helper checkout.
    rm -rf "$dst/patterns" "$dst/sparse"
    mkdir -p "$dst/patterns"
    cp -f "$src/patterns/patterns-sailfish-device-adaptation-$DEVICE.inc" \
          "$src/patterns/patterns-sailfish-device-adaptation-sm7125.inc" \
          "$src/patterns/patterns-sailfish-device-configuration-sm7125.inc" "$dst/patterns/"
    cp -a "$src/sparse" "$dst/sparse"
    for ov in ${DEVICE_OVERLAYS:-} "$HABUILD_DEVICE"; do
        cp -a "$src/device-overlays/$ov/sparse/." "$dst/sparse/"
    done
}

# Called from the Android root. The SDK work directories are shared by
# all models, while each completed HAL has its own product outputs.
prepare_sdk_middleware() {
    local mw="$TREE_ROOT/hybris/mw"
    local fpd="$mw/sailfish-fpd-community"
    local archive="droid-biometry-fp-0.0.0"
    local saved="$TREE_ROOT/out/.${archive}-$HABUILD_DEVICE.tgz"
    local media="$mw/droidmedia-localbuild"
    local dm_ver="0.20260508.1"
    local helpers="$TREE_ROOT/rpm/dhd/helpers"

    mkdir -p "$media/rpm"
    sync_helper_repo "$fpd" "https://github.com/sailfishos-open/sailfish-fpd-community.git"
    # copy-hal moves its inputs, so use the per-device copy saved by stage_hal.
    if [[ ! -s "$saved" ]]; then
        bash "$fpd/rpm/copy-hal.sh"
        cp -f "$fpd/$archive.tgz" "$saved"
    else
        cp -f "$saved" "$fpd/$archive.tgz"
    fi

    # The upstream packer copies its inputs. Repack for this model on
    # every SDK run, including --sdk-only after another model's HAL build.
    bash -e "$helpers/pack_source_droidmedia-localbuild.sh" "$dm_ver"
    sed -e "s/^Version:.*$/Version: $dm_ver/" \
        -e "s/@PORT_ARCH@/$PORT_ARCH/g" \
        -e "s/@DEVICE@/$HABUILD_DEVICE/g" \
        "$helpers/droidmedia-localbuild.spec" > "$media/rpm/droidmedia.spec"
    mv -f "$mw/droidmedia-$dm_ver.tgz" "$media/"
}

prepare_droid_system() {
    export PATH="$TREE_ROOT/out/host/linux-x86/bin:$PATH:/usr/sbin:/sbin"
    local ds_dir="$TREE_ROOT/hybris/droid-system"
    local dsd_dir="$ds_dir/droid-system-device"
    local spec="$ds_dir/rpm/droid-system-${DEVICE}.spec"

    sync_helper_repo "$dsd_dir" "https://github.com/mer-hybris/droid-system-device.git"

    # Stage clean /system_root/{system,vendor,odm,product,system_ext} from the built ext4 images
    # (not $out_dir/$part, which carries host build UIDs instead of Android fs_config UIDs/GIDs/caps).
    sudo rm -rf "$ds_dir/sparse/system_root"
    mkdir -p "$ds_dir/sparse/system_root"
    local tmp_ds post_rules
    tmp_ds="$(mktemp -d)"
    post_rules="$(mktemp)"
    trap 'rm -f "$post_rules"; if ! grep -q " $tmp_ds/" /proc/mounts 2>/dev/null; then rm -rf "$tmp_ds"; fi' EXIT
    printf '\n# rest of this file is autogenerated. do not edit\n%%post\n' >> "$spec"

    local ds_img_dir="$TREE_ROOT/out/droid-system-imgs/${HABUILD_DEVICE}"
    for part in system vendor odm product system_ext; do
        local img="$ds_img_dir/${part}.img"
        local dst="$ds_dir/sparse/system_root/$part"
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
        (
            # An "||" on the subshell would disable errexit throughout it.
            trap 'sudo umount "$mnt" || exit 1' EXIT
            sudo rsync -a --exclude="lost+found" "$src_root/" "$dst/"
            if [[ -f "$dsd_dir/helpers/remove-unused-system.sh" ]]; then
                sudo env TREE_SPARSE="$dst" bash "$dsd_dir/helpers/remove-unused-system.sh"
            fi
            if [[ -f "$dsd_dir/helpers/general-patches.sh" ]]; then
                sudo env TREE_SPARSE="$dst" bash "$dsd_dir/helpers/general-patches.sh" >/dev/null || true
            fi
            # Record real Android UID/GID ownership, setuid/setgid modes, and Linux caps from the mounted image into %post.
            (cd "$src_root" && sudo find . -mindepth 1 \( -uid +0 -o -gid +0 \) \( -type f -o -type d -o -type s \) \
                -printf "[ -e '/system_root/$part/%P' ] && chown %U:%G '/system_root/$part/%P' ||:\n" 2>/dev/null) \
                | LC_ALL=C sort >> "$post_rules"
            (cd "$src_root" && sudo find . -mindepth 1 -type f -perm /6000 \
                -printf "[ -e '/system_root/$part/%P' ] && chmod %m '/system_root/$part/%P' ||:\n" 2>/dev/null) \
                | LC_ALL=C sort >> "$post_rules"
            if command -v getcap >/dev/null 2>&1; then
                (cd "$src_root" && sudo getcap -r . 2>/dev/null || true) \
                    | awk -v p="$part" 'NF >= 2 { path=$1; sub(/^\.\//, "", path); cap=$2; if (cap == "=") cap=$3; if (path != "" && cap != "") print "[ -e \x27/system_root/" p "/" path "\x27 ] && setcap " cap " \x27/system_root/" p "/" path "\x27 ||:" }' \
                    | LC_ALL=C sort >> "$post_rules"
            fi
            # Make staged tree readable by non-root rpmbuild inside sfossdk while keeping go mode bits intact.
            sudo chown -R "$(id -u):$(id -g)" "$dst"
            sudo chmod -R u+rwX "$dst"
        )
        [[ "$raw_img" == "$img" ]] || rm -f "$raw_img"
    done
    rm -rf "$tmp_ds"
    if [[ -s "$post_rules" ]]; then
        cat "$post_rules" >> "$spec"
    fi
    rm -f "$post_rules"
    trap - EXIT

    mkdir -p "$ds_dir/sparse/system_root/vendor/dsp" \
             "$ds_dir/sparse/system_root/vendor/bt_firmware" \
             "$ds_dir/sparse/system_root/vendor/firmware_mnt"
    if [[ -d "$ds_dir/sparse/system_root/odm" ]]; then
        rm -rf "$ds_dir/sparse/system_root/vendor/odm"
        ln -sf /odm "$ds_dir/sparse/system_root/vendor/odm"
    fi

    # Symlink required ART/VNDK libraries into /odm/lib{,64} (matching SailfishOS-miatoll's
    # 0001-Add-required-odm-libraries.patch) so vendor daemons resolve default-namespace libs.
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

    # Populate /etc/selinux/minimum/ from the device's precompiled Android 11 SELinux policy.
    local sr="$ds_dir/sparse/system_root"
    local se_out="$ds_dir/sparse/etc/selinux/minimum"
    # Never reuse another model's generated policy when this image lacks one.
    rm -rf "$se_out"
    if [[ -f "$sr/odm/etc/selinux/precompiled_sepolicy" ]]; then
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

download_sdk_archive() {
    local url="$1" dest="$2" tmp="$2.part"
    # Only completed transfers may be reused by the next SDK run.
    if ! curl -fSL --retry 3 --connect-timeout 20 -o "$tmp" "$url" || [[ ! -s "$tmp" ]]; then
        rm -f "$tmp"
        echo "Failed to download Sailfish SDK archive: $url" >&2
        return 1
    fi
    mv -f "$tmp" "$dest"
}

ensure_platform_sdk() {
    local sdk_chroot="$PLATFORM_SDK_ROOT/sdks/sfossdk/sdk-chroot"
    local dl_dir="$TREE_ROOT/.sfos-sdk-downloads"
    local chroot_url="https://releases.sailfishos.org/sdk/installers/latest/Jolla-latest-SailfishOS_Platform_SDK_Chroot-i486.tar.bz2"
    local chroot_stamp="$PLATFORM_SDK_ROOT/.sfos_chroot_lastmod"
    local tooling_name="SailfishOS-${RELEASE}"
    local target_name="${VENDOR}-${DEVICE}-${PORT_ARCH}"
    local tooling_url="https://releases.sailfishos.org/sdk/targets/Sailfish_OS-${RELEASE}-Sailfish_SDK_Tooling-i486.tar.7z"
    local target_url="https://releases.sailfishos.org/sdk/targets/Sailfish_OS-${RELEASE}-Sailfish_SDK_Target-${PORT_ARCH}.tar.7z"

    local remote_lastmod=""
    if [[ "${SFOS_OFFLINE:-0}" != "1" ]]; then
        remote_lastmod="$(curl -fsI "$chroot_url" 2>/dev/null | awk 'tolower($1)=="last-modified:"{sub(/^[^:]*:[[:space:]]*/,""); sub(/\r$/,""); print; exit}' || true)"
    fi

    local refresh_chroot="$REFRESH_SDK"
    if [[ "$refresh_chroot" -eq 0 && -x "$sdk_chroot" && -n "$remote_lastmod" ]]; then
        if [[ -f "$chroot_stamp" ]]; then
            local local_lastmod
            local_lastmod="$(cat "$chroot_stamp" 2>/dev/null || true)"
            if [[ -n "$local_lastmod" && "$local_lastmod" != "$remote_lastmod" ]]; then
                echo ">>> Newer Sailfish Platform SDK chroot detected ($remote_lastmod); refreshing..."
                refresh_chroot=1
            fi
        else
            printf '%s\n' "$remote_lastmod" | sudo tee "$chroot_stamp" >/dev/null || true
        fi
    fi

    if [[ "$refresh_chroot" -eq 1 || ! -x "$sdk_chroot" ]]; then
        echo ">>> Installing Sailfish Platform SDK at $sdk_chroot..."
        mkdir -p "$dl_dir"
        local chroot_tar="$dl_dir/$(basename "$chroot_url")"
        [[ -s "$chroot_tar" ]] || download_sdk_archive "$chroot_url" "$chroot_tar"
        # Keep the installed SDK usable if downloading or unpacking fails.
        local sdks="$PLATFORM_SDK_ROOT/sdks" staged
        sudo mkdir -p "$sdks" "$PLATFORM_SDK_ROOT/targets" "$PLATFORM_SDK_ROOT/toolings"
        staged="$(sudo mktemp -d "$sdks/.sfossdk.XXXXXX")"
        if ! sudo tar --numeric-owner -p -xjf "$chroot_tar" -C "$staged" ||
           ! sudo test -x "$staged/sdk-chroot"; then
            sudo rm -rf "$staged"
            rm -f "$chroot_tar"
            echo "Failed to unpack Sailfish SDK chroot: $chroot_url" >&2
            return 1
        fi
        sudo chmod 0755 "$staged"
        sudo rm -rf "$sdks/sfossdk"
        sudo mv "$staged" "$sdks/sfossdk"
        if [[ -n "$remote_lastmod" ]]; then
            printf '%s\n' "$remote_lastmod" | sudo tee "$chroot_stamp" >/dev/null || true
        fi
        rm -f "$chroot_tar"
    fi

    export PLATFORM_SDK_ROOT
    local existing_list need_tooling=1 need_target=1 need_tools=1 recreate_target=0 recreate_tooling=0
    if "$sdk_chroot" bash -lc "rpm -q android-tools-hadk kmod createrepo_c >/dev/null 2>&1"; then
        need_tools=0
    fi
    existing_list="$("$sdk_chroot" bash -lc "sdk-assistant list 2>/dev/null || true")"
    # sdk-assistant prefixes target entries with Unicode box-drawing chars (e.g. "└─realme-...").
    if [[ "$REFRESH_SDK" -eq 0 ]] && { [[ -d "$PLATFORM_SDK_ROOT/toolings/$tooling_name" ]] || printf '%s\n' "$existing_list" | grep -qF "$tooling_name"; }; then
        need_tooling=0
    elif [[ "$REFRESH_SDK" -eq 1 && -d "$PLATFORM_SDK_ROOT/toolings/$tooling_name" ]]; then
        recreate_tooling=1
    fi
    if [[ "$REFRESH_SDK" -eq 0 ]] && { [[ -d "$PLATFORM_SDK_ROOT/targets/$target_name" ]] || printf '%s\n' "$existing_list" | grep -qF "$target_name"; }; then
        local target_rel=""
        if [[ -f "$PLATFORM_SDK_ROOT/targets/$target_name/etc/sailfish-release" ]]; then
            target_rel="$(sed -n 's/^VERSION_ID=//p' "$PLATFORM_SDK_ROOT/targets/$target_name/etc/sailfish-release" | head -n1 | tr -d '"')"
        fi
        if [[ "$target_rel" == "$RELEASE" ]]; then
            need_target=0
        else
            echo ">>> Installed SDK target $target_name is '${target_rel:-unknown}', expected '$RELEASE'; recreating..."
            recreate_target=1
        fi
    elif [[ "$REFRESH_SDK" -eq 1 && -d "$PLATFORM_SDK_ROOT/targets/$target_name" ]]; then
        recreate_target=1
    fi

    if [[ "$need_tools" -eq 0 && "$need_tooling" -eq 0 && "$need_target" -eq 0 ]]; then
        return 0
    fi

    mkdir -p "$dl_dir"
    local tooling_tar="$dl_dir/$(basename "$tooling_url")"
    local target_tar="$dl_dir/$(basename "$target_url")"
    if [[ "$need_tooling" -eq 1 && ! -s "$tooling_tar" ]]; then
        echo ">>> Downloading $tooling_name tooling..."
        download_sdk_archive "$tooling_url" "$tooling_tar"
    fi
    if [[ "$need_target" -eq 1 && ! -s "$target_tar" ]]; then
        echo ">>> Downloading $target_name ($RELEASE) target..."
        download_sdk_archive "$target_url" "$target_tar"
    fi

    "$sdk_chroot" bash -lc "
        set -euo pipefail
        if [ '$need_tools' = '1' ]; then
            sudo zypper --non-interactive ref || true
            sudo zypper --non-interactive --no-refresh install android-tools-hadk kmod createrepo_c || \
                sudo zypper --non-interactive install android-tools-hadk kmod createrepo_c || true
            rpm -q android-tools-hadk kmod createrepo_c >/dev/null
        fi
        if [ '$recreate_target' = '1' ]; then
            sdk-assistant --non-interactive target remove '$target_name' || true
        fi
        if [ '$recreate_tooling' = '1' ]; then
            sdk-assistant --non-interactive tooling remove '$tooling_name' || true
        fi
        if [ '$need_tooling' = '1' ]; then
            sdk-assistant --non-interactive create '$tooling_name' '/parentroot$tooling_tar'
        fi
        if [ '$need_target' = '1' ]; then
            sdk-assistant --non-interactive create '$target_name' '/parentroot$target_tar' --tooling '$tooling_name'
        fi
        sdk-assistant list
    "
    rm -rf "$dl_dir"
}
