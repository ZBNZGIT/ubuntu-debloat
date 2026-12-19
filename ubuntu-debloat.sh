#!/usr/bin/env bash
# Remove snapd, install Firefox from Mozilla's apt repo, and strip telemetry/upsells.
# Run as a normal user (not with sudo); the script calls sudo where needed.

clear

set -u

# Status message helpers
if [ -t 1 ]; then
  BOLD="$(tput bold)"; GREEN="$(tput setaf 2)"; RESET="$(tput sgr0)"
else
  BOLD=""; GREEN=""; RESET=""
fi
step() { echo; echo "${BOLD}${GREEN}==> $*${RESET}"; }
info() { echo "    $*"; }

if [ "$(id -u)" -eq 0 ]; then
  echo "Run this as your normal user, not root, so ~ points at your home directory." >&2
  exit 1
fi

if [ "${1:-}" != "-y" ] && [ "${1:-}" != "--yes" ]; then
  cat <<'WARN'
This script will:
  - remove ALL snaps and delete their data (~/snap, /var/snap, /var/lib/snapd)
  - replace Firefox with the Mozilla apt version
  - remove error reporting, popularity-contest and MOTD ads
  - remove Calculator, Characters and Help
  - disable Ubuntu Dock and install Blur my Shell and Multi Monitor Bar
  - limit the desktop to a single workspace
  - hide the home folder icon on the desktop
  - unpin all favorite apps

Back up anything you need from ~/snap first. This cannot be undone.
WARN
  read -r -p "Type 'yes' to continue: " REPLY
  [ "$REPLY" = "yes" ] || { echo "Aborted."; exit 1; }
fi

export DEBIAN_FRONTEND=noninteractive

# Ask for sudo once up front so later steps don't stall on a password prompt
step "Requesting sudo access"
sudo -v || { echo "sudo is required." >&2; exit 1; }

# 0. Opt out of ubuntu-report
step "[0/10] Opting out of ubuntu-report telemetry"
ubuntu-report -f send no 2>/dev/null || true

# 1. Remove all installed snaps (loops until none remain, max 10 passes)
step "[1/10] Removing all installed snaps"
if command -v snap >/dev/null 2>&1; then
  for pass in $(seq 1 10); do
    [ "$(snap list 2>/dev/null | wc -l)" -gt 1 ] || break
    info "Pass $pass: removing remaining snaps"
    for pkg in $(snap list 2>/dev/null | awk 'NR>1 {print $1}'); do
      info "Removing snap: $pkg"
      sudo snap remove --purge "$pkg" 2>/dev/null || true
    done
  done
else
  info "snap not found, skipping"
fi

# 2. Purge snapd and leftovers
step "[2/10] Purging snapd and leftover snap files"
info "Stopping snapd services"
sudo systemctl disable --now snapd.socket snapd.service snapd.seeded.service 2>/dev/null || true
info "Purging snapd package"
sudo apt purge -y snapd
sudo apt autoremove -y --purge
info "Deleting snap directories"
rm -rf ~/snap ~/.snap
sudo rm -rf /snap /var/snap /var/lib/snapd /var/cache/snapd /root/snap /root/.snap

# 3. Pin snapd so apt can't reinstall it
step "[3/10] Pinning snapd so apt can't reinstall it"
printf "Package: snapd\nPin: release a=*\nPin-Priority: -10\n" \
  | sudo tee /etc/apt/preferences.d/nosnap.pref >/dev/null

# 4. Add Mozilla's apt repo
step "[4/10] Adding Mozilla's apt repository"
info "Installing wget and gnupg"
sudo apt update
sudo apt install -y wget gnupg
sudo install -d -m 0755 /etc/apt/keyrings
info "Downloading Mozilla signing key"
wget -q https://packages.mozilla.org/apt/repo-signing-key.gpg -O- \
  | sudo tee /etc/apt/keyrings/packages.mozilla.org.asc >/dev/null

info "Verifying key fingerprint"
EXPECTED_FPR="35BAA0B33E9EB396F59CA838C0BA5CE6DC6315A3"
ACTUAL_FPR="$(gpg -n -q --import --import-options import-show /etc/apt/keyrings/packages.mozilla.org.asc \
  | awk '/pub/{getline; gsub(/^ +| +$/,""); print; exit}')"

if [ "$ACTUAL_FPR" = "$EXPECTED_FPR" ]; then
  info "The key fingerprint matches ($ACTUAL_FPR)."
else
  echo "Verification failed: the fingerprint ($ACTUAL_FPR) does not match the expected one." >&2
  exit 1
fi

