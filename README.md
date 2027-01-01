<p align="center">
  <img src="https://raw.githubusercontent.com/ChoutesOS/.github/main/assets/banner.png" alt="ChoutesOS" width="100%">
</p>

<p align="center">
  <a href="https://choutes.com">Website</a> &nbsp;&middot;&nbsp;
  <a href="https://choutes.com/download.html">Download</a> &nbsp;&middot;&nbsp;
  <a href="https://help.choutes.com">Help Center</a> &nbsp;&middot;&nbsp;
  <a href="https://blog.choutes.com">News</a> &nbsp;&middot;&nbsp;
  <a href="https://discord.gg/nYdsKv7Fra">Discord</a> &nbsp;&middot;&nbsp;
  <a href="https://www.youtube.com/@ChoutesOS">YouTube</a> &nbsp;&middot;&nbsp;
  <a href="https://www.facebook.com/ChoutesOS">Facebook</a> &nbsp;&middot;&nbsp;
  <a href="https://www.tiktok.com/@choutesproject">TikTok</a> &nbsp;&middot;&nbsp;
  <a href="https://choutes.com/donate.html">Donate</a>
</p>

# ChoutesOS packages

The build files of every ChoutesOS package, and the scripts that build, sign and publish them to [packages.choutes.com](https://packages.choutes.com). These packages are made for ChoutesOS only.

## Update channels

packages.choutes.com has two update channels:

- **Stable** is the default. Every version in it has been tested.
- **Beta** is opt-in, in Settings > Updates. New versions land here first, before they are tested.

Every new version is published to Beta first. Once I have tested it, the same signed file moves to Stable.

On ChoutesOS, system updates install from **Settings > Updates** or with `choutes update` in Terminal, and they are applied at the next restart. Apps update in **Software**.

## Signing key

Since 27 December 2026 every package and database is signed with this key:

```
Choutes Project <admin@choutes.com>
924C 7A29 377D 20A2 348C 5AA8 2D16 5AAB 276E B052
```

The key file is at https://packages.choutes.com/choutes-2026.asc, and the `choutes-keyring` package carries it. A computer installed before that date needs a one-time import of the new key. The steps are in [New signing key](https://blog.choutes.com/p/new-signing-key) on the ChoutesOS blog. No private key is ever stored in this repository.

## Packages

| Package | What it is |
| --- | --- |
| `choutes-apps` | Shared parts of the ChoutesOS apps: Software, Welcome, What's New and the system helpers |
| `choutes-system-settings` | Settings: every setting of the computer in one window, with Updates, Driver Manager, Secure Boot, Restore Points, Reset, Cleaner, Kernel Manager, Windows App Support and macOS Support as pages |
| `choutes-files` | Files, the file manager |
| `choutes-terminal` | Terminal, the command line app with tabs and split views |
| `choutes-task-manager` | Task Manager (Ctrl+Shift+Esc): processes, performance, startup apps, users, details and services |
| `choutes-play` | Choutes Play, the game launcher for Windows and Linux games |
| `choutes-proton` | Choutes Proton, the default Proton of Choutes Play and Steam |
| `choutes-wine` | The layer that runs Windows programs (Windows App Support) |
| `choutes-darling` | The layer that runs Mac apps (macOS Support, experimental), based on Darling |
| `choutes-settings` | System tuning and defaults: kernel and gaming tuning, zram, I/O scheduler, ntsync, the firewall, the update helper and the `choutes` command |
| `choutes-release` | System identity and version (`os-release`) and the package mirror list |
| `choutes-keyring` | The package signing keys |
| `choutes-first-start` | First start: the first account, the administrator password and a check of the system files |
| `plasma-setup` | The first start wizard: language, keyboard, time zone, network and the first account |
| `choutes-calamares-config` | Settings, branding and slideshow of the installer |
| `choutes-plasma-theme` | The Dark and Light themes: colours, desktop style, icons, sounds, fonts, login and lock screens, and the taskbar layout |
| `choutes-decoration` | Window decoration and app style |
| `choutes-rounded-corners` | Rounded corners for every window |
| `choutes-motion` | Motion of windows, menus, pop-ups, notifications and the taskbar |
| `choutes-music-widgets` | Audio visualizer, lyrics line and music player on the desktop, shown only while music plays |
| `choutes-cursors` | Cursors: Choutes (dark) and Choutes Light |
| `choutes-polkit-agent` | The administrator password prompt |
| `choutes-branding` | Logo, icons, boot screen and recovery screens |
| `choutes-wallpapers` | Wallpapers (Choutes Night is the default) and the login and lock screen backgrounds |
| `choutes-printing` | Printing and scanning: print server, drivers, network printers and Print to PDF |
| `choutes-printing-off` | ChoutesOS without printing and scanning, for the Gaming profile |
| `shim-signed` | The shim boot loader signed by Microsoft, for Secure Boot |

## Layout

| Path | Contents |
| --- | --- |
| `packages/` | One folder per package, each with its `PKGBUILD` |
| `scripts/server/publish-server.sh` | Builds, signs and publishes packages to Beta, and moves tested versions to Stable |
| `scripts/release.sh` | Builds and signs a repository on your own computer |
| `scripts/build-deps.sh` | Prints the build dependencies of every package |
| `notes.json` | The release notes of each update |
| `CHANGELOG.md` | The history of every release |

## Building a package

```
cd packages/<name>
makepkg -s
```

## Publishing

`scripts/server/publish-server.sh beta [folder ...]` builds the package folders you name (or, with none named, every folder whose version Beta does not have yet), signs them and adds them to Beta. `scripts/server/publish-server.sh stable name ...` moves the versions that Beta lists to Stable as they are, with no new build and no new signature. Both run as a dry run, uploading nothing, unless `DRY_RUN=0` is set.

## Help and bug reports

Ask on the [ChoutesOS Discord server](https://discord.gg/nYdsKv7Fra) or open an issue in this repository. To report a security problem, follow the [security policy](https://github.com/ChoutesOS/.github/blob/main/SECURITY.md). You can also write to me at [admin@choutes.com](mailto:admin@choutes.com).

## License

GPL-3.0-or-later. See [LICENSE](LICENSE).

---

<sub>ChoutesOS is developed by Wafiq (Choutes Project) in Malaysia. The ChoutesOS name, logo and artwork are not covered by the license of this repository.</sub>
