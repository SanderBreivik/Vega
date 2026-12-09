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
- Pick a browser **profile** (Chrome, Edge, Brave, Vivaldi, Chromium, Firefox) — the choice is remembered per browser
- Global shortcuts: **⌃⌥1 – ⌃⌥9** select row *N* (browsers and profiles), **⌃⌥B** cycles to the next one
- Optional launch at login
- No dependencies, no network access, no tracking

## Requirements

- macOS 13 (Ventura) or newer
- To build from source: Xcode Command Line Tools (`xcode-select --install`)

## Install

### Option A: Homebrew

```bash
brew install --cask SanderBreivik/vega/vega
```

The cask removes the macOS quarantine flag, so there is no Gatekeeper warning.
Homebrew may print a deprecation warning for the cask; it still installs fine.

### Option B: Download a release

1. Download the latest `Vega-<version>.zip` from the [Releases](../../releases) page and unzip it.
2. Drag `Vega.app` to `/Applications`.
3. The app is ad-hoc signed, not notarized by Apple, so macOS blocks it the first time
   ("Vega was not opened"). Don't click *Move to Trash*, click *Done*, then either:
   - open **System Settings → Privacy & Security**, scroll down to the message about Vega and
     click **Open Anyway** (confirm with your password or Touch ID); or
   - run this in Terminal:

     ```bash
     xattr -dr com.apple.quarantine /Applications/Vega.app
     ```

   On macOS 14 and earlier, right-click → Open also works. Building from source (Option C) or Homebrew (Option A)
   avoids the warning entirely.

### Option C: Build from source

```bash
git clone https://github.com/SanderBreivik/Vega.git
cd Vega
./scripts/install.sh
```

This builds `build/Vega.app` and copies it to `/Applications`. Run `./scripts/build.sh`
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
| Choose row *N* (browser or profile) | **⌃⌥N** (N = 1–9, matches the menu order) |
| Next browser | **⌃⌥B** |

## Profiles

Every profile of a browser with more than one profile gets its own row in the list
(e.g. *Chrome — Work*), so it also gets its own shortcut. Vega remembers the last profile per browser.

- Supported: Chromium-based browsers (Chrome, Edge, Brave, Vivaldi, Chromium) and Firefox.
- **Safari is not supported:** it offers no way to open a link in a specific profile.
- Vega reads profile names from the browser's own data (`Local State` for Chromium,
  `profiles.ini` for Firefox). Browsers with a single profile show as one row.

### Adding profiles by hand

If automatic detection doesn't work (or you'd rather not grant access), choose **Profiles → Add Profile…**
and enter the browser, a display name, and the profile identifier: for Chromium browsers the last part of
*Profile Path* on `chrome://version` (e.g. `Default`, `Profile 1`); for Firefox the name from `about:profiles`.
This needs no macOS permission.

### Profiles don't show up?

Because Vega is only ad-hoc signed, macOS forgets this permission whenever you rebuild or update the app; allow it again after that.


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

- The app is a Swift Package (`Package.swift`) wrapped into an `.app` bundle by `scripts/build.sh`.
  `Resources/Info.plist` is the bundle's Info.plist; the version comes from the `VERSION` file.
- Profile discovery lives in `Sources/VegaCore` (no UI) and is covered by unit tests in `Tests/`.
  Run them with `swift test` (needs a full Xcode install; the Command Line Tools alone don't include XCTest).
- `scripts/install.sh` builds and copies the app to `/Applications`.
- `scripts/package.sh` builds and creates `build/Vega-<version>.zip` for a release.
- The app is ad-hoc signed (no certificate needed). Set `BUILD_DIR` to build somewhere other than `build/`.

## License

[MIT](LICENSE)
