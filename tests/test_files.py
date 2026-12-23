import io
import json
import os
import subprocess
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from connectlib import devices, files


class FileTest(unittest.TestCase):
    @patch("connectlib.files.subprocess.run")
    def test_mount_needs_sshfs_and_responsive_storage(self, run):
        run.return_value.returncode = 0
        for point in ["/", "//", "", "../../phone", "/tmp/../home"]:
            self.assertFalse(files.mount_ready(point))
        run.assert_not_called()
        self.assertTrue(files.mount_ready("/tmp/phone storage"))
        self.assertIn("fuse.sshfs", run.call_args_list[0].args[0])
        self.assertEqual(run.call_args_list[1].args[0][0], "/usr/bin/stat")
        run.side_effect = subprocess.TimeoutExpired("stat", 3)
        self.assertFalse(files.mount_ready("/tmp/phone storage"))

    @patch("connectlib.files.require_device", return_value=("bus", "dev"))
    @patch("connectlib.files.os.access", return_value=True)
    @patch("connectlib.files.online", return_value=True)
    @patch("connectlib.files.has_plugin", return_value=True)
    @patch("connectlib.files.time.sleep")
    @patch("connectlib.files.mount_ready", side_effect=[False, True])
    @patch("connectlib.files.call")
    def test_mount_waits_for_kernel_and_returns_folio_path(self, call, ready, sleep, *_):
        call.side_effect = [Mock(unpack=lambda: (True,)), Mock(unpack=lambda: ("/mnt/phone",))]
        with redirect_stdout(io.StringIO()) as output:
            files.cmd_folio(["browse", "dev"])
        self.assertEqual(json.loads(output.getvalue()), {"path": "/mnt/phone"})
        self.assertEqual(ready.call_count, 2)
        sleep.assert_called_once()

    @patch("connectlib.files.require_device", return_value=("bus", "dev"))
    @patch("connectlib.files.online", return_value=False)
    @patch("connectlib.files.share_files")
    @patch("connectlib.files.call")
    def test_disconnected_target_never_falls_back(self, call, share, *_):
        for args in [["send", "/a"], ["browse", "dev"]]:
            with self.assertRaises(SystemExit), redirect_stdout(io.StringIO()):
                files.cmd_folio(args)
        share.assert_not_called()
        call.assert_not_called()

    @patch("connectlib.files.session_bus")
    @patch("connectlib.files.name_has_owner", return_value=True)
    @patch("connectlib.files.device_ids", return_value=["dev1", "dev2", "offline"])
    @patch("connectlib.files.online", side_effect=[True, True, False])
    @patch("connectlib.files.has_plugin", return_value=True)
    @patch("connectlib.files.get_prop", return_value="<img src='x'>\nPhone")
    def test_folio_only_offers_connected_distinct_targets(self, *_):
        items = files.folio_items()
        self.assertEqual([item["id"] for item in items], ["dev1", "dev2"])
        self.assertNotEqual(items[0]["name"], items[1]["name"])
        self.assertNotIn("<", items[0]["name"])
        self.assertEqual(items[1]["open"]["run"], ["./phone", "browse", "dev2"])

    @patch("connectlib.devices.call")
    def test_validate_whole_batch_before_sending(self, call):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "a # $ ' file "
            path.touch()
            for bad in [[str(path), tmp], [str(path)] * 101]:
                with self.assertRaises(SystemExit), redirect_stdout(io.StringIO()):
                    devices.share_files("bus", "dev", bad)
            call.assert_not_called()
            devices.share_files("bus", "dev", [str(path)])
            self.assertEqual(call.call_args.args[-1].unpack(), (path.as_uri(),))

    @patch("connectlib.files.require_device")
    @patch("connectlib.files.online", return_value=True)
    @patch("connectlib.files.has_plugin", return_value=True)
    @patch("connectlib.files.share_files")
    def test_folio_routes_selected_files(self, share, _plugin, _online, require):
        require.side_effect = lambda device: ("bus", device)
        with patch.dict(os.environ, FOLIO_TARGET="dev2"), redirect_stdout(io.StringIO()):
            files.cmd_folio(["send", "/one", "/two"])
        share.assert_called_once_with("bus", "dev2", ["/one", "/two"])


if __name__ == "__main__":
    unittest.main()
