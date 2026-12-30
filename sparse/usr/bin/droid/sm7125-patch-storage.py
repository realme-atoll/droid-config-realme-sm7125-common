#!/usr/bin/env python3
"""Fix About page total storage (sum UFS LUNs sda..sdg) and show mass storage."""

import sys

sys.path.insert(0, "/usr/lib/sm7125")
from qmlpatch import patch_file

LABEL = "sm7125-patch-storage"
MEM_INFO_PATH = "/usr/share/jolla-settings/pages/about/components/MemInfoItem.qml"
MARKER = "sm7125 flash fallback v2"

FLASH_REPLACEMENTS = [
    (
        "    function kiBToGB(kib) {\n"
        "        return (kib / 1000 / 1000 / 1000 * 1024)\n"
        "    }\n",
        "    function kiBToGB(kib) {\n"
        "        return (kib / 1000 / 1000 / 1000 * 1024)\n"
        "    }\n"
        "\n"
        f"    // {MARKER}: libsystemsettings only checks /sys/class/block/dm-0/slaves.\n"
        "    // Sum all UFS LUNs (sda..sdg) so total matches 128GB instead of sda-only 126GB.\n"
        "    property real _sm7125FlashKiB: {\n"
        "        if (memSizeInfo.flashSize > 0)\n"
        "            return memSizeInfo.flashSize\n"
        '        var luns = ["sda", "sdb", "sdc", "sdd", "sde", "sdf", "sdg"]\n'
        "        var totalSectors = 0\n"
        "        for (var i = 0; i < luns.length; ++i) {\n"
        "            try {\n"
        "                var xhr = new XMLHttpRequest()\n"
        '                xhr.open("GET", "file:///sys/block/" + luns[i] + "/size", false)\n'
        "                xhr.send()\n"
        '                var sectors = parseFloat((xhr.responseText || "").trim())\n'
        "                if (!isNaN(sectors) && sectors > 0)\n"
        "                    totalSectors += sectors\n"
        "            } catch (e) {}\n"
        "        }\n"
        "        return totalSectors / 2\n"
        "    }\n",
    ),
    (
        "                    .arg(kiBToGB(memSizeInfo.flashSize).toFixed(0))\n",
        "                    .arg(kiBToGB(root._sm7125FlashKiB).toFixed(0))\n",
    ),
]

MASS_STORAGE_REPLACEMENTS = [
    (
        "        storageTypes: PartitionModel.User\n",
        "        storageTypes: PartitionModel.User | PartitionModel.Mass\n",
    ),
]

MTP_MAIN_STORAGE_PATH = "/etc/fsstorage.d/main-storage-conf.xml"
MTP_MAIN_STORAGE_REPLACEMENTS = [
    (
        '<storage name="media" path="%h" description="Mass storage">',
        '<storage name="media" path="%h" description="Internal storage">',
    ),
]


def main() -> int:
    path = sys.argv[1] if len(sys.argv) > 1 else MEM_INFO_PATH
    patch_file(path, LABEL, MARKER, FLASH_REPLACEMENTS)
    patch_file(path, LABEL, "PartitionModel.Mass", MASS_STORAGE_REPLACEMENTS)
    if len(sys.argv) <= 1:
        patch_file(
            MTP_MAIN_STORAGE_PATH,
            LABEL,
            'description="Internal storage"',
            MTP_MAIN_STORAGE_REPLACEMENTS,
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
