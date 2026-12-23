# KDE Connect plugins for Omarchy

Reviewed December 22, 2026. Dates below are the author dates of the latest default-branch commits I inspected. A recent commit is a sign of activity, and can be documentation or packaging work. It does not guarantee ongoing support. Each linked revision includes an MIT license.

## Projects using KDE Connect

| Project and revision | Latest commit | Useful example |
| --- | --- | --- |
| [Devices](https://github.com/sceny/omarchy-devices/tree/2d6fe17) | Dec 22 | A persistent Gio bridge follows daemon restarts and batches status changes. Recent work includes safer file copies from mounted devices. |
| [OmaConnect](https://github.com/jitendradara12/omaconnect/tree/171fd19) | Dec 18 | D-Bus event filtering and a Qt 6.12 color fix. |
| [Omarchy Phone](https://github.com/YassineSawahi/omarchy-phone/tree/40ed62f) | Dec 17 | Uses system Python and avoids repeated ADB attempts for an offline phone. |
| [OmaLink](https://github.com/btsouth/omalink/tree/afeab65) | Dec 9 | Diagnostics for Hyprland and file sharing. |
| [ElMeGGa OmaConnect](https://github.com/megga-ernesto/omaconnect/tree/10cfa8b) | Dec 1 | Sharing and media controls. |
| [Omarchy Connect](https://github.com/seb-krz/omarchy-connect/tree/1b1a11c) | Nov 6 | Native bar percentage layout, storage browsing and IPC actions. |
| [Pocket Extended](https://github.com/oidium/omarchy-pocket-extended/tree/b11eb49) | Nov 3 | A shared service with per-monitor UI and drafts. The README calls this a release candidate. |
| [Pocket](https://github.com/oidium/omarchy-pocket/tree/88d4cd7) | Oct 3 | File browsing and theme integration. |
| [Omalink Bar](https://github.com/kasemeyer/omalink-bar/tree/1c3c21d) | Sep 7 | Companion bar for a separate desktop app. |
| [OmaKDEConnect](https://github.com/mintisan/OmaKDEConnect/tree/9e194c4) | Aug 27 | Manual peer addresses and optional Tailscale discovery. |

Three more MIT plugins use alternative implementations of the protocol. [ekollof/omaconnect](https://github.com/ekollof/omaconnect/tree/689e279) (Dec 19) and [omarchy-kcd-plugin](https://github.com/bethropolis/omarchy-kcd-plugin/tree/2748b61) (Dec 5) use kcd. [omarchy-rust-connect](https://github.com/tudisco/omarchy-rust-connect/tree/e1d3f59) (Nov 7) uses rust-connect. Switching backends would require revisiting pairing and feature support.

## Decisions for Konnectarchy

The examples above informed the service lifecycle, signal batching, explicit theme imports, battery label and diagnostics. Konnectarchy keeps kdeconnectd in charge of pairing. The shared worker listens on the session bus and sends bounded status snapshots. Requests to send, reply, dismiss or choose files remain tied to the panel that initiated them.

Phone browsing adapts the mount readiness checks from Pocket Extended and the bounded file-system probes from Devices. See [third-party notices](THIRD_PARTY_NOTICES.md) for source revisions and licenses. The optional Folio companion uses the file manager's own sidebar and Share menu contracts. Opening a phone returns its verified SSHFS mount to Folio, which avoids a dependency on KDE-specific URL handling.

OmaKDEConnect inspired the Tailscale device picker and Pocket Extended informed the draft workflow. Konnectarchy reads local peer status on demand and rechecks the selected peer before saving its address through KDE Connect. Drafts stay in the panel process and are scoped to a phone and thread.

## Further integration ideas

- Add received-file actions that open the configured downloads folder, plus a shortcut to reveal the latest transfer.
- Add per-device call notices and review how they interact with Omarchy's Do Not Disturb mode and KDE Connect's own notifications.
