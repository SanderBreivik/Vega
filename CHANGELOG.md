# Changelog

All notable changes to Vega are documented here. The release workflow uses the section for the
tagged version as the GitHub release notes.

## 1.2.0

- **Rules:** open links in a chosen browser (and profile) depending on the website's domain, the app the link came from, or both. The most specific rule wins.
- **Remove tracking parameters** such as `utm_*`, `fbclid` and `gclid` from links before opening them (on by default, can be turned off in Settings).
- **Custom shortcuts:** give any row, and "Switch to next", its own global shortcut. ⌃⌥1–9 and ⌃⌥B remain the defaults.
- **Update check:** Vega can tell you when a new release is available (daily at launch, can be turned off or run manually under Settings → Updates). It only reads the latest release from GitHub.
- The menu is reorganised: rarely used options moved into a Settings submenu.

## 1.1.0

- Faster menu and link opening: browser and profile data is gathered once instead of for every row.
- Unavailable shortcuts are shown in the menu; status text no longer clears too early.
- Profiles without a name fall back to their folder name; Arc removed from profile support.
- "Vega is the default browser" now checks both http and https.

## 1.0.0

- First release: choose your default browser from the menu bar, browser profiles (Chromium-based browsers and Firefox) as separate entries, global shortcuts, and hiding browsers you don't use.
