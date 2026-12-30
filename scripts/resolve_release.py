#!/usr/bin/env python3
"""Resolve the latest Sailfish OS release with both tooling and arch target tarballs."""

from __future__ import annotations

import re
import sys
import urllib.request

TARGETS_URL = "https://releases.sailfishos.org/sdk/targets/"


def main() -> int:
    arch = sys.argv[1] if len(sys.argv) > 1 else "aarch64"
    with urllib.request.urlopen(TARGETS_URL, timeout=20) as resp:
        html = resp.read().decode("utf-8", errors="ignore")

    toolings = set(
        re.findall(r"Sailfish_OS-([0-9]+(?:\.[0-9]+)+)-Sailfish_SDK_Tooling-i486\.tar\.7z", html)
    )
    targets = set(
        re.findall(
            rf"Sailfish_OS-([0-9]+(?:\.[0-9]+)+)-Sailfish_SDK_Target-{re.escape(arch)}\.tar\.7z",
            html,
        )
    )
    both = toolings & targets
    if not both:
        return 1

    print(max(both, key=lambda ver: tuple(int(part) for part in ver.split("."))))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
