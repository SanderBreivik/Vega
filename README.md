<p align="center"><img src="Resources/icon_1024.png" width="128" alt="Vega icon"></p>

# Vega

A tiny macOS menu bar app that lets you pick which browser opens your links.

Vega registers itself as the system's default browser and forwards every
`http`/`https` link — from Mail, Slack, Teams, Notes, anywhere — to whichever
browser you've selected. Switch browsers with one click or a global keyboard shortcut.

## Features

- Lists all browsers installed on your Mac
- One-click switching from the menu bar (the icon shows your current browser)
- Remove browsers you never use from the list (and bring them back) via **Settings → Browsers**
- Pick a browser **profile** (Chrome, Edge, Brave, Vivaldi, Chromium, Firefox) — the choice is remembered per browser
- **Rules:** open links from a given website and/or app in a specific browser and profile
- Removes tracking parameters (`utm_*`, `fbclid`, …) from links
- Global shortcuts: **⌃⌥1 – ⌃⌥9** select row *N* (browsers and profiles), **⌃⌥B** cycles to the next one — or set your own for every row
- Optional launch at login
- No dependencies and no tracking. The only network request is an optional daily check for new releases on GitHub (see [Updates](#updates))

## Requirements

- macOS 13 (Ventura) or newer
- To build from source: Xcode Command Line Tools (`xcode-select --install`)

## Install

### Option A: Homebrew

```bash
brew install --cask SanderBreivik/vega/vega
```

See [First launch](#first-launch) before opening Vega.

### Option B: Download a release

1. Download the latest `Vega-<version>.zip` from the [Releases](../../releases) page and unzip it.
2. Drag `Vega.app` to `/Applications`.
3. Follow the [first launch instructions](#first-launch).

### Option C: Build from source

```bash
git clone https://github.com/SanderBreivik/Vega.git
cd Vega
./scripts/install.sh
```

This builds `build/Vega.app` and copies it to `/Applications`. Run `./scripts/build.sh`
to just build it.

## First launch

Vega releases are ad-hoc signed and have not been notarized by Apple. The Homebrew
cask leaves macOS quarantine protections in place. Whether you installed via Homebrew
or downloaded the ZIP, macOS may ask for approval the first time you open Vega.

If macOS says it cannot verify the developer, proceed only if you trust the source
and are confident the app has not been tampered with.

1. Dismiss the warning and open **System Settings → Privacy & Security**.
2. Find the message about Vega and click **Open Anyway**.
3. Confirm when prompted.

If macOS reports malware or says the app is damaged, stop and do not open it.
See [Apple’s guide to safely opening apps](https://support.apple.com/en-us/102445).

## Setup

1. Launch Vega. Its icon appears in the menu bar.
2. Click it and choose **Make Vega the default browser…**, then confirm the macOS dialog.
3. Pick the browser you want links to open in.
4. On first launch, choose **Launch at Login** or **No Thanks**. You can change this later in **Settings → General**.

## Usage

Choose **Settings…** in the menu bar to open a window with General, Browsers, Shortcuts
and Updates. Changes apply immediately. Press **⌘W** to close the window.

| Action | How |
| --- | --- |
| Choose a browser | Click the menu bar icon and pick one |
| Send some links elsewhere | **Rules → Add Rule…** |
| Choose row *N* (browser or profile) | **⌃⌥N** (N = 1–9, matches the menu order) |
| Next browser | **⌃⌥B** |

## Rules

Choose **Rules → Add Rule…** to send certain links to a specific browser (and profile):

- **By website:** e.g. `github.com` opens in Firefox. Subdomains match too (`gist.github.com`).
- **By app:** e.g. links from Slack open in Chrome — Work. Pick a running app from the list or click **Browse…** to choose any installed app, even when it is closed.
- **Both:** e.g. GitHub links from Slack open in a third browser.

Use **Rules → Manage Rules…** to review, add, edit or delete rules. Drag rows
or use the up and down arrows to reorder them. Changes are saved immediately. **The first matching
rule wins**. Vega inserts a new rule just above the first existing rule that covers all
its links. For example, “Slack + github.com” goes above “Slack”, and “docs.github.com”
goes above “github.com”. Otherwise, new rules go at the bottom. Editing a rule keeps
its position. If nothing matches, Vega uses the browser
selected in the menu.

**Rules** shows the last website, source app and routing decision. **Add Rule…** starts with
that app and website. Clear the website for a rule that applies to every link from the app.

Vega checks the macOS event for the sending app. If no sender can be identified, Vega uses
the frontmost app and labels it **Estimated source**. This can be wrong for background links.
Links opened directly in a particular browser can bypass Vega entirely.

Vega checks each link separately, including links opened together. Enable **Settings → General → Strict Mode**
to confirm a destination when an uncertain sender could change the rule, or when Vega cannot
use the intended browser or verify the requested profile. The suggested destination is preselected.
Choose another browser or profile from the menu and click **Open Once** to use it for this
link without changing any rules or your usual browser. **Cancel** is the default action. Strict Mode is off by default.
Manually added profiles are trusted as entered. The browser ultimately decides which profile
opens the link, so these checks cannot guarantee account isolation.

## Removing tracking parameters

Vega strips well-known tracking parameters (`utm_*`, `fbclid`, `gclid`, `msclkid`, `mc_eid`, …) from
`http`/`https` links before opening them. Everything else in the link is kept. Turn it off under
**Settings → General → Remove tracking parameters from links**.

## Shortcuts

By default **⌃⌥1 – ⌃⌥9** pick row *N* and **⌃⌥B** cycles to the next row. Under **Settings → Shortcuts** you can
record your own global shortcut for "Switch to next" and for every row (it needs ⌃, ⌥ or ⌘). Press Esc to
cancel, or choose *Reset to default*. If a combination is used by another app, the menu says so.

## Updates

Once a day at launch, Vega asks GitHub for the latest release of this project and shows
**Update available** in the menu if there is a newer one. Nothing about you or your links is sent.
Vega accepts only HTTPS release pages in this repository matching a numeric three-part release tag.
Turn it off or check manually under **Settings → Updates**. If you installed Vega with
Homebrew, click **Copy Command** in the update dialog and run it in Terminal.

```bash
brew upgrade --cask SanderBreivik/vega/vega
```

## Profiles

Every profile of a browser with more than one profile gets its own row in the list
(e.g. *Chrome — Work*), so it also gets its own shortcut. Vega remembers the last profile per browser.

- Supported: Chromium-based browsers (Chrome, Edge, Brave, Vivaldi, Chromium) and Firefox.
- **Safari is not supported:** it offers no way to open a link in a specific profile.
- Vega reads profile names from the browser's own data (`Local State` for Chromium,
  `profiles.ini` for Firefox). Browsers with a single profile show as one row.

### Adding profiles by hand

If automatic detection doesn't work (or you'd rather not grant access), choose **Settings → Browsers → Add Profile…**
and enter the browser, a display name, and the profile identifier: for Chromium browsers the last part of
*Profile Path* on `chrome://version` (e.g. `Default`, `Profile 1`); for Firefox the name from `about:profiles`.
This needs no macOS permission.

### Profiles don't show up?

Because Vega is only ad-hoc signed, macOS forgets this permission whenever you rebuild or update the app; allow it again after that.


macOS protects other apps' data. If Vega can't read your browsers' profile lists, **Settings → Browsers**
shows **Allow automatic profile detection…**. Choose it, then under
*System Settings → Privacy & Security → Files & Folders → Vega* turn on the toggle for each
browser. Restart Vega if the profiles don't show up. (Full Disk Access is not needed.)
Vega only reads the profile names; nothing leaves your Mac.

## Uninstall

Choose **Settings → General → Uninstall Vega…**. If Vega is your default browser, choose a replacement
and approve the change in macOS. Review the location, then click **Uninstall Vega**.

Vega detects standard Homebrew installations on Apple Silicon and Intel Macs and runs
Homebrew for you. For direct installs, it moves the app to the Trash. If it finds an
incomplete Homebrew installation, it shows manual instructions. If you use a custom Homebrew
prefix, uninstall through Homebrew using the command below.

Your rules, settings and shortcuts are kept by default. Select **Also delete all Vega data**
and confirm to clear those preferences, saved profile names and caches. This applies to
your macOS account. Browser profiles are untouched.

If Vega no longer opens, first choose another default browser in **System Settings → Desktop & Dock**.
Then move the app to Trash or, for Homebrew installs, run:

```bash
brew uninstall --cask SanderBreivik/vega/vega
```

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

### Releasing

1. Bump `VERSION` and add a section for it to `CHANGELOG.md`, then commit and push.
2. Tag and push: `git tag v<version> && git push origin v<version>`.

The *Release* workflow then runs the tests, builds the zip and creates the GitHub release with the
changelog section as notes. If the repository secret `TAP_GITHUB_TOKEN` (a fine-grained token with
*Contents: read and write* on `SanderBreivik/homebrew-vega`) is set, it also updates the Homebrew cask's
version and checksum; otherwise that step is skipped.

- The app is ad-hoc signed (no certificate needed). Set `BUILD_DIR` to build somewhere other than `build/`.

## License

[MIT](LICENSE)
