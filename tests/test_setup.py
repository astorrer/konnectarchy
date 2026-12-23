#!/usr/bin/python3
import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SETUP = ROOT / "setup.sh"
AUTOSTART_REL = Path(".config/autostart/kdeconnectd.desktop")


class SetupUninstallTest(unittest.TestCase):
    def _uninstall(self, home: Path) -> subprocess.CompletedProcess:
        return subprocess.run(
            [str(SETUP), "uninstall"],
            env={**os.environ, "HOME": str(home), "XDG_DATA_HOME": str(home / "data")},
            cwd=str(ROOT),
            capture_output=True,
            text=True,
            check=True,
        )

    def _write_autostart(self, home: Path, comment: str) -> Path:
        path = home / AUTOSTART_REL
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(
            "[Desktop Entry]\n"
            "Type=Application\n"
            "Name=KDE Connect\n"
            f"Comment={comment}\n"
            "Exec=/usr/bin/kdeconnectd\n",
            encoding="utf-8",
        )
        return path

    def test_folio_lifecycle(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            env = {**os.environ, "HOME": tmp, "XDG_DATA_HOME": str(home / "data")}
            folder = home / "data/folio/plugins/konnectarchy"

            def setup(mode):
                return subprocess.run([str(SETUP), mode], env=env, capture_output=True).returncode

            self.assertNotEqual(setup("folio-status"), 0)
            self.assertEqual(setup("folio"), 0)
            self.assertEqual(setup("folio"), 0)
            self.assertEqual(setup("folio-status"), 0)
            self.assertEqual(json.loads((folder / "manifest.json").read_text())["folio"], 1)
            self.assertTrue(os.access(folder / "phone", os.X_OK))
            self._uninstall(home)
            self.assertFalse(folder.exists())
            folder.mkdir()
            (folder / "phone").write_text("unrelated")
            self.assertNotEqual(setup("folio"), 0)
            self.assertEqual(setup("remove-folio"), 0)
            self.assertEqual((folder / "phone").read_text(), "unrelated")

    def test_uninstall_removes_new_autostart_mark(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            path = self._write_autostart(home, "Phone connect daemon for Konnectarchy")
            result = self._uninstall(home)
            self.assertFalse(path.exists())
            self.assertIn(str(path), result.stdout)

    def test_uninstall_removes_legacy_autostart_mark(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            path = self._write_autostart(home, "Phone connect daemon for Connect")
            result = self._uninstall(home)
            self.assertFalse(path.exists())
            self.assertIn(str(path), result.stdout)

    def test_uninstall_leaves_foreign_autostart(self):
        with tempfile.TemporaryDirectory() as tmp:
            home = Path(tmp)
            path = self._write_autostart(home, "Started by the user")
            result = self._uninstall(home)
            self.assertTrue(path.exists())
            self.assertIn("No Konnectarchy autostart entry found.", result.stdout)


if __name__ == "__main__":
    unittest.main()
