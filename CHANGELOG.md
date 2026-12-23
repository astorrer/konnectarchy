# Changelog

## 1.7.4

Setup no longer overwrites a KDE Connect autostart entry it didn't write, including one linked from your dotfiles. It leaves the file alone and says so.

## 1.7.3

Offer to open KDE Connect's ports when Omarchy's firewall blocks them. Setup shows the commands and asks first, and the panel offers the same step while no phone is connected. New installs of 1.7.0 through 1.7.2 left the ports closed.

## 1.7.2

Restore the Omarchy-style home panel: the hero with rotating status messages, section headings, compact device rows and bordered buttons. Refresh and Settings move to the footer, which the arrow keys can reach. Correct the tablet icon.

## 1.7.1

Compact Settings into a single list with separate sections for preferences, integrations and unpairing.

## 1.7.0

- Add or remove individual Tailscale peer addresses in Settings. Each change requires confirmation.
- Choose a contact’s specific number, write multiline texts and resume in-memory drafts. Keep unconfirmed messages for review and avoid retrying ambiguous sends.
- Pass SMS submissions over standard input and leave firewall configuration to the user during setup.

## 1.6.3

Remove the leading playback icon. Click the underlined player name beneath the track title to switch sources.

## 1.6.2

Restore round notification and unread dots while keeping the action icons plain and contact initials square.

## 1.6.1

Use plain action icons, square contact initials and square status indicators. Tighten the spacing between action rows.

## 1.6.0

- Put the selected phone, charge level and connection details at the top. Group daily actions together and move Unpair to Settings.
- Preview three notifications on demand with inline reply and dismiss shortcuts. Previews close when you leave the panel or change devices.
- Compose directly from the panel, search the SMS inbox, and update the open inbox from KDE Connect conversation events.
- Show media progress and volume with draggable controls, keyboard shortcuts and player switching.

## 1.5.0

- Browse phone storage from the panel or the optional Folio sidebar. Send selected files directly from Folio's Share menu.
- Correct the D-Bus reply type used to check available KDE Connect features and validate file batches before sending.
- Share one event-driven KDE Connect status monitor across displays. The default periodic check changes from 8 to 60 seconds. Explicit settings are preserved.
- Add an optional battery percentage on horizontal bars and Omarchy shell commands for messages, notifications, settings and diagnostics.
- Keep the selected device when the list reorders. Clear inbox data when switching phones and ignore late responses from the previous phone.
- Fix queued inbox reads, refresh interval controls and Qt 6.12 color resolution. Respect the shell animation setting and display phone text as plain text.

## 1.4.2

Dismiss all stays at the top of the notification list, so it is never below the last row. Each notification has a dismiss button; `d` still dismisses the highlighted one.

## 1.4.1

