# Konnectarchy

Pair a phone to the Omarchy bar over the KDE Connect protocol. Notifications, SMS, media, ping, ring, clipboard, and file share live in the panel. Pairing still uses `kdeconnectd`.

![Konnectarchy panel under the Omarchy bar with a text conversation behind it, shown with sample data](preview.png)

It follows your Omarchy theme.

![The Konnectarchy panel in Tokyo Night, Everforest, Catppuccin and Rosé Pine](panel.png)

## Install

```sh
omarchy plugin add https://github.com/astorrer/konnectarchy.git --enable
```

Click **Install Konnectarchy** in the panel. That installs `kdeconnect`, starts the daemon, and enables autostart. If you already have your own KDE Connect autostart entry, it is left as it is.

Omarchy's firewall blocks incoming connections, and KDE Connect needs them on ports 1714-1764. If those ports are closed, setup shows these commands and asks before running them:

```sh
sudo ufw allow 1714:1764/tcp comment 'KDE Connect'
sudo ufw allow 1714:1764/udp comment 'KDE Connect'
```

If you say no, the panel keeps an **Open KDE Connect ports** button while no phone is connected. To undo the rules, run `sudo ufw delete allow 1714:1764/tcp` and the same for `udp`.

On the phone, install **KDE Connect**, join the same Wi-Fi, and pair from the panel.

For names in SMS: KDE Connect → this computer → **Contacts**. Grant permission and allow copying the address book.

## Use

- Left click opens the panel. Right click refreshes. Middle click pings the phone.
- Click a phone to select it. Click the selected phone to open KDE Connect. With the device row highlighted, Left and Right switch devices and Down moves to actions.
- The line under the title rotates through battery, notification and network status while a phone is connected.
- Select **Preview notifications** to see up to three recent alerts with reply and dismiss actions when supported. Closing the panel, leaving the home screen or changing devices hides previews.
- **New text** starts a message directly. In Messages, press `/` to search names, phone numbers and the latest text in each conversation. Use Up and Down to choose a match, Enter to open it, or Esc to clear the search.
- The open inbox listens for conversation changes and reads updated summaries from KDE Connect’s local cache. A burst can contain multiple messages in one thread. Press `r` to fetch the thread again.
- Picture messages show a thumbnail; other attachments show as a chip.
- Choose a specific number from synced contacts or type a full number. New messages always go to that number. Open a group thread to reply to the group.
- **Enter** sends and **Shift+Enter** starts a new line. Up to 12 drafts stay in memory per panel, keyed by phone and conversation, including one new-message draft per phone. Restarting the shell clears them.
- The panel passes the number and message to the helper over standard input. It clears a draft when KDE Connect accepts the request. Delivery can still fail on the phone. If submission is unconfirmed, check the phone before retrying.
- 2FA codes and http(s) links get a copy chip. They are copied, never opened.
- Notifications, messages, ping, ring, clipboard, and file share are in the panel.
- In Notifications, dismiss one with the row button or `d`. Dismiss all stays at the top.
- The player shows the current track and transport buttons. Drag the timeline to seek, use the volume slider, or click the underlined player name to cycle through available players. Controls depend on the phone app.
- Desktop popups from KDE Connect still appear. The panel keeps the ones that are still on the phone.

Keys inside the panel:

- Arrows or `h` `j` `k` `l` move the highlight, including left/right on the button pad.
- Enter activates. Esc goes back.
- `n` notifications · `m` messages · `d` dismiss · `y` copy code or link · `p` ping · `f` ring · `c` clipboard · `s` send files · `b` browse phone · `t` play/pause · `[` previous · `]` next · `r` refresh · `,` settings

From the home screen, `w` starts a text, `v` toggles previews, `+` and `-` change volume by five points, and `<` and `>` seek ten seconds. The gear at the bottom opens settings, where you can unpair the selected device or click the version to open the project page.

## Files and phone storage

Use **Send files** to select up to 100 local files. Konnectarchy checks the entire selection before asking KDE Connect to send it. The destination stays fixed even if another phone connects.

For **Browse**, enable filesystem access in the phone's KDE Connect settings and grant access to the folders you want to share. Install the optional desktop dependency with `omarchy pkg add sshfs`. Choose **Browse** or press `b` to open the phone's mounted storage in your default file manager. The plugin mounts storage only when you ask.

### Tailscale

With Tailscale running on both devices, open **Settings → Tailscale devices**. Check the name and IPv4 address, then select **Add** and confirm. KDE Connect saves the address for discovery across networks. Pair in KDE Connect as usual. **Remove** forgets that address without unpairing. This list also includes addresses added in KDE Connect itself.

The panel reads local `tailscale status --json` on opening, refresh and confirmation. It shows up to 128 peers and checks the peer ID and address again before saving. Online status refers to Tailscale. KDE Connect still needs to be running and reachable under your network policy. The plugin leaves Tailscale settings, access rules and firewall configuration alone.

### Folio integration

Enable **Settings → Add KDE Connect to Folio** and press **F5** in Files. This installs a small launcher in your user Folio plugin directory.

- Right-click one or more files and choose **Share → Send to Phone → device name**. Selecting the device starts the transfer.
- Click a phone in the **KDE Connect** sidebar section to browse when storage access is available. Sending works without SSHFS.
- Folio checks for connected, paired sharing targets locally every 30 seconds. Press **F5** to refresh sooner.

Turning off the setting removes the companion. You can also run `./setup.sh folio` or `./setup.sh remove-folio` from the plugin directory. The launcher uses the plugin at its installed path, so reinstall the companion if you move the plugin.

## Omarchy shortcuts

Use these commands in a terminal or as the command for an Omarchy keybinding. The inbox shortcuts use the first connected, paired device in the panel. When none is connected, they open the panel so you can check pairing.

```sh
omarchy shell io.github.astorrer.konnectarchy toggle
omarchy shell io.github.astorrer.konnectarchy messages
omarchy shell io.github.astorrer.konnectarchy compose
omarchy shell io.github.astorrer.konnectarchy notifications
omarchy shell io.github.astorrer.konnectarchy browseFiles
omarchy shell io.github.astorrer.konnectarchy openSettings
omarchy shell io.github.astorrer.konnectarchy refresh
omarchy shell io.github.astorrer.konnectarchy diagnostics
```

Diagnostics reports the plugin version, monitor and daemon state, refresh interval and available phone features. It omits device names, IDs, message contents and raw errors.

## Settings

Open the gear to adjust the notification badge, hide the bar icon when disconnected, hide SMS notices, show battery on horizontal bars, or change the refresh interval (3–120 seconds, default 60).

Folio and Tailscale appear together below these preferences. **Unpair selected device** appears separately when the selected device is paired.

Omarchy runs one status monitor across all displays while the plugin is enabled. It listens for KDE Connect changes on the local session bus, groups events over 600 ms and periodically checks for missed updates. The notification list updates while you read it. Each display keeps its own inbox and draft state.

See the [plugin comparison and integration notes](INTEGRATIONS.md) and [third-party notices](THIRD_PARTY_NOTICES.md) for upstream projects and licenses.

## Remove

To remove the optional Folio companion and the autostart file this plugin wrote, run this step **before** removing the plugin.

```sh
~/.config/omarchy/plugins/io.github.astorrer.konnectarchy/setup.sh uninstall
```

Then remove the plugin.

```sh
omarchy plugin remove io.github.astorrer.konnectarchy
```

The `kdeconnect` package, any ufw rules, and synced contacts stay unless you remove them yourself.
