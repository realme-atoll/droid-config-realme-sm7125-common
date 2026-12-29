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
- `patterns/` — shared `patterns-sailfish-device-{adaptation,configuration}-sm7125.inc` parameterized by `%{device}`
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
  - `RMX2061/`, `RMX2170/`, `RMX3081/` — per-panel `lipstick-cutout.txt` (`[[0, 0, 253, 108]]` dual pill on `RMX2061`; `[[0, 0, 154, 110]]` hole-punch on `RMX2170`/`RMX3081`)
  - `udfps/` — optical UDFPS feature overlay (`DEVICE_OVERLAYS="udfps"`): `Sm7125.Udfps` QML plugin (`qml-plugin/`), `UdfpsOverlay.qml`, `udfps_icon_pressed.png`, and `sm7125-patch-udfps.py` (`compositor.qml` loader, conditional `LockItem.qml` carrier spacer, `PinInput.qml` DBus keypad guard)
- `patches/` — flat Hybris 18.1 patch set applied by `apply-patches.sh`:
  - `0001-build-make-fs-config-generator-py3.patch` — Python 3 compatibility for `fs_config_generator.py`
  - `0002-system-core-fix-flattened-apexes.patch` — flattened APEX support (`OVERRIDE_TARGET_FLATTEN_APEX=true`, from `SailfishOS-miatoll`)
  - `0003-frameworks-av-allow-codec2-without-omx.patch` — Codec2 encoder enumeration without `IOmxStore`
  - `0004-frameworks-av-disable-slow-jpeg-mode.patch` — keep JPEG stream attached during IMX682 flash precapture
  - `0005-frameworks-av-allow-graphic-metadata-buffer-64bit.patch` — 64-bit `libdroidmedia` video encoding via `c2.qti.avc.encoder`
  - `0006-frameworks-av-split-sps-pps-from-idr-codecconfig.patch` — split SPS/PPS from IDR in `CODECCONFIG`/sync frames for playable MP4s
  - `0007-droidmedia-revert-metadata-stride-abi.patch` — match Jolla `gstreamer1.0-droid-0.20260508.1` ABI
  - `0008-fake-crypt-keymaster41.patch` — Keymaster 4.1 support for `external/fake_crypt` on Android 11
  - `0009-sailfish-fpd-community-user0-fpdata.patch` — force Android user `0` and `/data/vendor_de/0/fpdata` for Oplus Goodix FP HAL
- `templates/` — standalone `update-binary.sh.tmpl` and `FLASH_INSTRUCTIONS_RECOVERY.txt.tmpl`
- `build.sh` — standalone builder (`./droid-config-realme-sm7125-common/build.sh [-d <codename>] [--variant <user|userdebug>] [--hal-only | --sdk-only | --package-only]`)

## Build Workflow
1. Run from the `hybris-18.1` source root (or via `gcp_script --linux sailfish --dev <codename>`):
   `PLATFORM_SDK_ROOT=$PWD/sailfishos ./droid-config-realme-sm7125-common/build.sh -d <codename> --variant user`
2. Pass 1 builds unpatched LineageOS 18.1 `system`/`vendor`/`odm`/`product`/`system_ext` images (with patches `0001`, `0003`–`0006`).
3. Pass 2 clones `sailfish-fpd-community` + `fake_crypt`, applies `hybris-patches` and `patches/0001`–`0009`, builds `hybris-hal`, `hybris-boot`, `dtboimage`, `droidmedia`, `fake_crypt`, and `Sm7125.Udfps` (when `DEVICE_OVERLAYS` includes `udfps`).
4. Packages `out/target/product/<codename>/SailfishOS-5.2.0.23-Hybris18.1-<codename>-*-recovery.zip` (creates 16 MiB dummy ext4 logical partitions in `super` only for missing `system`/`system_ext`/`product`/`vendor`/`odm` entries).

## Flashing (Official HADK `/data/.stowaways/sailfishos` Flow)
- **Clean flash:** **Format Data FIRST** (unencrypted, mounted) → Flash `SailfishOS-*-recovery.zip` (do **not** format data after) → Reboot.
- **Dirty flash / update:** Flash the new recovery zip directly and reboot (existing `/data/.stowaways/sailfishos/home` user data is preserved).

## Notes
- `hybris/18.1` branches on device/common/vendor/kernel repos stay minimal and isolated from `android/16` and `halium/11.0`.
- `droid-bootctl.service` is masked (`/dev/null`) because Realme SM7125 devices are A-only (no A/B bootctrl).
