from __future__ import annotations

import gi

gi.require_version("Gio", "2.0")
from gi.repository import GLib

from . import bound
from .bus import PROPS_IFACE, call, get_prop, plugin_path, unpack_string_list
from .util import emit, fail

MPRIS_IFACE = "org.kde.kdeconnect.device.mprisremote"

MEDIA_ACTIONS = ("Play", "Pause", "PlayPause", "Next", "Previous", "Stop")


def _props(bus, device_id: str) -> dict:
    props = {}
    names = (
        "player",
        "playerList",
        "title",
        "artist",
        "album",
        "isPlaying",
        "position",
        "length",
        "volume",
        "canSeek",
    )
    for name in names:
        props[name] = get_prop(bus, plugin_path(device_id, "mprisremote"), MPRIS_IFACE, name)
    return props


def read_media(bus, device_id: str) -> dict | None:
    props = _props(bus, device_id)
    if not isinstance(props.get("title"), str):
        return None
    players = bound.strings(unpack_string_list(props.get("playerList")), MAX_PLAYERS)
    title = bound.label(props.get("title"))
    artist = bound.label(props.get("artist"))
    album = bound.label(props.get("album"))
    is_playing = props.get("isPlaying") is True
    return {
        "player": bound.label(props.get("player")),
        "players": players,
        "title": title,
        "artist": artist,
        "album": album,
        "isPlaying": is_playing,
        "position": props.get("position") if isinstance(props.get("position"), int) else 0,
        "length": props.get("length") if isinstance(props.get("length"), int) else 0,
        "volume": max(0, min(100, props["volume"])) if type(props.get("volume")) is int else 0,
        "hasVolume": type(props.get("volume")) is int and 0 <= props["volume"] <= 100,
        "canSeek": props.get("canSeek") is True,
        "hasMedia": bool(title or artist or album or is_playing),
    }


def send_action(bus, device_id: str, action: str) -> None:
    call(
        bus,
        plugin_path(device_id, "mprisremote"),
        MPRIS_IFACE,
        "sendAction",
        GLib.Variant("(s)", (action,)),
    )


def _require(args: list[str]) -> tuple:
    from .devices import require_device

    return require_device(args[0] if args else "")


def cmd_media(args: list[str]) -> None:
    bus, device_id = _require(args)
    emit({"ok": True, "media": read_media(bus, device_id)})


def cmd_media_action(args: list[str]) -> None:
    if len(args) < 2:
        fail("Usage: media-action <device-id> <play|pause|toggle|next|previous|stop>")
    action = {
        "play": "Play",
        "pause": "Pause",
        "toggle": "PlayPause",
        "next": "Next",
        "previous": "Previous",
        "stop": "Stop",
    }.get(args[1].lower())
    if action is None:
        fail(f"Unknown media action: {args[1]}")
    bus, device_id = _require(args)
    send_action(bus, device_id, action)
    emit({"ok": True, "action": action})


MAX_PLAYERS = bound.MAX_PLAYERS


def cmd_media_set(args: list[str]) -> None:
    """Adjust only the player the panel displayed when the gesture began."""
    if len(args) != 4 or args[1] not in ("volume", "position", "player"):
        fail("Expected media-set <device> <volume|position|player> <value> <current player>")
    bus, device = _require(args)
    path = plugin_path(device, "mprisremote")
    key, raw, expected = args[1:]
    if get_prop(bus, path, MPRIS_IFACE, "player") != expected:
        fail("The active player changed. Try again.")
    if key == "player":
        players = get_prop(bus, path, MPRIS_IFACE, "playerList", [])
        if not raw or len(raw) > bound.MAX_LABEL_CHARS or not isinstance(players, list) or raw not in players[:MAX_PLAYERS]:
            fail("Player unavailable.")
        value = GLib.Variant("s", raw)
    else:
        if not raw.isascii() or not raw.isdigit() or len(raw) > 10:
            fail("Invalid media value.")
        maximum = 100
        if key == "position":
            maximum = get_prop(bus, path, MPRIS_IFACE, "length")
            if (get_prop(bus, path, MPRIS_IFACE, "canSeek") is not True
                    or type(maximum) is not int or maximum <= 0):
                fail("Seeking is unavailable for this track.")
        if int(raw) > min(maximum, 2147483647):
            fail("Media value out of range.")
        value = GLib.Variant("i", int(raw))
    call(bus, path, PROPS_IFACE, "Set", GLib.Variant("(ssv)", (MPRIS_IFACE, key, value)))
    emit({"ok": True})
