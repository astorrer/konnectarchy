from __future__ import annotations

import os
import select
import signal
import subprocess
import time
from pathlib import Path

import gi

gi.require_version("Gio", "2.0")
from gi.repository import GLib

from . import bound
from .bus import (
    BUS_NAME,
    DAEMON_IFACE,
    DAEMON_PATH,
    DEVICE_IFACE,
    call,
    device_path,
    get_prop,
    name_has_owner,
    plugin_path,
    session_bus,
    try_call,
    unpack_string_list,
)
from .media import read_media
from .util import emit, fail, resolve_executable

MAX_DEVICES = bound.MAX_DEVICES
MAX_PLUGINS = bound.MAX_PLUGINS
MAX_CLIPBOARD_BYTES = 4 << 20
CLIPBOARD_TIMEOUT = 5
WL_PASTE_CANDIDATES = (
    "/usr/bin/wl-paste",
    "/usr/local/bin/wl-paste",
    "/bin/wl-paste",
)


def device_ids(bus) -> list[str]:
    result = try_call(
        bus,
        DAEMON_PATH,
        DAEMON_IFACE,
        [
            ("devices", GLib.Variant("(b)", (False,))),
            ("devices", None),
        ],
    )
    ids = result.unpack()[0] if result.n_children() else []
    return bound.strings(ids, bound.MAX_DEVICES)


def plugin_names(bus, device_id: str) -> list[str]:
    path = device_path(device_id)
    names = get_prop(bus, path, DEVICE_IFACE, "supportedPlugins", []) or []
    if not names:
        try:
            names = unpack_string_list(call(bus, path, DEVICE_IFACE, "loadedPlugins", None))
        except GLib.Error:
            names = []
    cleaned = []
    for text in bound.strings(names, bound.MAX_PLUGINS):
        if text.startswith("kdeconnect_"):
            text = text.split("_", 1)[-1]
        cleaned.append(text)
    return cleaned


def has_plugin(bus, device_id: str, name: str) -> bool:
    try:
        return bool(
            call(
                bus,
                device_path(device_id),
                DEVICE_IFACE,
                "hasPlugin",
                GLib.Variant("(s)", (name,)),
                "(b)",
            ).unpack()[0]
        )
    except GLib.Error:
        return False


def read_device(bus, device_id: str) -> dict:
    path = device_path(device_id)
    plugins = plugin_names(bus, device_id)
    battery = -1
    charging = False
    charge = get_prop(bus, plugin_path(device_id, "battery"), "org.kde.kdeconnect.device.battery", "charge", None)
    charging_val = get_prop(
        bus,
        plugin_path(device_id, "battery"),
        "org.kde.kdeconnect.device.battery",
        "isCharging",
        None,
    )
    if isinstance(charge, int):
        battery = charge
    if isinstance(charging_val, bool):
        charging = charging_val
    network_type = get_prop(
        bus,
        plugin_path(device_id, "connectivity_report"),
        "org.kde.kdeconnect.device.connectivity_report",
        "cellularNetworkType",
        "",
    )
    network_strength = get_prop(
        bus,
        plugin_path(device_id, "connectivity_report"),
        "org.kde.kdeconnect.device.connectivity_report",
        "cellularNetworkStrength",
        -1,
    )
    counts = _notification_counts(bus, device_id)
    has_mpris = has_plugin(bus, device_id, "kdeconnect_mprisremote") or "mprisremote" in plugins
    media = None
    if has_mpris:
        try:
            media = read_media(bus, device_id)
        except GLib.Error:
            media = None
    return {
        "id": device_id,
        "name": bound.label(get_prop(bus, path, DEVICE_IFACE, "name", device_id) or device_id),
        "type": bound.label(get_prop(bus, path, DEVICE_IFACE, "type", "")),
        "reachable": bool(get_prop(bus, path, DEVICE_IFACE, "isReachable", False)),
        "paired": bool(get_prop(bus, path, DEVICE_IFACE, "isPaired", False)),
        "pairRequested": bool(get_prop(bus, path, DEVICE_IFACE, "isPairRequested", False)),
        "pairRequestedByPeer": bool(get_prop(bus, path, DEVICE_IFACE, "isPairRequestedByPeer", False)),
        "battery": battery,
        "charging": charging,
        "networkType": bound.label(network_type),
        "networkStrength": int(network_strength) if isinstance(network_strength, int) else -1,
        "plugins": plugins,
        "hasStorage": has_plugin(bus, device_id, "kdeconnect_sftp"),
        "hasSms": has_plugin(bus, device_id, "kdeconnect_sms") or "sms" in plugins,
        "hasNotifications": has_plugin(bus, device_id, "kdeconnect_notifications") or "notifications" in plugins,
        "hasMpris": has_mpris,
        "media": media,
        "notificationCount": counts[0],
        "smsNotificationCount": counts[1],
    }


def _notification_counts(bus, device_id: str) -> tuple[int, int]:
    try:
        from .notice import is_sms_notification
        from .notifications import list_notifications

        rows = list_notifications(bus, device_id)
    except GLib.Error:
        return 0, 0
    sms = 0
    for row in rows:
        if is_sms_notification(row):
            sms += 1
    return len(rows), sms


def sort_devices(devices: list[dict]) -> list[dict]:
    def key(device: dict):
        return (
            0 if device.get("reachable") and device.get("paired") else 1,
            0 if device.get("pairRequestedByPeer") else 1,
            0 if device.get("reachable") else 1,
            str(device.get("name") or "").lower(),
        )

    return sorted(devices, key=key)


def require_device(device_id: str) -> tuple:
    if not device_id:
        fail("Missing device id")
    bus = session_bus()
    if not name_has_owner(bus, BUS_NAME):
        fail("KDE Connect is not running")
    return bus, device_id


