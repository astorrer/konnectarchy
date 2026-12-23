#!/bin/bash
# Install kdeconnect, open the discovery ports, start the daemon, and autostart it.
# `setup.sh uninstall` only undoes Konnectarchy-owned files. It does not remove kdeconnect.

set -euo pipefail

AUTOSTART="$HOME/.config/autostart/kdeconnectd.desktop"
AUTOSTART_MARK="Phone connect daemon for Konnectarchy"
LEGACY_AUTOSTART_MARK="Phone connect daemon for Connect"

PLUGIN_DIR=$(cd -- "$(dirname -- "$0")" && pwd -P)
FOLIO_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/folio/plugins/konnectarchy"
FOLIO_MARK="# Managed by io.github.astorrer.konnectarchy"

owned_folio() {
  [[ ! -L $FOLIO_DIR && -f $FOLIO_DIR/phone && ! -L $FOLIO_DIR/phone ]] &&
    grep -Fxq "$FOLIO_MARK" "$FOLIO_DIR/phone"
}

install_folio() (
  umask 077
  if [[ -e $FOLIO_DIR || -L $FOLIO_DIR ]]; then
    owned_folio || { echo "An unrelated Folio plugin already exists at $FOLIO_DIR" >&2; exit 1; }
  else
    mkdir -p -- "$FOLIO_DIR"
  fi
  # Replacing our own files keeps Folio's launcher pointed at this checkout.
  tmp=$(mktemp -d "$FOLIO_DIR/.install.XXXXXX")
  trap 'rm -f "$tmp/phone" "$tmp/manifest.json"; rmdir "$tmp"' EXIT
  {
    echo '#!/bin/bash'
    echo "$FOLIO_MARK"
    printf 'exec /usr/bin/python3 %q folio "$@"\n' "$PLUGIN_DIR/connect.py"
  } > "$tmp/phone"
  chmod 700 "$tmp/phone"
  install -m 600 "$PLUGIN_DIR/folio.json" "$tmp/manifest.json"
  mv -fT "$tmp/phone" "$FOLIO_DIR/phone"
  mv -fT "$tmp/manifest.json" "$FOLIO_DIR/manifest.json"
  echo "Konnectarchy installed for Folio. Press F5 in Files."
)

remove_folio() {
  if owned_folio; then
    rm -f -- "$FOLIO_DIR/manifest.json" "$FOLIO_DIR/phone"
    rmdir -- "$FOLIO_DIR" 2>/dev/null || true
    echo "Removed Konnectarchy from Folio. Press F5 in Files."
  fi
}

case ${1:-} in
  folio-status) owned_folio && [[ -f $FOLIO_DIR/manifest.json ]]; exit $? ;;
  folio) install_folio; exit 0 ;;
  remove-folio) remove_folio; exit 0 ;;
  uninstall|"") ;;
  *) echo "Usage: setup.sh [folio|folio-status|remove-folio|uninstall]" >&2; exit 2 ;;
esac

owned_autostart() {
  [[ -f $AUTOSTART ]] || return 1
  grep -q "$AUTOSTART_MARK" "$AUTOSTART" || grep -q "$LEGACY_AUTOSTART_MARK" "$AUTOSTART"
}

uninstall() {
  remove_folio
  if owned_autostart; then
    rm -f "$AUTOSTART"
    echo "Removed $AUTOSTART"
  else
    echo "No Konnectarchy autostart entry found."
  fi
  echo
  echo "Left in place (shared, or yours to decide):"
  echo "  - the kdeconnect package"
  echo "  - ufw rules for 1714-1764, if they were added"
  echo "  - ~/.local/share/kpeoplevcard/kdeconnect-* (synced contacts)"
  echo
  echo "Remove the plugin with:"
  echo "  omarchy plugin remove io.github.astorrer.konnectarchy"
}

if [[ ${1:-} == uninstall ]]; then
  uninstall
  exit 0
fi

echo "Installing KDE Connect..."
omarchy-pkg-add kdeconnect

DAEMON=""
for candidate in /usr/lib/kdeconnectd /usr/libexec/kdeconnectd /usr/bin/kdeconnectd; do
  if [[ -x $candidate ]]; then
    DAEMON=$candidate
    break
  fi
done

if [[ -z $DAEMON ]]; then
  echo "kdeconnect installed, but kdeconnectd was not found." >&2
  exit 1
fi

echo "Opening ports 1714-1764 (TCP/UDP) if ufw is active..."
if command -v ufw >/dev/null && sudo ufw status 2>/dev/null | grep -qi '^Status: active'; then
  sudo ufw allow 1714:1764/tcp comment 'KDE Connect' || true
  sudo ufw allow 1714:1764/udp comment 'KDE Connect' || true
else
  echo "ufw is not active; skipped firewall rules."
fi

mkdir -p "$HOME/.config/autostart"
cat > "$AUTOSTART" <<EOF
[Desktop Entry]
Type=Application
Name=KDE Connect
Comment=$AUTOSTART_MARK
Exec=$DAEMON
Terminal=false
X-GNOME-Autostart-enabled=true
EOF

if ! pgrep -u "$USER" -x kdeconnectd >/dev/null; then
  echo "Starting kdeconnectd..."
  setsid "$DAEMON" >/dev/null 2>&1 &
fi

echo
echo "Konnectarchy is ready. Open KDE Connect on the phone, on the same Wi-Fi, and pair from the bar."