Contact reads are now bound to the exact scanned vCard entry, closing a scan-to-read race. `bound.scan_dir` captures device/inode/owner/size for every entry, and the new `bound.read_scanned` re-opens the leaf relative to a directory descriptor (`O_DIRECTORY|O_NOFOLLOW`), refuses anything that is not the scanned regular file (`fstat` must match the entry's device/inode, owner, and size), and only then performs the budgeted descriptor read. A scanned vCard replaced by a symlink — or any other file — before the read can no longer redirect it; regression tests swap a scanned card for a symlink and prove the target is never opened. `bound.read_file` applies the same leaf-open flags for any path-based caller.

## 1.4.0

All remote-input caps are consolidated into one trust boundary, `connectlib/bound.py`. Every string, id, number, list, and byte buffer from the paired phone (device ids and props, notifications, conversations, SMS threads, media metadata, vCard files, attachment thumbnails) now passes through small bounded readers — `text`, `label`, `ident`, `num`, `flag`, `strings`, `mapping`, `Budget`, `scan_dir`, `read_file`, `b64_decode` — with every cap defined in one file, instead of ad-hoc `clamp_*` calls at each parse site. Output is byte-for-byte unchanged.

## 1.3.6

Every subprocess spawn in `connectlib/` now resolves its binary only from an explicit absolute-path candidate list via `util.resolve_executable` — no `shutil.which` or bare PATH lookup remains for `kdeconnectd`, `pkill`, `kdeconnect-sms`, or `wl-paste`. The whole remote-input pipeline (enumerate -> stat -> read -> parse -> cache -> emit) is audited stage-by-stage per the checklist in `AGENTS.md`, with emission, device, notification, conversation, thread, contact, attachment, and thumbnail caps enforced at the earliest enumeration step, not after materialization.

## 1.3.5

Contact discovery no longer materializes the whole vCard directory. It scans incrementally with a hard entry budget (2048 entries) before the 512-contact and 8 MiB read limits apply, and refuses to follow symlinks, so a bloated or hostile synced contact directory cannot burn CPU or memory enumerating files it will never read. The clipboard fallback now launches a trusted `wl-paste` from a fixed candidate list, in a fresh process group with nonblocking descriptor reads under one absolute 5 second deadline, and TERM-then-KILLs and reaps the entire group, so a stalled or forking clipboard producer can no longer extend the read past the deadline or leak a pipe-holding descendant.

## 1.3.4

The clipboard fallback reads `wl-paste` incrementally under a 4 MiB budget and a 5 second deadline, killing and reaping the process as soon as either is crossed, so a stalled or hostile clipboard producer cannot force an unbounded buffer. Device and notification ids are sanitized on the way into D-Bus object paths, the contacts directory, and the SMS-app subprocess, so traversal characters in a malicious id can no longer redirect a read or a call.

## 1.3.3

Every remote field is now bounded at the trust boundary, not just attachment thumbnails. SMS bodies, addresses, contact names, notification text, media metadata, device names, and D-Bus error strings are clamped per field; conversation lists, thread history, notification ids, addresses, and player lists are capped per response; vCards are read through a per-file cap; and the helper refuses to emit a JSON response over 4 MiB, so a hostile paired device or bus peer cannot exhaust the panel process.

## 1.3.2

Attachment thumbnails are now bounded before decode: base64 is validated strictly, capped per thumbnail and per message, and attachment counts are capped, so a hostile payload cannot exhaust memory or disk. Thumbnails are published through an exclusive temporary file and atomically renamed into place, so a planted symlink can no longer redirect the write.

## 1.3.1

`AGENTS.md` no longer ships with the plugin. It is untracked and ignored, so coding-agent instructions stay out of the tree that `omarchy plugin add` installs.

## 1.3.0

Renamed the project to Konnectarchy and the plugin id to `io.github.astorrer.konnectarchy`; old installs must be removed and the plugin re-added. Thumbnails now cache under `~/.cache/konnectarchy/`. Media control via the KDE Connect mprisremote plugin: when the phone is playing something, the panel shows a Now playing section with track, artist, and album, plus previous, play/pause, and next buttons. It disappears when nothing is playing. `t` toggles play/pause; `[` and `]` skip. `setup.sh uninstall` still removes the pre-rename autostart file.

## 1.2.21

Inbox highlight stays on the footer tools when conversations load. Compose will not send a contact name as a phone number, and a late thread fetch cannot overwrite the open chat.

## 1.2.20

Composing to someone prefers their 1:1 thread over a group they are in. Quality sweep: drop a dead icon helper and keep the SMS-app name lists in lockstep.

## 1.2.19

Message bubbles are not click targets. Only a copy chip is.

## 1.2.18

Picking a contact who already has a thread opens that thread instead of a blank compose.

## 1.2.17

New message searches synced contacts by name. A number still works if you need it.

## 1.2.16

New message and SMS app stay at the bottom of the inbox, like the reply field in a thread.

## 1.2.15

New message and SMS app sit side by side in the inbox. Left and right walk those two; down enters the list.

## 1.2.14

Clicking the phone opens the KDE Connect app.

## 1.2.13

Settings labels say a little more without filling the row.

## 1.2.12

Shorter settings labels so they fit next to the toggle.

## 1.2.11

Inbox and notification titles sit on the right, across from the back button.

## 1.2.10

The bar badge and Notifications count ignore SMS when those rows are hidden from the list.

## 1.2.9

Settings toggles flip when you click the row. The switch no longer fights the highlight for the click.

## 1.2.8

SMS is hidden from the notification list by default. It still lives in Messages. A setting brings those rows back.

## 1.2.7

Back, new message, and dismiss-all are framed buttons. A rule sits under the header and above the reply field.

## 1.2.6

Unpair asks Cancel / Unpair in the panel before dropping the phone. Cancel is selected first.

## 1.2.5

Sending the same text twice no longer knocks the first optimistic line off the thread. Copy chips share one component. A ping or file share in flight no longer drops the next action.

## 1.2.4

Copy a 2FA code or an http(s) link from a message or notification. Click the chip, or press `y`. Links are copied, not opened. The rest of the message stays put.

## 1.2.3

Going back to the inbox or the notification list jumps to the top, where the recent items are.

## 1.2.2

Keep a just-sent message on screen until the phone actually returns it. A refresh that lands too early no longer deletes it.

## 1.2.1

Sending a reply shows it in the thread immediately, then syncs with the phone. Reloading the thread is no longer required.

## 1.2.0

SMS threads show image thumbnails and file chips for attachments. Inbox previews say Photo or the file name when there is no text.

## 1.1.3

Up and down in the inbox and in a thread follow the highlight inside that list. The reply field stays put.

## 1.1.2

Arrow keys walk the button pad in two dimensions. Enter activates; Esc goes back.

## 1.1.1

Threads keep Inbox at the top and the reply field at the bottom. Only the messages scroll. Esc from the reply field returns to the inbox.

## 1.1.0

Control pad for notifications, messages, ping, ring, clipboard, and file share. Settings live in the panel. Hero line reports battery, notifications, and radio with a bit of personality. Footer shows the version and opens the project page.

## 1.0.0

Publish polish. Enter on a device opens the first action. Refresh reloads the open inbox. Dismiss-all sits at the bottom of the notification list. Optional bar badge for phone notifications.

## 0.4.0

Notification feed from the phone's KDE Connect notifications plugin.

- List active notifications in the panel (`n`, or Notifications)
- Dismiss one (`d`) or all
- Reply when the phone exposes a reply id
- Badge the bar icon while any are waiting

Desktop popups from `kdeconnectd` still appear; this is the inbox after they vanish.

## 0.3.0

Freeze of the current phone panel: pairing, ping, ring, clipboard, file share, SMS, and contact names from synced vCards.

- Look up SMS titles from `~/.local/share/kpeoplevcard/kdeconnect-<device>/`
- Split the Python helper into `connectlib/`
- Add `./tests/run`, manifest/message tests, and GitHub Actions
- Document install, Contacts permission, and what `plugin remove` does not undo
- `setup.sh uninstall` removes only the Connect autostart file

Not in 0.3: notification feed, remote input, media.

## 0.2.5

Theme-colored SMS bubbles, keyboard list follow, newest-first threads.

## 0.2.0

SMS inbox, threads, and send.

## 0.1.0

First bar widget: pair, ping, ring, clipboard, file share.
