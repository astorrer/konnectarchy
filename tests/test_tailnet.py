import sys
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import connectlib.tailnet as tn

IP = "100.64.0.9"
PEER = {
    "ID": "node9",
    "TailscaleIPs": ["fd00::1", IP],
    "HostName": "phone",
    "Online": True,
}
STATUS = {"BackendState": "Running", "Peer": {"key": PEER}}


class TestTailnet(unittest.TestCase):
    def test_projection(self):
        rows, limited = tn.peer_rows({**STATUS, "Self": PEER})
        self.assertFalse(limited)
        self.assertEqual(
            rows, [{"id": "node9", "ip": IP, "name": "phone", "online": True}]
        )

    def test_invalid_and_oversize(self):
        peers = {
            i: {**PEER, "TailscaleIPs": ["127.0.0.1", "8.8.8.8", "100.128.0.0"]}
            for i in range(tn.MAX_PEERS)
        }
        peers["last"] = PEER
        self.assertEqual(tn.peer_rows({**STATUS, "Peer": peers}), ([], True))
        peers = {"a": {**PEER, "ID": "bad;name"}, "b": None}
        self.assertEqual(tn.peer_rows({**STATUS, "Peer": peers}), ([], False))

    @patch.object(tn, "call")
    @patch.object(tn, "get_prop")
    def test_edit_preserves_other_entries(self, get, call):
        old = ["desktop.local", "192.168.1.30"]
        for action, before, after in (
            ("add", old, old + [IP]),
            ("remove", old + [IP], old),
        ):
            get.side_effect = [before, after, after]
            args = [action, "node9", IP]
            rows, _ = tn.peer_rows(STATUS)
            self.assertEqual(tn.update_targets(None, rows, args), after)
            self.assertEqual(
                call.call_args.args[4].unpack(),
                (tn.DAEMON_IFACE, "customDevices", after),
            )
            tn.update_targets(None, rows, args)
            call.assert_called_once()
            call.reset_mock()

    @patch.object(tn, "call")
    @patch.object(tn, "get_prop")
    def test_reject_stale_or_unreadable(self, get, call):
        rows, _ = tn.peer_rows(STATUS)
        for targets, node in (
            ([], "other"),
            (None, "node9"),
            (["host"] * 513, "node9"),
        ):
            get.return_value = targets
            with self.assertRaises(SystemExit):
                tn.update_targets(None, rows, ["add", node, IP])
        call.assert_not_called()

    @patch.object(tn, "resolve_executable", return_value="/usr/bin/tailscale")
    @patch.object(tn, "read_output", side_effect=TimeoutError)
    def test_timeout(self, read, resolve):
        with self.assertRaises(SystemExit):
            tn.cmd_tailnet([])
        read.assert_called_once_with(
            ["/usr/bin/tailscale", "status", "--json"], 1 << 20, 4
        )


if __name__ == "__main__":
    unittest.main()
