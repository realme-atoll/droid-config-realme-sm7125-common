#!/usr/bin/env python3
"""Small Python utilities used by droid-config-realme-sm7125-common/build.sh."""

from __future__ import annotations

import struct
import sys
import zipfile
from pathlib import Path


def cmd_empty_zip(dest: str) -> int:
    with zipfile.ZipFile(dest, "w"):
        pass
    return 0


def cmd_verify_bootimg(path: str) -> int:
    with open(path, "rb") as fh:
        hdr = fh.read(4096)
    if hdr[:8] != b"ANDROID!":
        sys.exit(f"ERROR: {path} is not a valid Android boot image")
    ramdisk_size = struct.unpack_from("<I", hdr, 16)[0]
    if ramdisk_size < 65536:
        sys.exit(f"ERROR: {path} ramdisk is unexpectedly small ({ramdisk_size} bytes); rebuild hybris-boot")
    print(f">>> Verified {path} ramdisk size: {ramdisk_size} bytes")
    return 0


def cmd_patch_dhd_inc(path: str) -> int:
    # With OVERRIDE_TARGET_FLATTEN_APEX=true on Android 11, bionic lives under
    # system/apex/com.android.runtime (no .release suffix). Teach droid-hal-device.inc
    # to check that path before falling back to system/lib/bionic.
    inc = Path(path)
    txt = inc.read_text(encoding="utf-8")
    needle = (
        '    if [ ! -f "$art_path/$apex_path/lib/bionic/libc.so" ]; then\n'
        '        art_path=%{android_root}/out/target/product/%{device}\n'
        '        apex_path=system/\n'
        '    fi\n'
    )
    insert = (
        '    if [ ! -f "$art_path/$apex_path/lib/bionic/libc.so" ]; then\n'
        '        art_path=%{android_root}/out/target/product/%{device}/system\n'
        '        apex_path=apex/com.android.runtime\n'
        '    fi\n'
    )
    marker = (
        "art_path=%{android_root}/out/target/product/%{device}/system\n"
        "        apex_path=apex/com.android.runtime\n"
    )
    if needle in txt and marker not in txt:
        inc.write_text(txt.replace(needle, insert + needle, 1), encoding="utf-8")
    return 0


COMMANDS = {
    "empty-zip": cmd_empty_zip,
    "verify-bootimg": cmd_verify_bootimg,
    "patch-dhd-inc": cmd_patch_dhd_inc,
}


def main() -> int:
    if len(sys.argv) != 3 or sys.argv[1] not in COMMANDS:
        print(f"Usage: {Path(sys.argv[0]).name} <{'|'.join(COMMANDS)}> <path>", file=sys.stderr)
        return 1
    return COMMANDS[sys.argv[1]](sys.argv[2])


if __name__ == "__main__":
    raise SystemExit(main())
