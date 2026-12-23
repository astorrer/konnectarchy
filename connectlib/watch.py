"""Stream bounded status snapshots until the shell closes its input pipe."""
from __future__ import annotations

import os
import sys

from gi.repository import Gio, GLib

from . import bound
from .bus import BUS_NAME, CONV_IFACE, DAEMON_PATH, session_bus
from .daemon import status_payload
from .util import emit


def cmd_watch(_args: list[str]) -> None:
    bus = session_bus()
    loop = GLib.MainLoop()
    pending = False
    notices = False
    inboxes: set[str] = set()

    def snapshot():
        nonlocal pending, notices
        pending = False
        try:
            payload = status_payload()
            payload["notificationsChanged"] = notices
            notices = False
            if inboxes:
                payload["inboxesChanged"] = sorted(inboxes)
                inboxes.clear()
            emit(payload)
            sys.stdout.flush()
        except Exception:
            # Exceptions in GLib callbacks otherwise leave a silent helper alive.
            loop.quit()
            raise
        return GLib.SOURCE_REMOVE

    def schedule():
        nonlocal pending
        if not pending:
            pending = True
            # A fixed window avoids starvation under continuous media updates.
            GLib.timeout_add(600, snapshot)

    def changed(_bus, _sender, path, interface, member, _params):
        nonlocal notices
        if path != DAEMON_PATH and not path.startswith(DAEMON_PATH + "/"):
            return
        if member.lower() in ("positionchanged", "seeked"):
            return
        if interface == CONV_IFACE and member in ("conversationCreated", "conversationUpdated", "conversationRemoved"):
            if len(inboxes) < bound.MAX_DEVICES:
                inboxes.add(bound.ident(path.rsplit("/", 1)[-1]))
        if "/notifications" in path or ".notifications" in interface:
            notices = True
        schedule()

    def requested(fd, condition):
        if condition & (GLib.IO_HUP | GLib.IO_ERR) or not os.read(fd, 4096):
            loop.quit()
            return GLib.SOURCE_REMOVE
        schedule()
        return GLib.SOURCE_CONTINUE

    bus.signal_subscribe(BUS_NAME, None, None, None, None, Gio.DBusSignalFlags.NONE, changed)
    bus.signal_subscribe(
        "org.freedesktop.DBus", "org.freedesktop.DBus", "NameOwnerChanged",
        "/org/freedesktop/DBus", BUS_NAME, Gio.DBusSignalFlags.NONE, lambda *_: schedule(),
    )
    GLib.io_add_watch(0, GLib.PRIORITY_DEFAULT, GLib.IO_IN | GLib.IO_HUP | GLib.IO_ERR, requested)
    snapshot()
    loop.run()
