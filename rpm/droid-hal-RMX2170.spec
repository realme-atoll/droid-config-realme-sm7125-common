# Official Sailfish OS HADK droid-hal spec for Realme 7 Pro (RMX2170, SM7125)
%define device RMX2170
%define rpm_device rmx2170
%define vendor realme

%define vendor_pretty Realme
%define device_pretty 7 Pro

%define droid_target_aarch64 1
%define installable_zip 1

# Using droid-system (SailfishOS-miatoll layout) instead of mounting super dynamic partitions.
%define makefstab_skip_entries / /product /system /system_ext /vendor /odm /data /cache /metadata /misc /boot /recovery /mnt/vendor/persist /vendor/firmware_mnt /vendor/dsp /vendor/bt_firmware /mnt/vendor/opporeserve /storage/sdcard1 /dev/binderfs /dev/ffs-diag /dev/ffs-diag-1 /dev/ffs-diag-2
Requires: droid-system

%define android_config \
#define WANT_ADRENO_QUIRKS 1\
%{nil}

%define straggler_files \
/acct \
/bugreports \
/cache \
/d \
/metadata \
/odm \
/oem \
/product \
/sdcard \
/storage \
/system_ext \
%{nil}

%include rpm/dhd/droid-hal-device.inc
