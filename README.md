# Sailfish OS (Hybris 18.1) Adaptation Config for Realme SM7125

## Supported Devices
- **Realme 6 Pro** (`RMX2061`) — `hadk.env-RMX2061` (DTS `19721`, dual pill cutout)
- **Realme 7 Pro** (`RMX2170`) — `hadk.env-RMX2170` (DTS `206B1`, single hole-punch)
- **Realme 8 Pro** (`RMX3081`) — `hadk.env-RMX3081` (DTS `20711`, single hole-punch)

## Official HADK + `droid-system` Layout (matching `SailfishOS-miatoll`)
Follows the Sailfish OS HADK convention using official `mer-hybris/droid-system-device` (`hybris-18.1` / LineageOS 18.1 / Android 11 base):

- `hadk.env-<codename>` — per-device HADK environment (`VENDOR`, `DEVICE`, `PORT_ARCH`, `HABUILD_TARGET`, `HYBRIS_TARGETS`, `RELEASE`, `EXTRA_NAME`)
- `fixup-mountpoints` — `hybris-boot` mountpoint fixups (`userdata` → `sda12`)
- `rpm/droid-hal-<HABUILD_DEVICE>.spec` — Android HAL / kernel / boot image RPM spec (`Requires: droid-system`)
- `rpm/droid-system-<device>.spec` — `droid-system` RPM spec bundling flattened-APEX `/system_root/{system,vendor,odm,product,system_ext}` built from our own `hybris-18.1` tree (no external LineageOS zip required)
- `rpm/droid-config-<device>.spec` — device config RPM spec (`Provides: ofono-configs`, `Obsoletes: ofono-configs-mer, ofono-configs-binder`)
- `rpm/droid-hal-version-<device>.spec` — HAL version RPM spec
- `patterns/patterns-sailfish-device-{adaptation,configuration}-<device>.inc` — Sailfish OS `5.2.0.23` patterns (`Requires: droid-system-<device>`)
- `sparse/` — Sailfish rootfs overlay (`/system_root/*` bind-mounts for `system`/`vendor`/`odm`/`product`/`system_ext`, physical UFS firmware mounts, `droid-bootctl.service` mask, `SELINUX=permissive`, `droid-hal-early-init.sh`, `wait_for_hwcomposer`, `stune-fix.sh`, `gbinder.conf`, udev rules, display/compositor config)
- `patches/` — Hybris 18.1 patches (`0001-build-make-fs-config-generator-py3.patch`, `0002-system-core-fix-flattened-apexes.patch` from `SailfishOS-miatoll`) and `apply-patches.sh`
- `templates/` — standalone `update-binary.sh.tmpl` (flashes `boot.img` + `dtbo.img` and extracts official `.tar.bz2` rootfs into `/data/.stowaways/sailfishos`) and `FLASH_INSTRUCTIONS_RECOVERY.txt.tmpl`
- `build.sh` — standalone builder (`./droid-config-realme-sm7125-common/build.sh [-d <codename>] [--variant <user|userdebug>] [--hal-only | --sdk-only | --package-only]`)

## Build Workflow
1. Build via `gcp_script` (`--linux sailfish --dev <codename>`) or standalone from the `hybris-18.1` source root:
   `PLATFORM_SDK_ROOT=$PWD/sailfishos ./droid-config-realme-sm7125-common/build.sh -d <codename> --variant user`
2. Builds `hybris-hal hybris-boot dtboimage systemimage vendorimage odmimage productimage systemextimage` with `OVERRIDE_TARGET_FLATTEN_APEX=true`, `ALLOW_MISSING_DEPENDENCIES=true`, and `SKIP_ABI_CHECKS=true`.
3. Packages `out/target/product/<codename>/SailfishOS-5.2.0.23-Hybris18.1-<codename>-*-recovery.zip` (leaves `super` untouched).

## Flashing (Official HADK `/data/.stowaways/sailfishos` Flow)
- **Clean flash:** **Format Data FIRST** (unencrypted, mounted) → Flash `SailfishOS-*-recovery.zip` (do **not** format data after) → Reboot.
- **Dirty flash / update:** Flash the new recovery zip directly and reboot (existing `/data/.stowaways/sailfishos/home` user data is preserved).

## Notes
- `hybris/18.1` branches on device/common/vendor/kernel repos stay minimal and isolated from `android/16` and `halium/11.0`.
- `droid-bootctl.service` is masked (`/dev/null`) because Realme SM7125 devices are A-only (no A/B bootctrl).
