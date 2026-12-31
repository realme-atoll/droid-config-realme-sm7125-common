# Sailfish OS (Hybris 18.1) Adaptation Config for Realme SM7125

## Supported Devices
- **Realme 6 Pro** (`RMX2061`) — `hadk.env-RMX2061` (DTS `19721`, dual pill cutout, side capacitive FP)
- **Realme 7 Pro** (`RMX2170`) — `hadk.env-RMX2170` (DTS `206B1`, single hole-punch, optical UDFPS)
- **Realme 8 Pro** (`RMX3081`) — `hadk.env-RMX3081` (DTS `20711`, single hole-punch, optical UDFPS)

## Official HADK + `droid-system` Layout
Follows the Sailfish OS HADK convention using official `mer-hybris/droid-system-device` (`hybris-18.1` / LineageOS 18.1 / Android 11 base), with shared `.inc` files so adding a new SM7125 device only needs tiny per-device specs, a `hadk.env-<CODENAME>`, and a panel cutout overlay:

- `hadk.env-<CODENAME>` — per-device HADK environment (`VENDOR`, `DEVICE`, `PORT_ARCH`, `HABUILD_TARGET`, `HYBRIS_TARGETS`, `DEVICE_OVERLAYS`, `RELEASE`, `EXTRA_NAME`)
- `fixup-mountpoints` — `hybris-boot` mountpoint fixups (`userdata` → `sda12` for `RMX2061`/`RMX2170`/`RMX3081`)
- `rpm/` — shared `droid-{hal,system,config,hal-version}-sm7125.inc` included by minimal per-device `.spec` files (`%define have_udfps 1` enables the UDFPS trigger only on `rmx2170`/`rmx3081`)
- `patterns/` — shared `patterns-sailfish-device-{adaptation,configuration}-sm7125.inc` plus per-device `patterns-sailfish-device-adaptation-<device>.inc` wrappers (literal `kernel-modules` / `bluez5` `Requires:` for `dhd/helpers/build_packages.sh`)
- `sparse/` — common Sailfish rootfs overlay:
  - `/system_root/*` bind-mounts, physical UFS firmware mounts, `SELINUX=permissive`, `gbinder.conf`, `usb-moded` configfs + MTP mode, `sm7125-wlan-init.service`, `droid-hal-early-init.sh`, `droid-hal-startup.sh`, `stune-fix.sh`, `/lib/udev/rules.d/99-sm7125-leds.rules`, `overrides.rc`, `init_device.rc`, `disabled_services*.rc`
  - `usr/lib/sm7125/qmlpatch.py` — shared atomic, idempotent QML patch helper
  - `usr/bin/droid/sm7125-patch-statusarea.py` — `StatusArea.qml` & `BatteryStatusIndicator.qml` left-cutout layout
  - `usr/bin/droid/sm7125-patch-notifications.py` — `NotificationPreview.qml` banner left-cutout shift
  - `usr/bin/droid/sm7125-patch-pininput.py` — `PinInput.qml` top corner buttons clear of punch-hole/pill cutouts
  - `usr/bin/droid/sm7125-patch-camera.py` — `CaptureView.qml` `vfsrc` 30 fps lock for live photo/video mode switching
  - `usr/bin/droid/sm7125-patch-storage.py` — `MemInfoItem.qml` UFS LUN (`sda..sdg`) total size + `PartitionModel.Mass`
  - `usr/bin/droid/sm7125-patch-datacounters.py` — `datacounters/mainpage.qml` `rmnet_data*` fallback for IPv6-only/CLAT mobile networks
- `device-overlays/` — feature and per-device overlays layered on top of `sparse/` by `build.sh`:
  - `RMX2061/`, `RMX2170/`, `RMX3081/` — per-panel `lipstick-cutout.txt` (`[[0, 0, 253, 108]]` dual pill on `RMX2061`; `[[0, 0, 154, 140]]` hole-punch on `RMX2170`/`RMX3081`)
  - `udfps/` — optical UDFPS feature overlay (`DEVICE_OVERLAYS="udfps"`): `Sm7125.Udfps` QML plugin (`qml-plugin/`), `UdfpsOverlay.qml`, `udfps_icon_pressed.png`, and `sm7125-patch-udfps.py` (`compositor.qml` loader, conditional `LockItem.qml` carrier spacer, `PinInput.qml` DBus keypad guard)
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
Host prerequisites: standard LineageOS 18.1 build deps plus `repo`, `git`, `curl`, `python3`, `patch`, `rsync`, `zip`, `sudo` (loop-mount + SDK chroot), and `libcap2-bin` (`getcap`, optional).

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
   - Pass 2 clones/updates `sailfish-fpd-community`, `fake_crypt`, and `rpm/dhd`, applies `hybris-patches` and `patches/{pass1,pass2}`, builds `hybris-hal`, `hybris-boot`, `dtboimage`, `droidmedia`, `fake_crypt`, and `Sm7125.Udfps` (when `DEVICE_OVERLAYS` includes `udfps`).
   - SDK stage updates `droid-system-device`, `droid-hal-configs`, and `droid-hal-version`, recreates the SDK target automatically if its `VERSION_ID` differs from `RELEASE` (or with `--refresh-sdk`), builds RPMs/rootfs, and packages `out/target/product/<CODENAME>/SailfishOS-5.2.0.23-Hybris18.1-<CODENAME>-*-recovery.zip` (creates 16 MiB dummy ext4 logical partitions in `super` only for missing `system`/`system_ext`/`product`/`vendor`/`odm` entries).
   - Set `SFOS_OFFLINE=1` to skip helper repo fetches during offline rebuilds.

## Flashing (Official HADK `/data/.stowaways/sailfishos` Flow)
- **Clean flash:** **Format Data FIRST** (unencrypted, mounted) → Flash `SailfishOS-*-recovery.zip` (do **not** format data after) → Reboot.
- **Dirty flash / update:** Flash the new recovery zip directly and reboot (existing `/data/.stowaways/sailfishos/home` user data is preserved).

## Notes
- `hybris/18.1` branches on device/common/vendor/kernel repos stay minimal and isolated from `android/16` and `halium/11.0`.
- `droid-bootctl.service` is masked (`/dev/null`) because Realme SM7125 devices are A-only (no A/B bootctrl).
