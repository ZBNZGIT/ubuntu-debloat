# Ubuntu Debloat
 
**Strip snaps, telemetry and upsells from Ubuntu, switch to Mozilla's apt Firefox, and tidy up the GNOME desktop with one script.**
 
> ⚠️ **This script is destructive.** It removes every snap on the system and deletes their data. Read it before you run it, and back up anything you need first.
 
## Quick start
 
```bash
git clone https://github.com/ZBNZGIT/ubuntu-debloat.git
cd ubuntu-debloat
chmod +x ubuntu-debloat.sh
./ubuntu-debloat.sh
```
 
The script clears the screen, lists what it's about to do, and waits for you to type `yes` before changing anything. Each step then prints a header so you can follow along, and at the end it asks whether you want to reboot.
 
## What it does
 
### System cleanup
 
- Opts out of `ubuntu-report` telemetry
- Removes all installed snaps, then purges `snapd` and deletes its leftover directories (`~/snap`, `/var/snap`, `/var/lib/snapd`, and so on)
- Pins `snapd` so apt can't reinstall it
- Removes error reporting (`apport`, `whoopsie`, `apport-gtk`) and `popularity-contest`
- Disables MOTD news and the Ubuntu Pro upsell
- Removes Calculator, Characters and Help (`gnome-calculator`, `gnome-characters`, `yelp`)
 
### Firefox
 
- Adds Mozilla's official apt repository and verifies the signing key's fingerprint before trusting it
- Pins the Mozilla repo so apt prefers it over Ubuntu's snap-wrapper package
- Installs Firefox from apt and allows `unattended-upgrades` to keep it updated
- Installs `fwupd` (the command-line firmware updater) and `gnome-shell-extensions`
 
### GNOME desktop
 
These run only inside a desktop session.
 
- Limits the desktop to a single fixed workspace
- Hides the home folder icon on the desktop
- Unpins all favorite apps
- Disables Ubuntu Dock
- Installs and enables [Blur my Shell](https://extensions.gnome.org/extension/3193/blur-my-shell/) and Multi Monitor Bar using `gnome-extensions-cli`
 
## Requirements
 
- A current Ubuntu release with the GNOME desktop
- A normal user account with `sudo` access (do **not** run the script as root)
- An internet connection
- For the desktop settings, run the script from a terminal inside your logged-in desktop session, not over SSH. If no desktop session is found, that step is skipped and everything else still runs.
 
## Options
 
| Flag | Effect |
| --- | --- |
| `-y`, `--yes` | Skip the confirmation prompt and the reboot prompt, for unattended use |
 
## After running
 
- **Log out and back in** so the new GNOME extensions load.
- **There's no graphical app store.** Snaps are gone and `gnome-software` isn't installed, so install software with `apt` (for example `sudo apt install <package>`).
- **Firmware updates** are available from the command line with `fwupdmgr`.
- **Some help links stop working.** With Help removed, F1 and Help menu entries in some apps won't open anything.
 
## Customizing
 
The script is a plain bash file with one numbered section per task, so removing a section you don't want is just a matter of deleting it.
 
- **Packages to remove:** edit the `apt purge` lines in steps 6 and 6b.
- **Extensions to install:** edit the `EXTENSIONS` array in step 9. Use the extension's UUID, which is shown on its page at [extensions.gnome.org](https://extensions.gnome.org) and in the GNOME Extensions app.
- **Desktop settings:** the `gsettings` lines in step 9 can be removed or changed individually.
 
## Undoing it
 
Most changes can be reversed by hand, but the snap data deletion cannot.
 
- Remove the apt pin so snapd can be installed again: `sudo rm /etc/apt/preferences.d/nosnap.pref`
- Switch back to Ubuntu's Firefox package: remove `/etc/apt/sources.list.d/mozilla.sources` and `/etc/apt/preferences.d/mozilla`, then reinstall Firefox
- Re-enable the dock: `gnome-extensions enable ubuntu-dock@ubuntu.com`
- Restore dynamic workspaces: `gsettings set org.gnome.mutter dynamic-workspaces true`
 
## Contributing
 
Issues and pull requests are welcome. If something breaks on your Ubuntu version, open an issue with the version number and the step where it failed.
 
## Disclaimer
 
This script is provided as is, with no warranty. It changes system packages and settings, so use it at your own risk, and preferably on a fresh install or a machine you can restore.
