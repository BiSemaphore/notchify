# Changelog

All notable changes to notchify are documented here. Versions follow
`MAJOR.MINOR.PATCH`.

## [Unreleased]

### Fixed

- **Dropping files on the notch.** macOS opens Mission Control as soon as a file drag
  enters the menu bar, which swallowed every drop aimed at the notch. The shelf now
  opens as a file drag approaches the notch, so the drop lands on the panel below the
  menu bar.
- **Port Peek process names.** Names longer than 9 characters were cut off
  (`python3.1` for `python3.12`). They now show in full, spaces included.
- **Port Peek PIDs.** PIDs showed with a thousands separator (`47,721`), so they
  could not be read or copied as a PID. They now show as plain numbers.
- **Tools tab layout.** With a color picked and a port result showing, the result row
  ran into the footer and sat under the wordmark and the settings gear.
- **Port Peek with an empty field.** The field shows `3000` as its placeholder, but
  searching with it empty did nothing. It now checks port 3000, the port it shows.
- **Dragging files off the shelf.** With the panel opened by hovering, pressing on a
  shelf item only activated the panel and the drag never started; it took a second
  try. The first press now starts the drag.
- **Dropping shelf files into Chrome and Electron apps.** Files dragged off the shelf
  were offered only as file promises, which Chrome, Slack, VS Code and other
  Chromium-based apps ignore, so the drop did nothing there. The drag now carries the
  file's URL as well; Finder and Mail still copy the file, never move it.
- **Panel tucking away after a click.** After clicking anything in the panel (a tab,
  a filter, a tool), moving the cursor away left it open until another app took
  focus. It now tucks away as soon as the cursor leaves, clicked or not. Picking a
  color is the exception: the panel stays open with the result until the cursor comes
  back or you click elsewhere.

## [0.2.0] - 2026-06-25

### Added

- **Clipboard search.** A search box filters the history by substring, alongside the
  existing type tags.
- **Clipboard history options.** Configurable size limit (50 / 100 / 500 / Unlimited)
  and an opt-in "Remember history across restarts" toggle. Persistence is off by
  default and stays on your Mac; a "Clear history" button wipes it. (Previously the
  history was a fixed 10 items, in memory only.)
- **Format tab.** Paste text and transform it in place: pretty-print or minify JSON,
  Base64 encode/decode, and URL encode/decode (component encoding, like
  `encodeURIComponent`). Copy the result back with one click.
- **Global shortcut.** A system-wide hotkey (default ⌥⌘N) toggles the panel open or
  closed, with an enable switch and a recorder in Settings. Uses Carbon's hotkey
  registration, so it needs no Accessibility permission.
- **Dark mode.** The panel follows the system appearance, switching its surface and text
  between light and dark automatically, with a reversed (light) Binary Semaphore wordmark
  for dark backgrounds.

### Fixed

- The pointing-hand cursor now reliably appears over every clickable control in the
  panel (it was set once on hover and immediately reset by AppKit, so it rarely showed).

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

[0.2.0]: https://github.com/BiSemaphore/notchify/releases/tag/v0.2.0
[0.1.0]: https://github.com/BiSemaphore/notchify/releases/tag/v0.1.0
