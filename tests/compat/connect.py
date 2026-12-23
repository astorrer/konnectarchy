#!/usr/bin/python3
"""Stand in for the helper so the real panel can run without a phone."""
import json
import sys
import time

NOW = int(time.time() * 1000)
PHONE = {
    "id": "a", "name": "Test Phone", "type": "phone", "paired": True, "reachable": True,
    "battery": 76, "charging": True, "networkType": "5G", "networkStrength": 3,
    "hasStorage": True, "hasSms": True, "hasNotifications": True, "hasMpris": True,
    "notificationCount": 2, "smsNotificationCount": 0,
    "media": {
        "hasMedia": True, "title": "Song", "artist": "Artist", "album": "Album",
        "player": "Player", "players": ["Player", "Other"], "position": 62000,
        "length": 229000, "canSeek": True, "volume": 64, "hasVolume": True, "isPlaying": True,
    },
}
MESSAGE = {"id": 1, "threadId": 7, "body": "Your code is 482913", "fromMe": False, "read": 1, "date": NOW}
REPLIES = {
    "conversations": {"conversations": [
        {**MESSAGE, "title": "Alex", "addresses": ["5550123"], "read": 0},
    ]},
    "conversation": {"messages": [MESSAGE, {**MESSAGE, "id": 2, "body": "Thanks", "fromMe": True}]},
    "contacts": {"contacts": [{"name": "Alex", "phone": "5550123", "phones": ["5550123"]}]},
    "notifications": {"notifications": [
        {"id": "1", "title": "Alex", "appName": "Signal", "text": "Seven?", "canReply": True, "dismissable": True},
        {"id": "2", "title": "<b>Review</b>", "appName": "Calendar", "text": "Soon", "dismissable": True},
    ]},
    "tailnet": {"peers": [{"id": "n1", "name": "phone", "ip": "100.64.0.1", "online": True, "saved": False}],
                "limited": False},
}

command = sys.argv[1]
if command == "watch":
    status = {"ok": True, "installed": True, "running": True, "devices": [PHONE], "error": ""}
    print(json.dumps(status), flush=True)
    for _line in sys.stdin:
        print(json.dumps(status), flush=True)
else:
    print(json.dumps({"ok": True, **REPLIES.get(command, {})}))
