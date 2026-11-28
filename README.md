# sclean

A bar button for [sclean](https://github.com/mivor7/sclean), the Arch cleanup tool. It shows how much space a scan thinks you can reclaim, previews user-space caches, and deletes those caches only after a second click.

The full terminal UI is one more button away. That is where package caches, journals, and other root tasks run, because those can ask for sudo.

Nothing is deleted when the plugin loads. The first scan, and later scans when you open the panel, are read-only.

## Install

```sh
omarchy plugin add https://github.com/mivor7/omarchy-sclean.git --enable
```

## Remove

```sh
omarchy plugin remove io.github.mivor7.sclean
```

Removal deletes the installed plugin directory. It does not remove a separate `sclean` command you may already have on `PATH`, and it does not restore files the tool already deleted.

## Usage

- Left click opens the panel.
- Refresh runs `sclean --status` and updates disk, memory, and the reclaimable estimate.
- Preview user files runs a dry run of user-space caches only.
- Clean user files asks you to click again, then deletes that same user-space set. It passes `--no-sudo`, so it does not prompt for a password and does not clean package caches.
- Open full cleanup launches the bundled `sclean` terminal UI.

The bundled script is sclean 2.0.0. Cleaners that do not apply to this machine are skipped.

## Dependencies

- Python 3, from the standard library only
- Optional tools the script already detects and skips when missing: `pacman`, `yay`, `flatpak`, `docker`, Snapper, and sudo for root tasks in the terminal UI

## License

MIT. See [LICENSE](LICENSE).
