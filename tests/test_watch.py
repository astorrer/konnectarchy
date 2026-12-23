"""Run only under dbus-run-session. Simulate KDE Connect on a private bus."""
import json
import os
import select
import subprocess
import sys
import unittest
from pathlib import Path

import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib

ROOT = Path(__file__).resolve().parents[1]
NAME = "org.kde.kdeconnect"


@unittest.skipUnless(os.getenv("KONNECT_TEST_BUS") == "1", "needs a private D-Bus session")
class WatchTest(unittest.TestCase):
    def test_stream(self):
        # No real device reads. Keep the subscriptions and IPC transport real.
        code = """
from connectlib import watch
from connectlib.bus import BUS_NAME, name_has_owner, session_bus
watch.status_payload = lambda: {"running": name_has_owner(session_bus(), BUS_NAME)}
watch.cmd_watch([])
"""
        with subprocess.Popen(
            [sys.executable, "-c", code], cwd=ROOT, stdin=subprocess.PIPE,
            stdout=subprocess.PIPE, bufsize=0,
        ) as proc:
            def read():
                self.assertTrue(select.select([proc.stdout], [], [], 4)[0], "missing status")
                return json.loads(proc.stdout.readline())

            def ownership(method, signature, args):
                bus.call_sync(
                    "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
                    method, GLib.Variant(signature, args), None, Gio.DBusCallFlags.NONE, 2000, None,
                )

            try:
                self.assertFalse(read()["running"])
                bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
                ownership("RequestName", "(su)", (NAME, 0))
                self.assertTrue(read()["running"])
                for _ in range(12):
                    bus.emit_signal(
                        None, "/modules/kdeconnect/devices/test/notifications",
                        NAME + ".device.notifications", "notificationPosted",
                        GLib.Variant("(s)", ("<img src='private'>",)),
                    )
                self.assertEqual(read(), {"running": True, "notificationsChanged": True})
                self.assertFalse(select.select([proc.stdout], [], [], 0.8)[0])
                bus.emit_signal(
                    None, "/modules/kdeconnect/devices/test", NAME + ".device.conversations",
                    "conversationUpdated", GLib.Variant("(s)", ("private message",)),
                )
                self.assertEqual(read(), {"running": True, "notificationsChanged": False, "inboxesChanged": ["test"]})
                proc.stdin.write(b"refresh\n")
                self.assertFalse(read()["notificationsChanged"])
                ownership("ReleaseName", "(s)", (NAME,))
                self.assertFalse(read()["running"])
                proc.stdin.close()
                self.assertEqual(proc.wait(timeout=2), 0)
            finally:
                if proc.poll() is None:
                    proc.kill()


if __name__ == "__main__":
    unittest.main()
