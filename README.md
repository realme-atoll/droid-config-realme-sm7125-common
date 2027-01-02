# Sailfish OS (Hybris 18.1) Adaptation Config for Realme SM7125

## Supported Devices
- **Realme 6 Pro** (`RMX2061`) — `hadk.env-RMX2061` (DTS `19721`, dual pill cutout, side capacitive FP)
- **Realme 7 Pro** (`RMX2170`) — `hadk.env-RMX2170` (DTS `206B1`, single hole-punch, optical UDFPS)
- **Realme 8 Pro** (`RMX3081`) — `hadk.env-RMX3081` (DTS `20711`, single hole-punch, optical UDFPS)

## Community adaptation and HADK layout
This community port uses the [Sailfish OS HADK](https://docs.sailfishos.org/Develop/HADK/)
and the mer-hybris packaging helpers on a Hybris 18.1 / Android 11 base.
The two-pass HAL build, bundled Android filesystems, MCE profiles, QML
patches and recovery installer are specific to this port. Verify each model
against the [hardware adaptation checklist](https://hadk.sailfishos.org/ha-checklist/)
before publishing.

The source mirrors the [HADK packaging paths](https://hadk.sailfishos.org/droid-hal/).
All three models share one Git checkout under
`$ANDROID_ROOT/droid-config-realme-sm7125-common`. The guide illustrates
separate repositories with submodules. Here `build.sh` stages the selected
device under `$ANDROID_ROOT` and fetches the upstream helpers at build time.
Edit files in this checkout because the builder refreshes generated copies.

| Source in this checkout | Purpose | Upstream helper in the Android build tree |
|---|---|---|
| `rpm/` | HAL spec with the Android codename, e.g. `droid-hal-RMX2170.spec` | `rpm/dhd/` |
| `hybris/droid-configs/rpm/` | Configuration spec with the lowercase RPM name, e.g. `droid-config-rmx2170.spec` | `hybris/droid-configs/droid-configs-device/` |
| `hybris/droid-hal-version-<device>/rpm/` | Per-model version spec, e.g. `droid-hal-version-rmx2170.spec` | `hybris/droid-hal-version-<device>/droid-hal-version/` |
| `hybris/droid-system/rpm/` | Android userspace package for this port | `hybris/droid-system/droid-system-device/` |

- `hadk.env-<CODENAME>` sets the uppercase `HABUILD_DEVICE`, lowercase `DEVICE`, Android lunch target and feature overlays.
- `hybris/fixup-mountpoints` supplies mountpoint fixups for hybris-boot and droid-hal-device.
- `hybris/droid-configs/patterns/` contains shared dependencies and one adaptation wrapper per model. The builder selects the current wrapper for the HADK package checks.
- `hybris/droid-configs/sparse/` supplies the common Sailfish rootfs files.
  - `/system_root/*` bind-mounts, physical UFS firmware mounts, `SELINUX=permissive`, `gbinder.conf`, `usb-moded` configfs + MTP mode, `sm7125-wlan-init.service`, `droid-hal-early-init.sh`, `droid-hal-startup.sh`, `stune-fix.sh`, `/lib/udev/rules.d/99-sm7125-leds.rules`, `overrides.rc`, `init_device.rc`, `disabled_services*.rc`
  - `usr/lib/sm7125/qmlpatch.py` — shared atomic, idempotent QML patch helper
  - `usr/bin/droid/sm7125-patch-statusarea.py` — `StatusArea.qml` & `BatteryStatusIndicator.qml` left-cutout layout
  - `usr/bin/droid/sm7125-patch-notifications.py` — `NotificationPreview.qml` banner left-cutout shift
  - `usr/bin/droid/sm7125-patch-pininput.py` — `PinInput.qml` top corner buttons clear of punch-hole/pill cutouts
  - `usr/bin/droid/sm7125-patch-camera.py` — `CaptureView.qml` `vfsrc` 30 fps lock for live photo/video mode switching
  - `usr/bin/droid/sm7125-patch-storage.py` — `MemInfoItem.qml` UFS LUN (`sda..sdg`) total size + `PartitionModel.Mass`
  - `usr/bin/droid/sm7125-patch-datacounters.py` — `datacounters/mainpage.qml` `rmnet_data*` fallback for IPv6-only/CLAT mobile networks
- `hybris/droid-configs/device-overlays/` supplies feature sources and model overrides. The builder applies feature files first, followed by the selected model’s files.
  - `RMX2061/`, `RMX2170/`, `RMX3081/` — per-panel `lipstick-cutout.txt` (`[[0, 0, 253, 108]]` dual pill on `RMX2061`; `[[0, 0, 154, 110]]` hole-punch on `RMX2170`/`RMX3081`)
  - `amoled/` — shared MCE ambient light settings for RMX2170 and RMX3081
  - `mtp/sm7125_mtp_nofalloc.c` — shared Buteo MTP helper for VFAT preallocation and USB FunctionFS reads. The SDK builds the library for all three devices and limits the preload to Buteo MTP.
  - `udfps/` — optical UDFPS feature overlay for RMX2170 and RMX3081 with `Sm7125.Udfps` QML plugin (`qml-plugin/`), `UdfpsOverlay.qml`, `udfps_icon_pressed.png`, and `sm7125-patch-udfps.py` (`compositor.qml` loader, conditional `LockItem.qml` carrier spacer, `PinInput.qml` DBus keypad guard)
- `patches/` — Hybris 18.1 patch sets applied by `apply-patches.sh` (`[tree_root] [--group pass1|pass2] [--only <patch>] [--revert]`):
  - `pass1/` (applied for Pass 1, reverted before `hybris-patches`, re-applied in Pass 2):
    - `0001-build-make-fs-config-generator-py3.patch` — Python 3 compatibility for `fs_config_generator.py`
    - `0002-frameworks-av-allow-codec2-without-omx.patch` — Codec2 encoder enumeration without `IOmxStore`
    - `0003-frameworks-av-disable-slow-jpeg-mode.patch` — keep JPEG stream attached during IMX682 flash precapture
    - `0004-frameworks-av-allow-graphic-metadata-buffer-64bit.patch` — 64-bit `libdroidmedia` video encoding via `c2.qti.avc.encoder`
    - `0005-frameworks-av-split-sps-pps-from-idr-codecconfig.patch` — split SPS/PPS from IDR in `CODECCONFIG`/sync frames for playable MP4s
  - `pass2/` (applied only in Pass 2 after `hybris-patches` and helper repos):
    - `0001-system-core-fix-flattened-apexes.patch` — flattened APEX support (`OVERRIDE_TARGET_FLATTEN_APEX=true`, from `SailfishOS-miatoll`)
    - `0002-droidmedia-revert-metadata-stride-abi.patch` — match Jolla `gstreamer1.0-droid-0.20260508.1` ABI
    - `0003-fake-crypt-keymaster41.patch` — Keymaster 4.1 support for `external/fake_crypt` on Android 11
    - `0004-sailfish-fpd-community-user0-fpdata.patch` — force Android user `0` and `/data/vendor_de/0/fpdata` for Oplus Goodix FP HAL
- `templates/` — standalone `update-binary.sh.tmpl` and `FLASH_INSTRUCTIONS_RECOVERY.txt.tmpl`
- `build.sh` — standalone builder (`./droid-config-realme-sm7125-common/build.sh [-d <codename>] [--variant <user|userdebug>] [--rebuild-system] [--refresh-sdk] [--hal-only | --sdk-only | --package-only]`)

## Standalone Build From Scratch (no `gcp_script` required)
Host prerequisites: standard LineageOS 18.1 build deps plus `repo`, `git`, `curl`, `python3`, `patch`, `rsync`, `zip`, `e2fsprogs`, `sudo` (loop-mount + SDK chroot), and `libcap2-bin` (`getcap`, optional).

1. Initialize and sync the Hybris 18.1 source tree + device manifest:
   ```bash
   mkdir -p hybris && cd hybris
   repo init -u https://github.com/mer-hybris/android.git -b hybris-18.1 --git-lfs
   git clone -b hybris/18.1 https://github.com/realme-atoll/<CODENAME>-manifest.git .repo/local_manifests
   repo sync -c -j$(nproc) --force-sync --no-clone-bundle --no-tags
   ```
2. Run the standalone builder (auto-installs/updates helper repos, Sailfish Platform SDK, tooling, and target matching `RELEASE` in `hadk.env-<CODENAME>`):
   ```bash
   ./droid-config-realme-sm7125-common/build.sh -d <CODENAME> --variant user
   ```
   - Pass 1 builds unpatched LineageOS 18.1 `system`/`vendor`/`odm`/`product`/`system_ext` images (with `patches/pass1/0001`–`0005`) and stamps `out/droid-system-imgs/<CODENAME>/.pass1_stamp`, rebuilding automatically whenever Pass 1 inputs or `BUILD_VARIANT` change (or with `--rebuild-system`).
   - Pass 2 applies `hybris-patches` and the local patches, builds the Hybris HAL, boot and DTBO images, droidmedia, fingerprint and fake_crypt binaries, then checks the kernel config and boot image.
   - The SDK stage builds the middleware and device RPMs with the mer-hybris helpers. It also builds the shared MTP library and the UDFPS plugin on the optical models, then creates the rootfs. Set `SFOS_RELEASE=5.2.0.23` to pin the tested release. Online builds otherwise check for a newer SDK release.
   - The packaging stage writes `out/target/product/<CODENAME>/SailfishOS-<RELEASE>-Hybris18.1-<CODENAME>-*-recovery.zip`.
   - When resuming with `--sdk-only`, use the same device and variant as the HAL build. Keep the device's Android product output and fingerprint archive under `out/`. The SDK regenerates the media package for the selected model. Run `--package-only` afterward to create the recovery ZIP.
   - Set `SFOS_OFFLINE=1` to skip helper repo fetches during offline rebuilds.

## Flashing to `/data/.stowaways/sailfishos`

Back up the phone first. Use the matching A-only TWRP or OrangeFox with `lptools`
and `sha256sum`. Recovery checks all four images against `SHA256SUMS` before
writing partitions.
**Every flash replaces boot and dtbo and erases the old Android filesystems** on
`system`, `system_ext`, `product`, `vendor` and `odm` inside `super`.
The builder generates two ext4 images for recovery.

- `system.img` (96 MiB) contains this release's `boot.img`, `dtbo.img` and `sailfish-release`.
  The boot file reserves the device's 64 MiB boot capacity so OrangeFox sees
  at least 50 MiB in use when checking for an installed OS.
- `dummy-ext4.img` (16 MiB) provides empty mountable filesystems for the other four entries.

The HAL uses the packaged files in `/system_root`. The recovery copies contain
no previous Android build properties. They cannot restore Android or the
Sailfish rootfs if `/data` is erased.

- For a new install, mount unencrypted `/data`. Format it only if required, as this erases internal storage.
- For an update, mount `/data` without formatting it. Only `home` is carried over from the old Sailfish rootfs.
- Flash the recovery ZIP and reboot to System. **Do not format data after flashing.**

## Adaptive brightness

MCE has 21 slider profiles on each device. Each profile has 19 lux bands
on the LCD and 16 on AMOLED. The median filter smooths brief light spikes.

| Device | Android configuration | Sailfish behavior |
|---|---|---|
| RMX2061 | IPS LCD, STK3A5X | Separate setting below 5 lux, steady from 5 through 45 lux. A 250 ms sample interval approximates the common Android overlay's one-second debounce. |
| RMX2170 and RMX3081 | AMOLED, `qti.sensor.wise_light` | One band below 64 lux and a 600 ms sample interval reduce feedback from the panel. Indoor levels stop at 49%. Sunlight levels range from 62% to 100% (4095). Selected by `DEVICE_OVERLAYS="amoled udfps"`. |

On AMOLED, `sm7125-brightness-cap.service` scales the manual slider to 2047.
Both `als_enabled` and `als_autobrightness` must be enabled for MCE to use
the full range. Use the matching `hybris/18.1` kernel, which applies the cap
to the current backlight when entering manual mode.

A fresh AMOLED reading enters the first sunlight band at 10,000 lux. With
an active profile MCE keeps the indoor band through 10,000 lux on the way up
and keeps the first sunlight band down to 9,500 lux on the way down.

These MCE profiles use an ambient-light curve. They begin to exceed the
2,047 manual range at 10,000 lux and reach 100% at 40,000 lux. MCE does not
apply Android's 300-seconds-per-30-minutes HBM time budget. The curve rises
gradually after the threshold to avoid a full-panel jump at 10,000 lux.

The LCD profile uses the first control point from the common Android
`config_autoBrightnessLevels` array. The AMOLED band was measured on RMX2170.
Verify each panel in steady lighting by alternating dark and white screens,
then increasing and decreasing ambient light for several seconds each.

## Notes
- `hybris/18.1` branches on device/common/vendor/kernel repos stay minimal and isolated from `android/16` and `halium/11.0`.
- `droid-bootctl.service` is masked (`/dev/null`) because Realme SM7125 devices are A-only (no A/B bootctrl).
