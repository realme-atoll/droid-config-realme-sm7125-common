"""Exercise the generated recovery shell script offline with fake partitions.

Run with python3 tests/recovery_install.py. No root or device is needed.
"""
from io import BytesIO
from pathlib import Path
import os
import shutil
import subprocess
import tarfile
import tempfile
import unittest
import zipfile


TEMPLATE = Path(__file__).resolve().parents[1] / "templates/update-binary.sh.tmpl"
BOOT = b"ANDROID!".ljust(8192, b"b")
DTBO = bytes.fromhex("d7b7ab1e").ljust(8192, b"d")
ORIGINAL = b"x" * 8192


class RecoveryInstall(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.base = Path(temp.name).resolve()
        self.stow = self.base / "data/.stowaways"
        self.fs = self.stow / "sailfishos"
        self.home = self.fs / "home"
        self.home.mkdir(parents=True)
        (self.home / "notes").write_text("keep me")
        (self.fs / "old").touch()
        (self.base / "mounts").write_text("fake /data ext4 rw 0 0\n")
        (self.base / "project").write_text("206B1\n")
        for name in ("boot", "dtbo", "super"):
            (self.base / name).write_bytes(ORIGINAL)
        # Restrict PATH to the tools under test. Mount, sync, block I/O and
        # recovery properties are mocked. All writes stay inside the fixture.
        self.bin = self.base / "bin"
        self.bin.mkdir()
        for cmd in "unzip od tr tar df awk mktemp wc gzip cat grep mkdir rm".split():
            (self.bin / cmd).symlink_to(shutil.which(cmd))
        self.shim("mount", "exit 0")
        self.shim("sync", "exit 0")
        self.shim("getprop", "echo RMX2170")
        self.shim("blockdev", 'wc -c < "$2"')
        self.shim("dd", """
            case "$1" in
                if=*.img) echo "$1" >> writes ;;
            esac
            case "$1:$FAIL" in
                if=*/dtbo.img:flash|if=*/dtbo.img:rollback|if=*/boot.orig:rollback)
                    echo partial > "${2#of=}"
                    exit 1 ;;
            esac
            cat "${1#if=}" > "${2#of=}"
        """)
        self.shim("mv", f"""
            case "$1:$FAIL" in */previous/home:home) exit 1 ;; esac
            exec {shutil.which('mv')} "$@"
        """)

    def shim(self, cmd, body):
        path = self.bin / cmd
        path.write_text("#!/bin/sh\n" + body + "\n")
        path.chmod(0o755)

    def install(self, *, device="RMX2170", boot=BOOT, dtbo=DTBO, corrupt=False,
                omit=None, fail="", success=False):
        payload = BytesIO()
        with tarfile.open(fileobj=payload, mode="w:gz") as tar:
            paths = ["etc/sailfish-release", "usr/lib/systemd/systemd", "home/defaults"]
            paths += [f"system_root/{part}/payload" for part in
                      ("system", "vendor", "odm", "product", "system_ext") if part != omit]
            for name in paths:
                entry = tarfile.TarInfo(name)
                entry.mode = 0o755
                entry.size = 1
                tar.addfile(entry, BytesIO(b"x"))
        with zipfile.ZipFile(self.base / "recovery.zip", "w") as archive:
            archive.writestr("images/boot.img", boot)
            archive.writestr("images/dtbo.img", dtbo)
            archive.writestr("sailfishos-rootfs.tar.gz", b"broken" if corrupt else payload.getvalue())

        script = TEMPLATE.read_text().replace("__RELEASE__", "test").replace("__DEVICE__", device)
        script = script.replace("__MIN_KB__", "1").replace("/data/.stowaways", "$PWD/data/.stowaways")
        script = script.replace("/dev/block/by-name", "$PWD").replace('[ -b "$dest" ]', '[ -f "$dest" ]')
        script = script.replace("/proc/oppoVersion/prjName", "project").replace("/proc/mounts", "mounts")
        script = script.replace("/proc/self/fd/$OUTFD", "ui")
        script = script.replace("/dev/block/bootdevice/by-name", "$PWD").replace("/proc/oplusVersion/prjName", "alt-project")
        self.assertNotIn("/dev/block/", script)
        self.assertNotIn("lptools", script)
        result = subprocess.run(["/bin/sh", "-c", script, "update-binary", "3", "1", "recovery.zip"],
                                cwd=self.base, env={"PATH": str(self.bin), "FAIL": fail}, timeout=15,
                                text=True, capture_output=True)
        ui = (self.base / "ui").read_text()
        self.assertEqual(result.returncode, 0 if success else 1, ui + result.stderr)
        self.assertEqual((self.base / "super").read_bytes(), ORIGINAL)
        if not fail and not success:
            self.assertFalse((self.base / "writes").exists(), ui)
        if not success and fail != "rollback":
            self.assertTrue((self.fs / "old").exists())
            self.assertEqual((self.base / "boot").read_bytes(), ORIGINAL)
            self.assertEqual((self.base / "dtbo").read_bytes(), ORIGINAL)
        return ui

    def test_clean_install(self):
        shutil.rmtree(self.stow)
        (self.base / "project").write_text("19721")
        self.install(device="RMX2061", success=True)
        self.assertTrue((self.home / "defaults").exists())
        self.assertEqual((self.base / "boot").read_bytes(), BOOT)
        self.assertEqual((self.base / "dtbo").read_bytes(), DTBO)

    def test_update(self):
        self.install(success=True)
        self.assertFalse((self.fs / "old").exists())
        self.assertEqual((self.home / "notes").read_text(), "keep me")
        self.assertFalse((self.home / "defaults").exists())
        self.assertEqual(list(self.stow.iterdir()), [self.fs])

    def test_wrong_model(self):
        self.assertIn("Expected RMX3081", self.install(device="RMX3081"))

    def test_alt_project_id(self):
        (self.base / "project").rename(self.base / "alt-project")
        self.assertIn("Expected RMX3081", self.install(device="RMX3081"))

    def test_no_project_id(self):
        (self.base / "project").unlink()
        self.install(success=True)

    def test_bad_payloads(self):
        for args in ({"dtbo": b"invalid"}, {"boot": BOOT * 2}, {"corrupt": True}, {"omit": "vendor"}):
            with self.subTest(case=next(iter(args))):
                self.install(**args)
                self.assertEqual((self.home / "notes").read_text(), "keep me")

    def test_existing_home_backup(self):
        backup = self.stow / ".sailfishos-home-bak"
        backup.mkdir()
        (backup / "only-copy").touch()
        self.assertIn("previous install backup", self.install())
        self.assertTrue((backup / "only-copy").exists())

    def test_mounted_rootfs(self):
        (self.base / "mounts").write_text(f"fake /data ext4 rw 0 0\nfake {self.home} ext4 rw 0 0\n")
        self.assertIn("Unmount Sailfish OS", self.install())

    def test_failed_flash_or_home_rename(self):
        for fail in ("flash", "home"):
            with self.subTest(fail=fail):
                self.assertIn("Previous installation restored", self.install(fail=fail))
                self.assertEqual((self.home / "notes").read_text(), "keep me")
                self.assertEqual(list(self.stow.iterdir()), [self.fs])

    def test_rollback_failure_keeps_original_images(self):
        self.assertIn("Check backups", self.install(fail="rollback"))
        backup, = self.stow.glob(".sfos-flash.*")
        self.assertEqual((backup / "boot.orig").read_bytes(), ORIGINAL)
        self.assertEqual((backup / "dtbo.orig").read_bytes(), ORIGINAL)


if __name__ == "__main__":
    unittest.main()
