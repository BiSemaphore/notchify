# Changelog

All notable changes to notchify are documented here. Versions follow
`MAJOR.MINOR.PATCH`.

## [0.1.0] - 2026-06-23

First public release. A developer toolbox that drops down from the camera notch on hover.

### Added

- **Shelf.** Drag files onto the notch to stash them, then drag them back out into
  any app (Finder, Mail, Slack, WhatsApp, VS Code). Reveal in Finder, remove a file,
  or clear the shelf. Persists across restarts.
- **Clipboard.** Recent copies, newest first, auto-sorted by type with filter tags
  for Links, Colors, Code, and Text. Click an item to copy it back.
- **Tools.** Screen color picker (copy hex), one-click generators (UUID, ISO 8601
  timestamp, Unix epoch, random hex, lorem ipsum), and port peek (see what is
  listening on a port and kill it).
- **Camera.** Optional front-camera mirror, off by default, asks for access only when
  opened.
- **Settings.** Toggle each tab, launch at login, and tune hover behavior (expand on
  hover, keep pinned, auto-collapse delay).
- No dock or menu bar icon (`LSUIElement`). Everything runs on your machine.
- Binary Semaphore branding and app icon.

### Notes

- Runs without the App Sandbox, distributed outside the Mac App Store.
- This release is build-from-source or an unsigned app. Signed and notarized builds
  are planned.

[0.1.0]: https://github.com/BiSemaphore/notchify/releases/tag/v0.1.0
