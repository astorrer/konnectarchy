#!/usr/bin/python3
import json
import os
import pty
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

    def _etc(self, tmp, rules="", enabled="yes", policy="DROP"):
        etc = Path(tmp)
        (etc / "ufw").mkdir()
        (etc / "default").mkdir()
        (etc / "ufw/ufw.conf").write_text(f"ENABLED={enabled}\n")
        (etc / "default/ufw").write_text(f'DEFAULT_INPUT_POLICY="{policy}"\n')
        (etc / "ufw/user.rules").write_text(rules)
        return {**os.environ, "KONNECTARCHY_ETC": tmp}

    def test_firewall_status(self):
        rule = "### tuple ### allow {} 1714:1764 0.0.0.0/0 any 0.0.0.0/0 in\n"
        both = rule.format("tcp") + rule.format("udp")
        cases = [
            ({}, 1),
            ({"rules": rule.format("tcp")}, 1),
            ({"rules": both.replace("allow", "deny")}, 1),
            ({"rules": both}, 0),
            ({"enabled": "no"}, 0),
            ({"policy": "ACCEPT"}, 0),
        ]
        for options, expected in cases:
            with self.subTest(options), tempfile.TemporaryDirectory() as tmp:
                env = self._etc(tmp, **options)
                self.assertEqual(subprocess.run([str(SETUP), "firewall-status"], env=env).returncode, expected)
        with tempfile.TemporaryDirectory() as tmp:
            env = self._etc(tmp)
            (Path(tmp) / "ufw/user.rules").unlink()
            self.assertEqual(subprocess.run([str(SETUP), "firewall-status"], env=env).returncode, 2)

    def _answer_firewall(self, answer):
        """Answer the prompt on a real terminal, with sudo replaced by a recorder."""
        with tempfile.TemporaryDirectory() as tmp, tempfile.TemporaryDirectory() as bin_dir:
            log = Path(bin_dir) / "log"
            log.touch()
            fake = Path(bin_dir) / "sudo"
            fake.write_text(f'#!/bin/bash\necho "$*" >> "{log}"\n')
            fake.chmod(0o755)
            env = {**self._etc(tmp), "PATH": f"{bin_dir}:{os.environ['PATH']}"}
            master, slave = pty.openpty()
            try:
                os.write(master, answer.encode() + b"\n")
                subprocess.run([str(SETUP), "firewall"], env=env, stdin=slave,
                               capture_output=True, check=True, timeout=10)
            finally:
                os.close(master)
                os.close(slave)
            return log.read_text().splitlines()

    def test_firewall_changes_only_after_yes(self):
        for answer in ("", "n", "yikes"):
            self.assertEqual(self._answer_firewall(answer), [])
        self.assertEqual(self._answer_firewall("y"), [
            "ufw allow 1714:1764/tcp comment KDE Connect",
            "ufw allow 1714:1764/udp comment KDE Connect",
        ])

    def test_firewall_never_runs_without_a_terminal(self):
        with tempfile.TemporaryDirectory() as tmp:
            result = subprocess.run([str(SETUP), "firewall"], env={**self._etc(tmp), "PATH": "/usr/bin"},
                                    input="y\n", capture_output=True, text=True, timeout=10)
            self.assertEqual(result.returncode, 0)
            self.assertIn("Run them in a terminal", result.stdout)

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

    def _install(self, home: Path) -> str:
        """Run the real installer with the package manager and daemon replaced."""
        with tempfile.TemporaryDirectory() as etc, tempfile.TemporaryDirectory() as bin_dir:
            # A successful pgrep means "already running", so no daemon is started.
            for name in ("omarchy-pkg-add", "pgrep", "kdeconnectd"):
                fake = Path(bin_dir) / name
                fake.write_text("#!/bin/bash\nexit 0\n")
                fake.chmod(0o755)
            env = {**self._etc(etc, enabled="no"), "HOME": str(home), "USER": "test",
                   "PATH": f"{bin_dir}:{os.environ['PATH']}"}
            return subprocess.run([str(SETUP)], env=env, stdin=subprocess.DEVNULL, capture_output=True,
                                  text=True, check=True, timeout=10).stdout

    def test_install_writes_and_refreshes_its_own_autostart(self):
        for comment in (None, "Phone connect daemon for Konnectarchy", "Phone connect daemon for Connect"):
            with self.subTest(comment), tempfile.TemporaryDirectory() as tmp:
                home = Path(tmp)
                path = home / AUTOSTART_REL
                if comment:
                    self._write_autostart(home, comment)
                self.assertNotIn("Kept your existing", self._install(home))
                text = path.read_text()
                self.assertIn("Comment=Phone connect daemon for Konnectarchy\n", text)
                self.assertIn("X-GNOME-Autostart-enabled=true\n", text)
                self.assertEqual(path.stat().st_mode & 0o777, 0o644)
                self.assertEqual(list(path.parent.iterdir()), [path])

    def test_install_keeps_foreign_autostart(self):
        for comment in ("Started by the user", "Replaces Phone connect daemon for Konnectarchy"):
            with self.subTest(comment), tempfile.TemporaryDirectory() as tmp:
                home = Path(tmp)
                path = self._write_autostart(home, comment)
                before = path.read_bytes()
                self.assertIn(f"Kept your existing KDE Connect autostart entry: {path}", self._install(home))
                self.assertEqual(path.read_bytes(), before)

    def test_linked_autostart_is_never_touched(self):
        # Even our own text is the user's once they manage it through a link.
        for comment in ("Started by the user", "Phone connect daemon for Konnectarchy", None):
            with self.subTest(comment), tempfile.TemporaryDirectory() as tmp:
                home = Path(tmp)
                path = home / AUTOSTART_REL
                target = home / "dotfiles.desktop"
                if comment:
                    self._write_autostart(home, comment).rename(target)
                path.parent.mkdir(parents=True, exist_ok=True)
                path.symlink_to(target)
                before = target.read_bytes() if comment else None
                self.assertIn("Kept your existing", self._install(home))
                self._uninstall(home)
                self.assertTrue(path.is_symlink())
                self.assertEqual(target.read_bytes() if target.exists() else None, before)


if __name__ == "__main__":
    unittest.main()
