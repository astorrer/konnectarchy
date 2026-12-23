"""Explicitly manage individual Tailscale addresses in KDE Connect."""

import ipaddress
import json
import re
from itertools import islice

from gi.repository import GLib

from . import bound
from .bus import (
    BUS_NAME,
    DAEMON_IFACE,
    DAEMON_PATH,
    PROPS_IFACE,
    call,
    get_prop,
    name_has_owner,
    session_bus,
)
from .devices import read_output
from .util import emit, fail, resolve_executable

TAILNET = ipaddress.IPv4Network("100.64.0.0/10")
MAX_PEERS = 128
MAX_TARGETS = 512


def peer_rows(status):
    if not isinstance(status, dict) or status.get("BackendState") != "Running":
        fail("tailnet.stopped")
    peers = status.get("Peer")
    if not isinstance(peers, dict):
        fail("tailnet.unavailable")
    rows = []
    for peer in islice(peers.values(), MAX_PEERS):
        if not isinstance(peer, dict):
            continue
        node = peer.get("ID")
        ips = peer.get("TailscaleIPs")
        if not isinstance(node, str) or not re.fullmatch(r"[A-Za-z0-9_-]{1,64}", node):
            continue
        if not isinstance(ips, list):
            continue
        for ip in ips[:8]:
            if not isinstance(ip, str) or len(ip) > 15:
                continue
            try:
                if ipaddress.IPv4Address(ip) not in TAILNET:
                    continue
            except ValueError:
                continue
            name = peer.get("HostName")
            label = bound.label(name) if isinstance(name, str) else ""
            rows.append(
                {
                    "id": node,
                    "name": re.sub(r"[^a-zA-Z0-9._ -]", "", label).strip()[:64] or ip,
                    "ip": ip,
                    "online": peer.get("Online") is True,
                }
            )
            break
    return rows, len(peers) > MAX_PEERS


def saved_targets(bus):
    targets = get_prop(bus, DAEMON_PATH, DAEMON_IFACE, "customDevices")
    if (
        not isinstance(targets, list)
        or len(targets) > MAX_TARGETS
        or any(not isinstance(t, str) or len(t) > 256 or "\0" in t for t in targets)
    ):
        fail("tailnet.targets")
    return targets


def update_targets(bus, rows, args):
    targets = saved_targets(bus)
    if not args:
        return targets
    if len(args) != 3 or args[0] not in ("add", "remove"):
        fail("tailnet.changed")
    action, node, ip = args
    if not any(row["id"] == node and row["ip"] == ip for row in rows):
        fail("tailnet.changed")
    if (ip in targets) == (action == "add"):
        return targets
    updated = targets + [ip] if action == "add" else [t for t in targets if t != ip]
    if len(updated) > MAX_TARGETS:
        fail("tailnet.targets")
    call(
        bus,
        DAEMON_PATH,
        PROPS_IFACE,
        "Set",
        GLib.Variant(
            "(ssv)", (DAEMON_IFACE, "customDevices", GLib.Variant("as", updated))
        ),
    )
    saved = saved_targets(bus)
    if (ip in saved) != (action == "add"):
        fail("tailnet.targets")
    return saved


def cmd_tailnet(args):
    exe = resolve_executable(("/usr/bin/tailscale", "/usr/local/bin/tailscale"))
    if not exe:
        fail("tailnet.missing")
    try:
        raw = read_output([exe, "status", "--json"], 1 << 20, 4)
        rows, limited = peer_rows(json.loads(raw))
    except (ValueError, OSError, RecursionError):
        fail("tailnet.unavailable")
    try:
        bus = session_bus()
        if not name_has_owner(bus, BUS_NAME):
            fail("tailnet.targets")
        targets = update_targets(bus, rows, args)
    except GLib.Error:
        fail("tailnet.targets")
    for row in rows:
        row["saved"] = row["ip"] in targets
    rows.sort(
        key=lambda row: (not row["saved"], not row["online"], row["name"].lower())
    )
    emit({"ok": True, "peers": rows, "limited": limited})
