#!/usr/bin/python3
import sys
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import connectlib.devices as devices
import connectlib.media as media


def props(**overrides):
    base = {
        "player": "player1",
        "playerList": ["player1", "player2"],
        "title": "Song",
        "artist": "Artist",
        "album": "Album",
        "isPlaying": True,
        "position": 30,
        "length": 200,
        "volume": 50,
        "canSeek": True,
    }
    base.update(overrides)
    return base


class MediaTest(unittest.TestCase):
    def setUp(self):
        self._orig_media = (media.get_prop, media.unpack_string_list)
        self._orig_require = devices.require_device

    def tearDown(self):
        media.get_prop, media.unpack_string_list = self._orig_media
        devices.require_device = self._orig_require

    def _patch(self, values):
        media.get_prop = lambda bus, path, iface, name, default=None: values.get(name, default)
        media.unpack_string_list = lambda raw: list(raw or [])

    def test_read_media_playing(self):
        self._patch(props())
        row = media.read_media(None, "d")
        self.assertTrue(row["hasMedia"])
        self.assertTrue(row["isPlaying"])
        self.assertEqual(row["players"], ["player1", "player2"])
        self.assertEqual(row["position"], 30)

    def test_read_media_idle(self):
        self._patch(props(title="", artist="", album="", isPlaying=False))
        row = media.read_media(None, "d")
        self.assertFalse(row["hasMedia"])

    def test_read_media_bad_props(self):
        self._patch({})
        self.assertIsNone(media.read_media(None, "d"))

    def test_read_media_clamps_remote_fields(self):
        from connectlib.util import MAX_LABEL_CHARS

        self._patch(
            props(
                title="t" * 999,
                artist="a" * 999,
                album="b" * 999,
                player="p" * 999,
                playerList=[f"p{i}" for i in range(media.MAX_PLAYERS + 10)],
            )
        )
        row = media.read_media(None, "d")
        self.assertEqual(len(row["title"]), MAX_LABEL_CHARS)
        self.assertEqual(len(row["artist"]), MAX_LABEL_CHARS)
        self.assertEqual(len(row["album"]), MAX_LABEL_CHARS)
        self.assertEqual(len(row["player"]), MAX_LABEL_CHARS)
        self.assertEqual(len(row["players"]), media.MAX_PLAYERS)

    def test_read_media_coerces_defaults(self):
        self._patch(props(position="x", length=None, volume=3.5, canSeek=1))
        row = media.read_media(None, "d")
        self.assertEqual(row["position"], 0)
        self.assertEqual(row["length"], 0)
        self.assertEqual(row["volume"], 0)
        self.assertFalse(row["canSeek"])

    def _run_action(self, args):
        devices.require_device = lambda device_id: (None, device_id)
        sent = []
        media.send_action = lambda bus, device_id, action: sent.append(action)
        media.cmd_media_action(args)
        return sent

    def test_media_properties(self):
        self._patch(props())
        devices.require_device = lambda device_id: (None, device_id)
        with patch.object(media, "call") as call:
            for key, raw, expected in (("volume", "70", 70), ("position", "180", 180), ("player", "player2", "player2")):
                media.cmd_media_set(["d", key, raw, "player1"])
                self.assertEqual(call.call_args.args[2:4], (media.PROPS_IFACE, "Set"))
                self.assertEqual(call.call_args.args[4].unpack(), (media.MPRIS_IFACE, key, expected))

    def test_media_rejects_bad_or_stale_controls(self):
        self._patch(props())
        devices.require_device = lambda device_id: (None, device_id)
        with patch.object(media, "call") as call:
            for key, value, player in (
                ("volume", "101", "player1"), ("volume", "-1", "player1"),
                ("player", "missing", "player1"), ("position", "201", "player1"),
                ("volume", "50", "player2"), ("position", "invalid", "player1"),
            ):
                with self.assertRaises(SystemExit):
                    media.cmd_media_set(["d", key, value, player])
            self._patch(props(canSeek=False))
            with self.assertRaises(SystemExit):
                media.cmd_media_set(["d", "position", "50", "player1"])
            call.assert_not_called()

    def test_action_mapping(self):
        for word, mpris in (
            ("play", "Play"),
            ("pause", "Pause"),
            ("toggle", "PlayPause"),
            ("next", "Next"),
            ("previous", "Previous"),
            ("stop", "Stop"),
        ):
            self.assertEqual(self._run_action(["d", word]), [mpris])

    def test_action_rejects_unknown(self):
        with self.assertRaises(SystemExit):
            devices.require_device = lambda device_id: (None, device_id)
            media.cmd_media_action(["d", "rewind"])


if __name__ == "__main__":
    unittest.main()
