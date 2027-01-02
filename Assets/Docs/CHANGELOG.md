# Changelog

All notable changes to Update Atlas are documented here. The project follows semantic versioning.

## 0.2.0 — release candidate, not published yet

### Fixed

- False updates. A higher version number is reported only when it belongs to this installation:
  - Apps that update themselves from within (Obsidian) are compared by the version that runs.
  - A packaging suffix alone ("5.0.9" and "5.0.9-2") is not an update.
  - The App Store's iPhone and iPad version is no longer offered to a Mac app; the Mac page decides.
  - For self-updating apps Homebrew is only a hint. The app's own feed or updater must confirm it.
  - Sparkle releases for another macOS version or processor are skipped.
  - Python packages inside Xcode are left to Xcode.
- Homebrew names with a version or channel ("python@3.14") get the right update command.
- Homebrew updates. An old version that Homebrew keeps on disk no longer makes a successful update look
  failed. Homebrew's list on this Mac is refreshed when it does not know the offered version yet.
  Dependencies are updated from the app like every other Homebrew package, and packages that need the new
  version are updated with them. Afterwards only the packages that changed are read again.
- Homebrew casks with a build suffix ("1.6.1,5833…") are compared by release instead of being skipped.
- History works when a source cannot be read, such as a folder that macOS protects. Before, one unreadable
  source kept it empty.
- App Store apps are looked up in the store of this Mac's region instead of always in the Turkish one. An app
  that this store does not sell is looked up in a few large stores before the check fails.
- GOG Galaxy games are found while Galaxy is closed.
- Missed updates. Electron apps that name their update source in their own bundle (OpenBot, Hermes Agent)
  are now checked against that source instead of waiting for a catalog rule. A beta in a stable feed is
  still not offered to a stable installation.
- Antigravity, OpenCode and Gemini are checked with their publisher's own update service. Homebrew alone
  could not confirm a newer version of them.
- A GitHub project that drops the "v" from its tags (Sentinel) no longer fails the check.
- Software catalog revision 19 (423 rules): 53 popular apps that publish on GitHub are now checked, among them
  Arduino IDE, FreeCAD, RustDesk, MuseScore Studio, OrcaSlicer, Bambu Studio, SwiftBar, MeetingBar and Mockoon.
  For most of them Homebrew answers when GitHub does not.
- New catalog rules for OpenCode, NX2Apple, Godot and Unsloth, and the
  Epic Games Launcher's new identity. 26 rules whose Homebrew entry was renamed, withdrawn or refused
  have a working source again (Cursor, Docker Desktop, Tailscale, Wireshark and others). 6 discontinued apps
  and 16 apps without a verified source no longer claim to be checked.
- An app is no longer called up to date because of a Homebrew entry that Homebrew has withdrawn.
- `update-atlas settings` reports notifications as on when they were never changed, like the app does.
- In a narrow window the buttons of an update move below its text instead of cutting the name and version.
- npm packages are found when the app is opened from Finder. Finder gives an app a short search path, and npm
  could not find Node there; the folder of each tool now comes first.
- Search and the category lists show every match in one alphabetical list. Before, a match could stay hidden
  inside a closed parent.
- The Claude desktop app's own copy of Claude Code shows its version and names Claude as its manager.
- Python inside Xcode is named after Xcode, and a game installed as an app has the type Game.
- History no longer lists a change between two words for "unknown" after the app's language was changed.

### Changed

- New interface built from standard macOS parts: a sidebar with Updates, History and the Library
  categories, a toolbar with search, and an inspector. Updates shows confirmed updates only, and results
  appear while the scan runs.
- Each result shows its evidence step by step, and rejected versions are listed with the reason.
- Updates are in two groups: what Update Atlas can install, and what needs a step from you, with that step
  named in the row.
- The details of an update say what happens if you choose it: where it is downloaded from, what is checked
  and where the old version goes. How the update was checked is one click below.
- The Library shows what an app is for under its name, and marks only the rows that need attention. Its
  standard columns are name, status, last opened and size. Columns you chose yourself stay.
- Settings are a standard tabbed window (⌘,); the first launch is a single page. The accent colour follows
  macOS unless you chose one.

### Added

- What an app is and when you used it: its category, when macOS last saw it opened, when it was added and
  its size, in the inspector and as Library columns. A date macOS did not record is shown as not recorded.
- What many well-known apps are for, in a few words ("Video player", "Runs Windows apps"), in seven
  languages. Search finds these words too.
