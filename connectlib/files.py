"""Storage and Folio integration. See THIRD_PARTY_NOTICES.md for MIT credits."""
from __future__ import annotations

import os
import re
import subprocess
import time

from gi.repository import GLib

from . import bound
from .bus import (
    BUS_NAME,
    DEVICE_IFACE,
    call,
    device_path,
    get_prop,
    name_has_owner,
    plugin_path,
    session_bus,
)
from .devices import device_ids, has_plugin, require_device, share_files
from .util import emit, fail

SFTP = DEVICE_IFACE + ".sftp"


def online(bus, device):
    if not re.fullmatch(r"[A-Za-z0-9_]{1,64}", device):
        return False
    path = device_path(device)
    return all(get_prop(bus, path, DEVICE_IFACE, prop, False) is True for prop in ("isPaired", "isReachable"))


def mount_ready(point):
    # Adapted from Sceny's mount_up. A stale SSHFS can hang even a stat.
    if not point.startswith("/") or os.path.normpath(point) != point or point.startswith("//") or point == "/":
        return False
    try:
        for cmd in (
            ["/usr/bin/findmnt", "-n", "-t", "fuse.sshfs", "--mountpoint", point],
            ["/usr/bin/stat", "-c", "%i", "--", point],
        ):
            if subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=3).returncode:
                return False
    except (OSError, subprocess.TimeoutExpired):
        return False
    return True


def mount_phone(device):
    # Adapted from Pocket Extended's Bridge.mount and wait_for_mount.
    bus, device = require_device(device)
    if not online(bus, device):
        fail("Phone disconnected. Reconnect and try again.")
    if not os.access("/usr/bin/sshfs", os.X_OK):
        fail("To browse phone storage, run omarchy pkg add sshfs in a terminal.")
    if not has_plugin(bus, device, "kdeconnect_sftp"):
        fail("Enable filesystem access in KDE Connect on the phone.")
    path = plugin_path(device, "sftp")
    if not call(bus, path, SFTP, "mountAndWait", timeout_ms=25000).unpack()[0]:
        error = call(bus, path, SFTP, "getMountError").unpack()[0]
        fail(bound.label(error) or "Allow file browsing on the phone and try again.")
    point = call(bus, path, SFTP, "mountPoint").unpack()[0]
    if not isinstance(point, str) or not point or len(point) > 4096:
        fail("Invalid phone mount point.")
    # KDE Connect can report success when sshfs starts, before the mount exists.
    deadline = time.monotonic() + 5
    while not mount_ready(point):
        if time.monotonic() >= deadline:
            fail("Phone storage did not become ready. Check the phone's shared folders.")
        time.sleep(0.25)
    if not online(bus, device):
        fail("Phone disconnected while mounting storage.")
    # Open the verified mount itself so all shares are reachable. No paths
    # supplied by a remote directory listing are passed to the file manager.
    return point


def cmd_browse(args):
    point = mount_phone(args[0] if args else "")
    try:
        subprocess.Popen(
            ["/usr/bin/xdg-open", point], start_new_session=True,
            stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        )
    except OSError:
        fail("Could not start the default file manager.")
    emit({"ok": True})


def folio_items():
    bus = session_bus()
    if not name_has_owner(bus, BUS_NAME):
        return []
    items = []
    for device in device_ids(bus):
        if not online(bus, device) or not has_plugin(bus, device, "kdeconnect_share"):
            continue
        name = bound.label(get_prop(bus, device_path(device), DEVICE_IFACE, "name", ""))
        name = " ".join(name.split()).replace("<", "‹").replace(">", "›") or "Phone"
        item = {"id": device, "name": name, "icon": "peer"}
        if has_plugin(bus, device, "kdeconnect_sftp"):
            item["open"] = {"run": ["./phone", "browse", device]}
        items.append(item)
    names = [item["name"] for item in items]
    for item in items:
        if names.count(item["name"]) > 1:
            item["name"] += " · " + item["id"][-6:]
    return items


def cmd_folio(args):
    try:
        if args == ["devices"]:
            emit({"items": folio_items()})
        elif len(args) == 2 and args[0] == "browse":
            emit({"path": mount_phone(args[1])})
        elif len(args) > 1 and args[0] == "send":
            device = os.environ.get("FOLIO_TARGET", "")
            bus, device = require_device(device)
            if not online(bus, device) or not has_plugin(bus, device, "kdeconnect_share"):
                fail("The selected phone is no longer available.")
            share_files(bus, device, args[1:])
            emit({"notice": "Files handed to KDE Connect."})
        else:
            fail("Missing Folio action or files.")
    except GLib.Error:
        fail("KDE Connect could not complete the request.")
