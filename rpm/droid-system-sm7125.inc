# Shared Sailfish OS HADK droid-system spec settings for Realme SM7125
%define dsd_path ./
%define system_license ASL 2.0 and BSD and NCSA and zlib
%define _binary_payload w1.gzdio

Requires(post): coreutils
Requires(post): libcap

Provides: droid-system-vendor-%{rpm_device}
Conflicts: droid-system-vendor-%{rpm_device}
Obsoletes: droid-system-vendor-%{rpm_device}

%include droid-system-device/droid-system.inc
