#!/usr/bin/python3
import io
import json
import sys
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import connectlib.sms as sms


def tuple_message(mid, thread_id=7, body="hi"):
    return (0, body, [(f"+18015{mid:06d}",)], 1000 + mid, 1, 0, thread_id, mid, 0, [])


class FakeResult:
    def __init__(self, rows):
        self._rows = rows

    def unpack(self):
        return (self._rows,)


class Params:
    def __init__(self, raw):
        self._raw = raw

    def unpack(self):
        return (self._raw,)


class SignalBus:
    def __init__(self, raws):
        self._raws = raws
        self._handler = None

    def signal_subscribe(self, *args):
        self._handler = args[-1]

    def call(self, *args):
        for raw in self._raws:
            self._handler(None, None, None, None, "conversationUpdated", Params(raw))


class SmsTest(unittest.TestCase):
    def setUp(self):
        self._orig = (sms.call, sms.load_contacts)

    def tearDown(self):
        sms.call, sms.load_contacts = self._orig

    def test_inbox_event_reads_cache_without_requesting_another_sync(self):
        with patch.object(sms, "require_device", return_value=("bus", "dev")), \
                patch.object(sms, "active_conversations", return_value=[]) as cache, \
                patch.object(sms, "call") as call, patch.object(sms, "emit") as emit:
            sms.cmd_inbox_cache(["dev"])
            cache.assert_called_once_with("bus", "dev")
            call.assert_not_called()
            emit.assert_called_once_with({"ok": True, "conversations": []})

    def test_conversations_row_cap(self):
        rows_in = [tuple_message(i, thread_id=i) for i in range(sms.MAX_CONVERSATIONS + 40)]
        sms.call = lambda *a, **k: FakeResult(rows_in)
        sms.load_contacts = lambda device_id: []
        rows = sms.active_conversations(None, "dev")
        self.assertEqual(len(rows), sms.MAX_CONVERSATIONS)

    def test_thread_accumulation_cap(self):
        bus = SignalBus([tuple_message(i) for i in range(sms.MAX_THREAD_MESSAGES + 50)])
        sms.load_contacts = lambda device_id: []
        rows = sms.collect_thread(bus, "dev", 7, wait_ms=50)
        self.assertEqual(len(rows), sms.MAX_THREAD_MESSAGES)

    def test_thread_update_still_lands_at_cap(self):
        raws = [tuple_message(i) for i in range(sms.MAX_THREAD_MESSAGES + 10)]
        raws.append(tuple_message(0, body="edited"))
        bus = SignalBus(raws)
        sms.load_contacts = lambda device_id: []
        rows = sms.collect_thread(bus, "dev", 7, wait_ms=50)
        self.assertEqual(len(rows), sms.MAX_THREAD_MESSAGES)
        by_id = {row["id"]: row for row in rows}
        self.assertEqual(by_id[0]["body"], "edited")


class SubmitTest(unittest.TestCase):
    def submit(self, **values):
        data = json.dumps({"device": "dev", "text": "hi\nthere", **values}).encode()
        with patch.object(sys, "stdin", io.TextIOWrapper(io.BytesIO(data))):
            sms.cmd_sms_submit([])

    @patch.object(sms, "cmd_sms_send")
    @patch.object(sms, "cmd_sms_reply")
    def test_destination(self, reply, send):
        self.submit(number="+1 (555) 555-0123")
        send.assert_called_once_with(["dev", "+15555550123", "hi\nthere"])
        reply.assert_not_called()
        self.submit(thread="43")
        reply.assert_called_once_with(["dev", "43", "hi\nthere"])

    @patch.object(sms, "require_device")
    def test_invalid_submission(self, require):
        for args in ({"number": "5555555,5550123"}, {"thread": "-1"}, {"thread": "3", "number": "5550123"},
                     {"thread": "3", "text": "x" * 4097}, {"thread": "3", "text": "x\0y"},
                     {"device": "../dev", "number": "5550123"}):
            with self.assertRaises(SystemExit):
                self.submit(**args)
        require.assert_not_called()

    @patch.object(sms, "require_device", return_value=(None, "dev"))
    @patch.object(sms, "call", side_effect=sms.GLib.Error("timeout"))
    def test_no_retry_on_ambiguous_error(self, call, require):
        for args in ({"thread": "5"}, {"number": "5550123"}):
            with self.assertRaises(SystemExit):
                self.submit(**args)
            call.assert_called_once()
            call.reset_mock()


if __name__ == "__main__":
    unittest.main()