info "Writing repository and pin configuration"
sudo tee /etc/apt/sources.list.d/mozilla.sources >/dev/null << EOF
Types: deb
URIs: https://packages.mozilla.org/apt
Suites: mozilla
Components: main
Signed-By: /etc/apt/keyrings/packages.mozilla.org.asc
EOF

sudo tee /etc/apt/preferences.d/mozilla >/dev/null << EOF
Package: *
Pin: origin packages.mozilla.org
Pin-Priority: 1000
EOF

# 5. Install Firefox and extensions
step "[5/10] Installing Firefox and GNOME Shell extensions"
sudo apt update
sudo apt upgrade -y
sudo apt install -y firefox gnome-shell-extensions

# 5b. Replace the snap-based firmware updater with the apt version
info "Installing fwupd (firmware updater)"
sudo apt install -y fwupd

# 5c. Let unattended-upgrades update Firefox from Mozilla's repo
info "Allowing automatic Firefox updates from Mozilla's repo"
sudo tee /etc/apt/apt.conf.d/51mozilla-unattended-upgrades >/dev/null << 'EOF'
Unattended-Upgrade::Origins-Pattern:: "site=packages.mozilla.org";
EOF

# 6. Remove error reporting and popularity-contest
step "[6/10] Removing error reporting and popularity-contest"
sudo systemctl disable --now whoopsie.service 2>/dev/null || true
sudo apt purge -y apport whoopsie apport-gtk popularity-contest

# 6b. Remove Calculator, Characters and Help
info "Removing Calculator, Characters and Help"
sudo apt purge -y gnome-calculator gnome-characters yelp

# 7. Remove MOTD news and Pro upsell
step "[7/10] Disabling MOTD news and Ubuntu Pro upsell"
sudo pro config set apt_news=false 2>/dev/null || true
sudo systemctl disable --now motd-news.timer 2>/dev/null || true
sudo chmod -x /etc/apt/apt.conf.d/20apt-esm-hook.conf 2>/dev/null || true

# 8. Cleanup
step "[8/10] Cleaning up unused packages"
sudo apt autoremove -y

# 9. GNOME extensions
step "[9/10] Configuring GNOME desktop (workspaces and extensions)"
EXTENSIONS=(
  "blur-my-shell@aunetx"
  "multi-monitors-bar@frederykabryan"
)

if [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ] && gsettings get org.gnome.shell enabled-extensions >/dev/null 2>&1; then
  info "Setting a single fixed workspace"
  gsettings set org.gnome.mutter dynamic-workspaces false
  gsettings set org.gnome.desktop.wm.preferences num-workspaces 1

  info "Hiding the home folder icon on the desktop"
  gsettings set org.gnome.shell.extensions.ding show-home false 2>/dev/null || true

  info "Unpinning all favorite apps"
  gsettings set org.gnome.shell favorite-apps "[]"

  info "Disabling Ubuntu Dock"
  gnome-extensions disable ubuntu-dock@ubuntu.com 2>/dev/null || true

  info "Installing gnome-extensions-cli"
  sudo apt install -y pipx
  pipx install gnome-extensions-cli --system-site-packages
  export PATH="$HOME/.local/bin:$PATH"

  for ext in "${EXTENSIONS[@]}"; do
    info "Installing extension: $ext"
    gext install "$ext" || info "Could not install $ext"
    gext enable "$ext" 2>/dev/null || true

    # Make sure it's enabled at next login even if the shell can't load it yet
    current="$(gsettings get org.gnome.shell enabled-extensions)"
    case "$current" in
      *"'$ext'"*) ;;
      *)
        if [ "$current" = "@as []" ]; then
          new="['$ext']"
        else
          new="${current%]}, '$ext']"
        fi
        gsettings set org.gnome.shell enabled-extensions "$new"
        ;;
    esac
  done
  info "Log out and back in for the new extensions to load."
else
  info "No desktop session found, skipping. Run this from a terminal on your desktop to set up extensions."
fi

step "[10/10] All done"
info "A reboot is recommended."

# Skip the prompt in unattended mode (-y) or when there's no terminal to answer on
if [ "${1:-}" = "-y" ] || [ "${1:-}" = "--yes" ] || [ ! -t 0 ]; then
  info "Reboot when you're ready."
  exit 0
fi

echo
while true; do
  read -r -p "Reboot now? (yes/no): " ANSWER
  case "${ANSWER,,}" in
    yes|y)
      info "Rebooting..."
      sudo reboot
      break
      ;;
    no|n)
      info "Okay, not rebooting. Reboot when you're ready."
      break
      ;;
    *)
      echo "Please type yes or no."
      ;;
  esac
done