def cmd_ping(args: list[str]) -> None:
    bus, device_id = require_device(args[0] if args else "")
    try_call(
        bus,
        plugin_path(device_id, "ping"),
        "org.kde.kdeconnect.device.ping",
        [("sendPing", None), ("sendPing", GLib.Variant("(s)", ("Ping from Konnectarchy",)))],
    )
    emit({"ok": True})


def cmd_ring(args: list[str]) -> None:
    bus, device_id = require_device(args[0] if args else "")
    try_call(
        bus,
        plugin_path(device_id, "findmyphone"),
        "org.kde.kdeconnect.device.findmyphone",
        [("ring", None)],
    )
    emit({"ok": True})


def cmd_pair(args: list[str]) -> None:
    bus, device_id = require_device(args[0] if args else "")
    try_call(
        bus,
        device_path(device_id),
        DEVICE_IFACE,
        [("requestPairing", None), ("requestPair", None)],
    )
    emit({"ok": True})


def cmd_unpair(args: list[str]) -> None:
    bus, device_id = require_device(args[0] if args else "")
    call(bus, device_path(device_id), DEVICE_IFACE, "unpair", None)
    emit({"ok": True})


def cmd_accept(args: list[str]) -> None:
    bus, device_id = require_device(args[0] if args else "")
    try_call(
        bus,
        device_path(device_id),
        DEVICE_IFACE,
        [("acceptPairing", None), ("acceptPairingRequest", None)],
    )
    emit({"ok": True})


def cmd_reject(args: list[str]) -> None:
    bus, device_id = require_device(args[0] if args else "")
    try_call(
        bus,
        device_path(device_id),
        DEVICE_IFACE,
        [("rejectPairing", None), ("rejectPairingRequest", None)],
    )
    emit({"ok": True})


def share_files(bus, device_id: str, paths: list[str]) -> list[str]:
    if not 1 <= len(paths) <= 100:
        fail("Select between 1 and 100 files.")
    uris = []
    for raw in paths:
        path = Path(raw).expanduser().absolute()
        if not path.is_file() or not os.access(path, os.R_OK):
            fail("Choose readable files. Folders cannot be sent.")
        uris.append(path.as_uri())
    for sent, uri in enumerate(uris):
        try:
            call(
                bus, plugin_path(device_id, "share"), "org.kde.kdeconnect.device.share",
                "shareUrl", GLib.Variant("(s)", (uri,)),
            )
        except GLib.Error:
            fail(f"KDE Connect accepted {sent} of {len(uris)} files before an error.")
    return uris


def cmd_share_file(args: list[str]) -> None:
    if len(args) < 2:
        fail("Usage: share-file <device-id> <path>...")
    bus, device_id = require_device(args[0])
    uris = share_files(bus, device_id, args[1:])
    emit({"ok": True, "uri": uris[0], "count": len(uris)})


def cmd_share_text(args: list[str]) -> None:
    if len(args) < 2:
        fail("Usage: share-text <device-id> <text>")
    bus, device_id = require_device(args[0])
    text = " ".join(args[1:])
    call(
        bus,
        plugin_path(device_id, "share"),
        "org.kde.kdeconnect.device.share",
        "shareText",
        GLib.Variant("(s)", (text,)),
    )
    emit({"ok": True})


def _wl_paste_path() -> str:
    return resolve_executable(WL_PASTE_CANDIDATES)


def _terminate_group(proc, timeout: float = 2) -> None:
    try:
        os.killpg(proc.pid, signal.SIGTERM)
    except OSError:
        pass
    try:
        proc.wait(timeout=timeout)
    except subprocess.TimeoutExpired:
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except OSError:
            pass
        try:
            proc.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            proc.wait()


def read_output(command: list[str], limit: int, timeout: float) -> bytes:
    proc = subprocess.Popen(
        command,
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )
    deadline = time.monotonic() + timeout
    fd = proc.stdout.fileno()
    os.set_blocking(fd, False)
    chunks: list[bytes] = []
    total = 0
    timed_out = False
    oversized = False
    try:
        while True:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                timed_out = True
                break
            ready, _, _ = select.select([fd], [], [], remaining)
            if not ready:
                timed_out = True
                break
            try:
                chunk = os.read(fd, 4096)
            except OSError:
                continue
            if not chunk:
                break
            total += len(chunk)
            if total > limit:
                oversized = True
                break
            chunks.append(chunk)
        if not timed_out and not oversized:
            try:
                proc.wait(timeout=max(0, deadline - time.monotonic()))
            except subprocess.TimeoutExpired:
                timed_out = True
    finally:
        if timed_out or oversized or proc.returncode is None:
            _terminate_group(proc)
        try:
            proc.stdout.close()
        except OSError:
            pass
    if timed_out:
        raise TimeoutError
    if oversized:
        raise ValueError
    if proc.returncode:
        raise OSError
    return b"".join(chunks)


def cmd_send_clipboard(args: list[str]) -> None:
    bus, device_id = require_device(args[0] if args else "")
    try:
        try_call(
            bus,
            plugin_path(device_id, "clipboard"),
            "org.kde.kdeconnect.device.clipboard",
            [("sendClipboard", None)],
        )
    except GLib.Error:
        exe = _wl_paste_path()
        if not exe:
            fail("wl-paste is not installed")
        try:
            raw = read_output([exe, "--no-newline"], MAX_CLIPBOARD_BYTES, CLIPBOARD_TIMEOUT)
        except TimeoutError:
            fail("Clipboard read timed out")
        except (ValueError, OSError):
            fail("Clipboard read failed")
        text = raw.decode("utf-8", errors="replace").strip()
        if not text:
            fail("Clipboard is empty")
        cmd_share_text([device_id, text])
        return
    emit({"ok": True})
