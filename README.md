<p align="center"><img src="Resources/icon_1024.png" width="128" alt="Vega icon"></p>

# Vega

A tiny macOS menu bar app that lets you pick which browser opens your links.

Vega registers itself as the system's default browser and forwards every
`http`/`https` link — from Mail, Slack, Teams, Notes, anywhere — to whichever
browser you've selected. Switch browsers with one click or a global keyboard shortcut.

## Features

- Lists all browsers installed on your Mac
- One-click switching from the menu bar (the icon shows your current browser)
- Remove browsers you never use from the list (and bring them back) via **Edit Browser List**
- Pick a browser **profile** (Chrome, Edge, Brave, Vivaldi, Arc, Chromium, Firefox) — the choice is remembered per browser
- Global shortcuts: **⌃⌥1 – ⌃⌥9** select browser *N*, **⌃⌥B** cycles to the next one
- Optional launch at login
- No dependencies, no network access, no tracking

## Requirements

- macOS 13 (Ventura) or newer
- To build from source: Xcode Command Line Tools (`xcode-select --install`)

## Install

### Option A: Download a release

1. Download `Vega.zip` from the [Releases](../../releases) page and unzip it.
2. Drag `Vega.app` to `/Applications`.
3. The app is ad-hoc signed, not notarized. On first launch, **right-click → Open**
   (or allow it under *System Settings → Privacy & Security*).

### Option B: Build from source

```bash
git clone <this-repo-url> vega
cd vega
./build.sh --install
```

This builds `build/Vega.app` and copies it to `/Applications`. Omit `--install`
to just build it.

## Setup

1. Launch Vega. Its icon appears in the menu bar.
2. Click it and choose **Make Vega the default browser…**, then confirm the macOS dialog.
3. Pick the browser you want links to open in.
4. (Optional) Enable **Launch at login**.

## Usage

| Action | How |
| --- | --- |
| Choose a browser | Click the menu bar icon and pick one |
| Choose browser *N* | **⌃⌥N** (N = 1–9, matches the menu order) |
| Next browser | **⌃⌥B** |

## Profiles

Browsers with more than one profile show a submenu with their profiles. Picking one
selects both the browser and the profile, and Vega remembers the profile per browser.

- Supported: Chromium-based browsers (Chrome, Edge, Brave, Vivaldi, Arc, Chromium) and Firefox.
- **Safari is not supported:** it offers no way to open a link in a specific profile.
- Vega reads profile names from the browser's own data (`Local State` for Chromium,
  `profiles.ini` for Firefox). Browsers with a single profile show no submenu.

### Adding profiles by hand

If automatic detection doesn't work (or you'd rather not grant access), choose **Profiles → Add Profile…**
and enter the browser, a display name, and the profile identifier: for Chromium browsers the last part of
*Profile Path* on `chrome://version` (e.g. `Default`, `Profile 1`); for Firefox the name from `about:profiles`.
This needs no macOS permission.

### Profiles don't show up?

macOS protects other apps' data. If Vega can't read your browsers' profile lists, the menu
shows **Allow access to browser profiles…**. Choose it, then under
*System Settings → Privacy & Security → Files & Folders → Vega* turn on the toggle for each
browser. Restart Vega if the profiles don't show up. (Full Disk Access is not needed.)
Vega only reads the profile names; nothing leaves your Mac.

## Troubleshooting

- **Links still open in the wrong browser.** Some apps have their own setting for
  external links (for example Microsoft Teams: *Settings → open links in…*). Set it to
  "Default browser" so links go through Vega.
- **"Make Vega the default browser" does nothing.** Check
  *System Settings → Desktop & Dock → Default web browser* and select Vega manually.
- **Firefox opens links in the wrong profile.** If Firefox is already running with another profile, it may hand the link to that window. Start Firefox with the wanted profile first.
- **A shortcut doesn't work.** Another app may already use that key combination.

## Build notes

- The app is a Swift Package (`Package.swift`) wrapped into an `.app` bundle by
  `build.sh`, which also writes `Info.plist` and ad-hoc signs the result.
- To make a release archive: `ditto -c -k --keepParent build/Vega.app Vega.zip`

## License

[MIT](LICENSE)
