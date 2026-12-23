#!/bin/bash
# Install kdeconnect, start the daemon, and autostart it.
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

# 0: KDE Connect can be reached. 1: ufw blocks its ports. 2: cannot tell.
# These files are world-readable, so checking never needs sudo.
firewall_status() {
  local etc=${KONNECTARCHY_ETC:-/etc} proto
  grep -qsi '^ENABLED=yes' "$etc/ufw/ufw.conf" || return 0
  grep -qsi '^DEFAULT_INPUT_POLICY="\?ACCEPT' "$etc/default/ufw" && return 0
  [[ -r $etc/ufw/user.rules ]] || return 2
  for proto in tcp udp; do
    grep -q "^### tuple ### allow $proto 1714:1764 " "$etc/ufw/user.rules" || return 1
  done
}

open_firewall() {
  local status=0 answer=""
  firewall_status || status=$?
  if (( status == 0 )); then
    echo "The firewall already lets KDE Connect through."
    return 0
  fi
  echo
  echo "KDE Connect needs incoming connections on ports 1714-1764, and ufw is on."
  echo "Opening them lets devices on any network you join reach KDE Connect. Pairing"
  echo "still needs your approval. These commands need your password:"
  echo
  echo "  sudo ufw allow 1714:1764/tcp comment 'KDE Connect'"
  echo "  sudo ufw allow 1714:1764/udp comment 'KDE Connect'"
  echo
  if [[ ! -t 0 ]]; then
    echo "Run them in a terminal if your phone does not appear."
    return 0
  fi
  read -r -p "Run them now? [y/N] " answer || true
  if [[ ! $answer =~ ^[Yy]([Ee][Ss])?$ ]]; then
    echo "Firewall left unchanged."
    return 0
  fi
  sudo ufw allow 1714:1764/tcp comment 'KDE Connect' &&
    sudo ufw allow 1714:1764/udp comment 'KDE Connect'
}

case ${1:-} in
  firewall-status) firewall_status; exit $? ;;
  firewall) open_firewall; exit $? ;;
  folio-status) owned_folio && [[ -f $FOLIO_DIR/manifest.json ]]; exit $? ;;
  folio) install_folio; exit 0 ;;
  remove-folio) remove_folio; exit 0 ;;
  uninstall|"") ;;
  *) echo "Usage: setup.sh [firewall|firewall-status|folio|folio-status|remove-folio|uninstall]" >&2; exit 2 ;;
esac

owned_autostart() {
  [[ ! -L $AUTOSTART && -f $AUTOSTART ]] &&
    grep -Fxq -e "Comment=$AUTOSTART_MARK" -e "Comment=$LEGACY_AUTOSTART_MARK" "$AUTOSTART"
}

# Only ever creates the entry or replaces our own. Links and other people's entries stay as they are.
write_autostart() (
  if [[ -e $AUTOSTART || -L $AUTOSTART ]] && ! owned_autostart; then
    echo "Kept your existing KDE Connect autostart entry: $AUTOSTART"
    return
  fi
  mkdir -p -- "$(dirname -- "$AUTOSTART")"
  tmp=$(mktemp "$AUTOSTART.XXXXXX")
  trap 'rm -f "$tmp"' EXIT
  cat > "$tmp" <<EOF
[Desktop Entry]
Type=Application
Name=KDE Connect
Comment=$AUTOSTART_MARK
Exec=$DAEMON
Terminal=false
X-GNOME-Autostart-enabled=true
EOF
  chmod 644 "$tmp"
  # A rename replaces the entry itself, so it can never write through a link.
  mv -fT -- "$tmp" "$AUTOSTART"
)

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
  echo "  - ufw rules for 1714-1764, if they were added. To remove them:"
  echo "      sudo ufw delete allow 1714:1764/tcp"
  echo "      sudo ufw delete allow 1714:1764/udp"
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
for candidate in /usr/lib/kdeconnectd /usr/libexec/kdeconnectd /usr/bin/kdeconnectd "$(command -v kdeconnectd || true)"; do
  if [[ -x $candidate ]]; then
    DAEMON=$candidate
    break
  fi
done

if [[ -z $DAEMON ]]; then
  echo "kdeconnect installed, but kdeconnectd was not found." >&2
  exit 1
fi

write_autostart

if ! pgrep -u "$USER" -x kdeconnectd >/dev/null; then
  echo "Starting kdeconnectd..."
  setsid "$DAEMON" >/dev/null 2>&1 &
fi

open_firewall || echo "The firewall was not changed. Run setup.sh firewall to try again." >&2

echo
echo "Konnectarchy is ready. Open KDE Connect on the phone, on the same Wi-Fi, and pair from the bar."