- Two personal lists in the sidebar: Favorites, and Not opened lately. The second one is a list of
  decisions: apps that macOS last saw opened more than 30 days ago, largest first, each with your note and
  the buttons Open, Keep and Move to Trash. Apps without a recorded opening are named below it.
- Your own note on each app, for example why you installed it, at the top of its details. Search finds notes
  and categories too. Notes, favorites and what you keep stay in a file on your Mac.
- Move an app to the Trash from the inspector, after you confirm. Apps that Homebrew installed get the
  Homebrew command instead, and apps of another manager name that manager. Settings and other files that
  the app left elsewhere are not touched.
- Update Together: install several ready updates one after another after a single confirmation. One window
  shows every item with its own state, says beforehand which apps are open, and can be closed while the
  updates go on. You can stop between two updates and try skipped items again.
- Update more apps from Update Atlas: when the publisher's source names a package and its checksum, the app
  is downloaded, its checksum, signature, publisher, notarization and version are confirmed, and it is
  replaced after you agree. The previous version stays in the Trash.
- Skip one version of an app; the next version is offered again.
- Report a wrong update: opens a prefilled public GitHub form in the browser. Nothing is sent by the app.
- New major versions that may need a new license wait for a decision and stay out of the count.
- CLI: `candidateVersion`, `holdReason`, `isMajorUpgrade`, and the settings
  `separate-major-upgrades` and `show-homebrew-only`.
- Find… (⌘F) in the Edit menu opens search from every page, and the Navigate menu has all sidebar lists.
- Updates lists what your settings leave out of the count, for example the system's Python packages.
- An app whose maker offers the update only on a website has a button that opens that website.
- CLI: `updateDecision` and a count for each decision, which explain the difference from the app's number.
- CLI: `purpose`, `category`, `lastOpenedAt`, `addedAt` and `sizeBytes`; `isFavorite`, `note` and `keptAt`
  only with `--include-notes`.

## 0.1.0 — 2026-10-25

First public release: signed and notarized for Apple silicon Macs running macOS 14 or later,
with source published under GPL-3.0-only. Highlights since the private test builds:

- Version checks never call software up to date when its installed version cannot be read; "2.0" equals "2.0.0", prereleases sort below their release, and an npm `latest` tag older than an installed prerelease is not offered as an update.
- Scans read only the start of each app executable; the CLI ignores relative `PATH` entries.
- Clearer plurals and word order in seven languages, collapsible technical details in the inspector, a native accent-colour picker, a Help menu and keyboard shortcuts.
- Software catalog revision 14 (364 rules) is bundled and served from the product site; a site that lags behind the bundled catalog no longer produces a warning.
- Sparkle asks once whether to check for Update Atlas updates automatically.
- MCP integration was removed from the release; the read-only CLI and Agent Skill remain.

### Earlier private builds

### Added

- GOG/Epic/Heroic installed-game discovery, additional native manager folders and live CrossOver/Whisky bottle environments.
- Discovery Settings for selected/external folders and optional current-connection Docker inventory; shared CLI preferences, per-command overrides and local discovery facts.
- Separate Docker object kinds/state/image identity and counts, with explicit unavailable-source diagnostics and no inferred container updates.
- Cancellable scans with progress phases, partial-discovery diagnostics and inventoried/verified/unverified coverage counts in the GUI and CLI.

### Removed

- User-inventory JSON coverage reports, including email drafts, local preview/export/copy, CLI `report preview`, and the feedback email configuration. Catalog candidates are researched from public sources instead.

### Fixed

- Package subprocess deadlines and output limits; timed-out or cancelled commands and their children cannot hold the scan stdout open indefinitely.
- GUI/CLI prerelease preference parity and inaccurate automatic catalog-queue wording.
- Inspector owner/source actions now precede technical details; built-in catalog use no longer implies a required custom URL.

### Previously prepared

- Searchable native catalog Settings with a source summary and remote URL drafts applied explicitly.
- CLI update/kind/owner/descendant filters and canonical versus returned summary counts.

- Optional development support links, official sidebar button artwork and a persistent, dismissible support sheet shown once after three qualifying scans.
- Native AppKit inventory headers with drag resizing, double-click fitting, width persistence, visibility controls and horizontal scrolling; reorganized sidebar categories. Native configuration/persistence regression coverage is present; visual runtime checks remain separate.

- Native macOS application inventory and update-source classification.
- Status and update-source grouping.
- Nested Unity Editor discovery under Unity Hub.
- Versioned HTTPS remote catalog with validation, rollback protection, and cache fallback.
- A purpose-built application icon representing software inventory and update sources.
- Open-source repository documentation and contribution templates.
