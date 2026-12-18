# Changelog

All notable changes to Vega are documented here. The release workflow uses the section for the
tagged version as the GitHub release notes.

## 1.3.3

- Only forward HTTP and HTTPS links with a valid host. Vega skips invalid links and continues opening the other links in the same batch.
- Apply the same domain rules to hosts with or without a trailing dot, so links open in the intended browser and profile.

## 1.3.2
- Add settings window instead of using the dropdown menus in the menu bar
- Add a guided uninstallation process for users to uninstall Vega. Users can choose to keep their data (profiles and settings) or remove them. 
- Add a first time login window to allow users to add Vega as a login item

## 1.3.1

- The update dialog now shows the full Homebrew upgrade command for Vega. Click **Copy Command** to copy it to the clipboard.
- Selecting **Update available** in the menu now opens the same dialog as a manual update check, with options for both Homebrew and ZIP downloads.

## 1.3.0

- **Rule priority has changed.** The first matching rule now wins. Review existing rules under **Rules → Manage Rules…** and move exceptions above broader rules. New exceptions are placed above the rules that cover them.
- Add, edit, delete and reorder rules with drag and drop or the arrow buttons. Use **Browse…** to choose a source app even when it is closed.
- **Strict Mode** is optional and off by default. Enable it in Settings to confirm uncertain routing decisions and choose a browser or profile for one link without changing your preferences.
- Improve source detection for links forwarded by helper processes, show the last routing decision in the menu and evaluate each link separately when several arrive together.
- Validate GitHub release links before opening them and keep Homebrew credentials out of Git URLs.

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
