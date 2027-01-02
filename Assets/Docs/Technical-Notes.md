# Update Atlas — technical notes

Detailed behaviour notes for contributors. The overview is the root [README](../../README.md).

## What works

- Scans `/Applications` and `~/Applications`; macOS system application folders are optional. Settings > Discovery can add up to 16 application/game-library folders, including mounted external disks. Traversal is bounded, nested app contents and child symlinks are skipped, and canonical locations deduplicate.
- Reads GOG Galaxy's installed table, GOG game manifests, Epic `.item` manifests and Heroic Epic/GOG installed records. A live payload is required; owned/download-only records and removed games do not become installations. Native bundle versions remain separate from store manifest versions.
- Finds Setapp applications, legacy JetBrains Toolbox IDE roots and Adobe applications nested in reviewed application folders. Current Toolbox apps in `~/Applications` are already scanned normally; an IDE's bundle ID alone never proves Toolbox ownership. Custom manager install folders can be added explicitly.
- Lists live CrossOver/Whisky bottle environments, including external Whisky paths registered in `BottleVM.plist`. It does not crawl arbitrary Windows programs or execute Wine.
- Offers off-by-default Docker discovery through the current Docker CLI connection: context, Compose project/service, running/stopped containers, immutable image identity/platform and volume names. No daemon auto-start, pulls, guest execution, registry queries or collection of environment/mount/credential data. Only the two Compose identity keys are projected from labels, never the full label map. Containers and images are distinct local objects and do not inflate application counts. Offline/permission/malformed-result failures remain visible diagnostics.
- Discovers Unity Editor installations nested under Unity Hub.
- Discovers games in Steam's default and configured library folders from live installation manifests, plus common GOG library folders; App Store and standalone games are recognized from their bundle category. A newer Steam `TargetBuildID` is shown as a client-owned update, while a missing target remains manager-owned rather than falsely current.
- Classifies Steam, GOG Galaxy, Prism Launcher, Epic Games Launcher, and GeForce NOW by their bundle IDs as Game Client items. They appear in the games view and keep their own update mechanism and installation ownership; a Homebrew-owned client also remains in Homebrew Installations.
- Matches Homebrew Cask applications against the exact app targets reported by Homebrew.
- Inventories requested Homebrew formulae, global top-level npm packages, Python environments and their installed pip packages (including dependencies), Conda environment receipts, persistent pipx and uv tools, and Cargo-installed binaries. Multiple known npm and Python environments stay distinct.
- Finds reviewed standalone CLI footprints at their documented default paths. Broken launchers appear as installation remnants, not installed tools. Discovery does not execute binaries. Verified Claude Code native links and Codex CLI standalone release links expose installed versions; Anthropic's configured release-channel pointer and OpenAI's stable GitHub release provide update comparisons. Other tools still need product-specific version evidence and sources.
- Detects App Store receipts, Sparkle, Squirrel/Electron, Google Updater, external managers, and system-owned apps.
- Separates Hermes Desktop from a live, source-installed Hermes Agent. An Agent checkout is compared by release tag or, on the `main` channel, by Git commit; placeholder desktop versions are never compared with Agent releases. A packaged desktop build is checked against the source named in its own bundle, and stays source-pending without one.
- Checks Homebrew, global npm, installed pip packages, public Sparkle appcasts, and official Chrome channel versions. Conda receipts establish installed versions only; pipx, uv tool and Cargo inventory is shown as source-pending until a verified latest-version provider is available.
- Reads Android Studio's complete release version from its own bundle and checks Google's official stable release page first. Homebrew is only a guarded fallback; its extra package revision cannot trigger a false IDE update.
- Checks qBittorrent against the macOS DMG section of its official download page, not its newer cross-platform source tag.
- Tracks provider coverage separately from update availability, including installed/latest versions, source, and check time.
- Supports ordered, validated provider chains and automatically falls back when a preferred release source is temporarily unavailable.
- Normalizes Stable, LTS, RC, Beta, Alpha, Canary, Nightly, and vendor-defined release channels; Stable installs do not receive prerelease suggestions without explicit opt-in.
- Shows release-channel badges in the inventory and inspector, and carries channel metadata through Sparkle, GitHub, manager, and catalog checks.
- Suppresses false updates when the provider returns the same installed and latest version.
- Uses an AppKit table for native column headers, drag resizing, double-click width fitting, sort indicators, column visibility controls, row selection and Up/Down keyboard navigation. Column widths persist; narrow windows scroll horizontally instead of redistributing widths.
- The sidebar lists **Updates**, **History** and the categories of the **Library**, with a compact support link below. Settings open from the app menu (⌘,). A footer reports a partial scan and lists what could not be checked.
- Groups the inventory by provider support, update status, or update source.
- Offers a Company menu and column for installed software whose publisher can be identified from the catalog or specific local identities. The Company filter combines with search and retains owner rows needed for hierarchy; it does not alter update matching. Apple uses the system-provided symbol and every other company a text initial; see [the branding notes](branding.md#company-names-and-logos).
- Updates lists only confirmed updates, one row each with the version change and one recommended action, in two groups: what Update Atlas can install and what needs a step from the user. The details of an update list what happens if it is chosen. New major versions wait in their own section. Rejected candidates are listed with the reason. While a scan runs, confirmed results appear as they arrive.
- The Library holds every scanned source. The sidebar narrows it to apps, games, command-line tools, packages, extensions and mods, or everything else; company and mechanism filters are in the toolbar menu. A row shows what the item is for under its name, and a symbol only when its status needs attention.
- Keeps update status separate from mechanism coverage. Updates is the default launch page and can be changed in Settings.
- Lives in the macOS menu bar by default when the main window is closed, preserving existing saved preferences. The menu lists confirmed app/game/package updates with local application icons (kind symbols for non-app items); choosing one reopens its detail. The badge and menu bar presence remain configurable. Quit explicitly exits the app.
- Updates and its count span the complete inventory, including games, game clients and manager-owned packages, and use the same confirmed results as the menu bar.
- Shows the evidence behind every result as steps: installed version, source, fit for this Mac, comparison. They are under **How was the update checked?**; a failed or doubtful step is also shown outside it. **Report a wrong update** opens a prefilled public GitHub form in the browser; the app sends nothing itself.
- Excludes applications managed by macOS by default; the standard tabbed Settings window can opt them in.
- Uses a seven-language String Catalog while preserving vendor names and technical identifiers.
- Introduces its read-only behavior on one first-launch page, with the language and the optional daily check.
- Labels the active catalog source and distinguishes empty searches from genuinely confirmed no-update results.
- Checks the fixed official HTTPS catalog at launch, before online checks, and every six hours while running, including menu-bar-only operation. Conditional requests, integrity validation and a bundled fallback protect offline use; no inventory is uploaded.
- Ships a first verified catalog rule for signed Google Chrome Stable installations and resolves versions through Google's public Version History API.
- Presents the fixed catalog source, revision and active-rule counts in native grouped Settings, with searchable publisher/app rules.
- Lets users disable catalog matching globally or toggle individual rules; official catalog checks continue, while disabled rules do not participate in classification.
- Ships one purpose-built Finder and Dock icon representing an inventoried software package.

## Run

```sh
cd Apple
xcodegen generate
open UpdateAtlas.xcodeproj
```

The project targets macOS 14 or newer on Apple silicon (`arm64`). Intel-only and universal Update Atlas binaries are intentionally out of scope, while Intel applications and package-manager environments installed on an Apple silicon Mac remain valid inventory inputs. The app sandbox is intentionally disabled because the app needs read access to application bundles outside its container.

The app bundles a read-only `update-atlas` command-line tool. Choose **Update Atlas → Install Command Line Tool…** to review the destination, command examples and PATH guidance, then press **Install** to link it into `~/.local/bin` (no administrator access or shell profile changes). The top-right close button or Escape dismisses the explanation without installing; existing files or other tools are never overwritten. Add that directory to your shell's `PATH` if needed. `update-atlas scan` prints a path-free JSON inventory without refreshing the app catalog or checking app version sources; `update-atlas check` additionally refreshes configured sources and checks versions. **`scan` is not guaranteed offline:** package-manager inventory invokes tools such as `npm outdated` and `pip list --outdated`, which may contact their configured registries. Use `scan --offline` or `check --offline` for local-only discovery without launching package managers or fetching sources. Homebrew/npm local receipts and Conda environment receipts are included; other package environments and Docker are explicitly skipped. Offline checks never claim a verified latest version. Use `--include-system` to include macOS apps and `--include-paths` only when local paths and provider details are needed. The response has `schemaVersion: 1`, opaque IDs, and a `checkPerformed` flag. The CLI never installs third-party updates. The optional additive `updateAction` identifies a GUI action: `sparkleConfirmation`, `homebrewConfirmation`, `microsoftAutoUpdateConfirmation`, `cliUpdateConfirmation`, `publisherPackageConfirmation`, or `appStorePage`. Manager availability and target eligibility use the same policy in GUI/CLI; identity/ownership/running-app checks are repeated when requested. The CLI exposes no installation command.

Output filters can be combined: `--updates-only`, `--kind KIND`, and either `--manager OPAQUE_ID` (owner plus descendants) or `--children-of OPAQUE_ID` (descendants only). Obtain IDs from an unfiltered inventory. Unknown owner IDs fail with exit code 2; an existing owner with no matching children returns an empty `items` array successfully. Filtering occurs after scanning/checking, so it does not limit network access or scan scope.

Node installations retain their actual owners: Homebrew's `node` formula is separate from a Hermes-bundled Node runtime. Each verified npm installation has a manager row with its `npx` executable as evidence; npx is part of npm, not a second package manager. Global top-level packages are children of their exact npm environment. The skills CLI can be invoked through npx without becoming a global npm package: installed skills are read from the global skills lock only when their skill file exists. Their upstream versions remain unverified. See [Product sources](Product-Sources.md#node-npm-and-agent-skills).

Python environments are children of their observed installer when that link can be verified: this Mac's Homebrew `pyenv` owns its installed Python version, while Homebrew's Python is a separate installation. Pip packages belong under the exact Python environment; the list includes dependencies, although pip, setuptools and wheel are omitted as bootstrap tools. Conda environments are separate rows built from local `conda-meta` receipts, with Conda-recorded packages beneath them. Packages reported only by that environment's pip are also children of the Conda environment and retain pip provenance. The scanner does not infer a Conda update from an installed receipt or run an update command. See [Product sources](Product-Sources.md#python-and-conda).

```sh
update-atlas check --updates-only
update-atlas scan --kind package
update-atlas check --children-of OPAQUE_ID --updates-only
```

`scan` and `check` now show live progress immediately on **stderr when it is a terminal**:
a moving status line with elapsed seconds, the current package-environment/discovery stage,
and completed/total items during source checking. Long commands keep the indicator moving;
the completion line includes inventory/returned counts and any partial-scan warning count.
JSON still arrives as one schema-v1 document on stdout after completion. Redirecting stdout
to a file or `jq` keeps progress visible if stderr remains attached to the terminal. When stderr
is redirected, automatic progress is silent. Use `--progress` to force newline-based progress
in logs (with a heartbeat every five seconds), or `--no-progress` to disable it everywhere.
`TERM=dumb` gets plain lines instead of terminal escape sequences. Progress contains no local
paths and does not change scanning, filters, deadlines, JSON fields or exit codes.

```sh
update-atlas scan > inventory.json         # progress remains visible on the terminal
update-atlas check --progress > results.json 2> progress.log
update-atlas scan --no-progress | jq '.summary'
```

The current source resolves the executable's symlink before locating the containing app's
catalog and version metadata. Shell installation through `~/.local/bin/update-atlas`, relative
link chains and renamed app bundles use the actual app resources. Commands validate the usable
local catalog before starting package discovery; an absent/invalid catalog still exits with code
3 with a schema-v1 JSON error envelope. No catalog is adopted from the caller's current directory.

Schema-v1 output adds a `summary` object: `inventoryItemCount`, `availableUpdateCount`, `sourcePendingCount` and `checkFailedCount` describe the full inventory; `returnedItemCount` and `returnedUpdateCount` describe the filtered output. Existing item fields and opaque-ID hashing are unchanged. Counts represent inventory items, including managed children, rather than a count of top-level apps. New consumers should tolerate additive JSON fields. The additive `coverage` object counts full-inventory items, verified current/newer versions, unverified items, failed checks and manager-owned items; `scanDiagnostics` exposes path-free discovery failures. Partial scans retain their JSON but exit with code 5. Expected offline skips and source-pending versions alone are not failures. Invalid CLI arguments return a JSON error and code 2. `--fail-on-updates` returns code 10 for otherwise complete results containing confirmed updates; cancellation returns 130. See the [CLI contract](CLI-Contract.md) for precedence and all commands.

The CLI supports a real offline mode, allowlisted shared settings, folder preferences and catalog matching/rule management. The official catalog source is fixed. Watch mode remains deferred; background checks belong to the running GUI app. `scan` and `check` return JSON to the local caller; the CLI has no catalog-coverage report command or submission action. New discovery, classification, version checks and status fields must be supported and regression-tested in both GUI and CLI before an iteration is considered complete; visual-only features do not need a terminal equivalent.

The first release includes the read-only CLI and an optional Agent Skill. The app menu and Settings explain the link and PATH and install it. Copy `SKILL.md` from Settings, or print it with `update-atlas skill`. The skill instructs an AI coding assistant to use local CLI commands; MCP integration is deferred.

For direct distribution, use an Xcode archive and Developer ID export with [`Apple/exportOptions.plist`](../../Apple/exportOptions.plist), then notarize the exported app, staple its ticket, and create the ZIP. A plain `xcodebuild build` can leave Sparkle helpers ad-hoc signed and is not a distribution artifact. Verified ZIPs and DMGs are published as this repository's versioned GitHub Releases assets. The app's stable client-facing signed feed and catalog URLs live on `updateatlas.alperenalan.com`; publication copies are staged and checked against those URLs.

Scans remain read-only and run at launch, on request or on an explicitly enabled 1/3/6/12/24-hour schedule (default interval 6 hours). The schedule only runs while Update Atlas is running, including with its main window closed in the menu bar. It pauses during sleep, performs at most one overdue check after wake, avoids overlapping scans/install sessions and stops on Quit. Eligible standalone Stable Sparkle apps have an explicit GUI update action: their embedded HTTPS feed/EdDSA key and valid installed code signature are required, the app must be closed first, and Sparkle asks before downloading/installing. Homebrew-owned Stable items and supported Microsoft AutoUpdate apps additionally have explicit manager confirmation flows described below. App Store apps open their identity-matched product page. No real third-party installation has been verified yet. Firmware, full game-client breadth and CLI watch remain later scope. Scans share a time budget, report progress in the GUI and preserve the previous GUI inventory on cancellation; package subprocesses also enforce per-command deadlines and output limits.

## Traps when testing

- **A language launch argument stays.** Starting the app with `-app.language.code ru` saves that language and
  the app's own `AppleLanguages` value. Afterwards choose System in Settings → General, or the menus stay in
  the test language.
- **Focus hides notifications.** With Focus or Do Not Disturb on, no banner appears, and a screenshot of the
  screen cannot show that the notification was delivered. Open Notification Center to check.
- **Tests that hang before they start** ("test runner hung before establishing connection") can be waiting for
  the macOS question about access to the Documents folder. Someone has to answer it on the screen.
- **A CI run that fails with no steps and no log** never got a machine. Read the run's annotation first: it was
  an account limit in October 2026 and a shortage of macOS arm64 runners in December 2026.
- **An alert that opens empty.** `NSAlert.runModal()` called inside a `Task` holds the main queue, so the window
  shows without its text and buttons. Use `await alert.present()`, which starts the alert from the run loop.
- **A build that Xcode cancels, or a run with 0 tests**, right after `xcodegen generate`: the project was reloading.
  Generate first, then build.
- **An app opened from Finder has a short `PATH`** (`/usr/bin:/bin:/usr/sbin:/sbin`). Opened from a terminal it
  inherits the long one, so a missing npm or Node does not show. To test like Finder:
  `env -i HOME="$HOME" USER="$USER" PATH=/usr/bin:/bin:/usr/sbin:/sbin open "Update Atlas Dev.app"`.
- **The `update-atlas` file beside the built app is not the one that ships.** It does not find the bundled catalog
  and reports other results. Test the one in the app, `Contents/MacOS/Helpers/update-atlas`.
- **An Xcode build rewrites `Localizable.xcstrings`** and drops the plain text that stands beside plural forms.
  `check_localizations.py` then reports those texts as missing. Restore the file and add only your own lines.

## Publisher packages

Some sources name the publisher's own ZIP or DMG together with its checksum: Electron feeds (`latest-mac.yml`,
SHA-512), Google's update service (SHA-256) and GitHub releases with exactly one possible Mac file (SHA-256
digest). For those apps `publisherPackageConfirmation` replaces the app after an explicit confirmation.

It is offered only for a standalone app with a signing team, in a writable folder, without an App Store
receipt, a package manager or a parent manager, and not for a new major version. Before the installed app is
touched, `PackageUpdateInstaller` confirms that the app is closed and still the one that was scanned, that
size and checksum match, that bundle identifier and team are unchanged, that the strict signature and
Gatekeeper's notarization answer are valid, and that the version is the announced one, newer, and fits this
macOS. The old app moves to the Trash; if the new one cannot be placed, the old one is put back. macOS may
ask for the App Management permission. The catalog never supplies a package, a checksum or a command.

An Electron app's `app-update.yml` is read from its bundle only for a public GitHub repository or an HTTPS
address on the `latest` or `stable` channel. Gemini's product ID and channel (`KSChannelID`) come from its own
bundle; the request to `update.googleapis.com` contains those two, the macOS version and the processor, not
the installed version. "No update" from that service is not treated as proof, so the catalog source is used.

The installer test needs a disposable copy of a notarized app:
`TEST_RUNNER_PACKAGE_APP=<copy.app> TEST_RUNNER_PACKAGE_TEAM=<team>`; without them it is skipped.

## User-confirmed manager updates

The app updates a verified, outdated Stable Homebrew formula/cask owned by
`/opt/homebrew/bin/brew` or `/usr/local/bin/brew`, whether the user installed it by name or it
came as a dependency; Homebrew keeps that role. It re-reads the installed record, version and
actual target, and refuses pinned formulae, prereleases and casks without a SHA-256 checksum.
Named `brew upgrade --formula/--cask` commands run directly without a shell, force/adopt/zap
or sudo; casks use `--no-quit` and `--require-sha`. Global cleanup and analytics are disabled for
this operation. Homebrew also updates what the package depends on and the outdated packages that
depend on it, because a new major version of a library would otherwise break them; the confirmation
says so. Homebrew's own installer scripts may run; macOS authorization remains the manager's job.

Two Homebrew traps, both seen on 2027-01-02:

- Without cleanup the old version stays in the Cellar, so `installed` lists several. The version in
  use is `linked_keg`, else the last one. Expecting exactly one reported successful updates as failed.
- The offered version comes from `formulae.brew.sh`, but `brew` installs from its own list on this
  Mac, which grows old because automatic refresh is off. When that list does not know the offered
  version, the app runs `brew update --auto-update` once and reads the record again. Less than the
  offered version is never reported as updated.

The app never closes the target forcibly. [Homebrew command reference](https://docs.brew.sh/Manpage).

**Check and Update with Microsoft AutoUpdate…** is available when the standard MAU `msupdate`
executable exists, for catalog-recognized, Microsoft-signed Word, Excel, PowerPoint, Outlook,
OneNote and OneDrive in their standard `/Applications` locations. Both target and MAU signatures
are rechecked. The confirmation explains MAU's existing configured channel; it is not altered.
A single compiled application ID is passed with `--install --apps ID --wait 600`, without
`--terminate`. MAU owns availability, downloads, authorization and installation. Its daemon can
keep an installation pending after returning; unchanged local versions are never reported as
successful installation. Teams and Edge have no adapter here. [Microsoft msupdate reference](https://learn.microsoft.com/en-us/microsoft-365-apps/mac/update-office-for-mac-using-msupdate).

Manager work runs off the main actor, streams bounded output below the inventory, prevents
concurrent scans/installers and keeps output available after completion. Quit is held until
an active manager command finishes, including when the menu bar is disabled. Commands have
bounded waits/output; timeout or failure explicitly warns that installation may be incomplete
or still pending in the manager. List rows have a prominent Update button for confirmed, eligible
Sparkle/Homebrew/MAU targets; reviewed standalone Claude, Codex, Muse and OpenCode CLIs offer a separately confirmed **Check & Update** action. App Store remains a page-opening action. After a cycle returns,
only that installation is reread and checked against its source. After a Homebrew update the app also
rereads the formulae whose `opt` link no longer matches the listed version, since the same update
changed them; other rows, the full-scan date and periodic scheduling stay intact. A batch counts an
item as updated when an earlier one brought it along.
An unreadable or replaced target becomes Check Failed; cancellation preserves prior results.
Only a changed installed version
(and no remaining outdated flag for Homebrew) is labeled verified. No unattended installation,
pip, pipx, uv, npm or Cargo update execution is included. Actual signed-app installs and native
authorization/UI behavior still need a separately authorized build and disposable-target test.

**Open App Store Page** opens the matching product link in the native App Store, with a web
fallback if the store app is unavailable. A fresh Apple lookup resolves missing links; bundle ID
must match and the returned link must be an HTTPS `apps.apple.com` product URL. Lookup failures
do not open a guessed or unrelated page. Updates remain App Store-owned.

## Update notifications

General Settings offers native macOS local notifications, independent of scheduled checks. They
default on for new or previously unset preferences, while an explicit off choice remains off.
When enabled, the app requests macOS permission before the first launch scan; scans never request it. Denied
permission offers a macOS Settings link; sound is off by default. Each clean completed scan emits
at most one digest for newly confirmed versions across apps, games, package managers and children.
Accepted version fingerprints and opaque item IDs persist on this Mac, so relaunches/repeated scans
or a source rollback do not reannounce a version. Failed delivery retains eligibility for a later
scan. Partial/cancelled scans do not notify. A single-item notification opens the item's detail;
a digest opens the update list. Scheduled scans do not count toward the support reminder.

No APNs backend or launch daemon is introduced; an optional macOS login item can start the app. CLI checks remain one-shot and do not
schedule or notify; they already expose the same update facts used for notification decisions.
Native macOS permission/banner and end-to-end sleep/window behavior still need signed-app testing;
service fixtures and a real AppKit timer are verified without changing the user's notification permission.

## Installation and update history

Update Atlas stores a local observation log named `installation-history-v1.json` in its UpdateAtlas
folder under the user's Library Application Support directory.
The first scan records a baseline without claiming that existing software was installed at that time.
Later scans record a newly detected item, an item seen again after absence, or a changed installed version. A successful
one-item reread after an update can record the version change immediately. The record is independent of update
availability: a newer version offered by a publisher is not an installed update.

The timestamp is when Update Atlas observed the item or version. It is not the time an installer ran, and earlier
installation times cannot be reconstructed. Cancelled scans do not modify the log. The main window
shows all events under **History**; each item's inspector shows that item's events.

Some sources can stay unreadable, for example a folder that macOS protects. The log continues without them:

- No item is marked absent while a source is unread.
- When a source fails for the first time, that scan records nothing. If the next scan reads it again, no change is lost.
- When it fails twice in a row, the log goes on without it. Unknown items in that scan, and in the scan that can
  read the source again, join the baseline without an event, because they may have been installed all along.

Older logs can hold the word for an unknown version, in the language of that time, as if it were a version. A value
without a digit is treated as no version, and such old events are not shown. The file itself is not changed.

The history includes apps, games and other versioned software in the inventory, but excludes containers and virtual
machines. The app does not upload this file. A missing file starts a fresh baseline; an unreadable or unsupported
file is preserved and history writes stop with an in-app warning.

## Remote catalog contract

The app reads a single HTTPS JSON document matching [`Assets/Contentgen/Catalog/catalog-v1.schema.json`](../../Assets/Contentgen/Catalog/catalog-v1.schema.json) from the fixed official URL `https://updateatlas.alperenalan.com/api/update-atlas/catalog-v1.json`. The catalog lives in `Web/site/api/update-atlas/catalog-v1.json` and is served as a static file.

The catalog is data-only: it cannot contain shell commands or executable install recipes. Entries match bundle identifier first and may additionally constrain signing team and path suffix. A monotonically increasing `revision` prevents a previously cached catalog from being silently replaced by an older revision.

To publish a complete new snapshot, stage and validate it with [`stage_channel.py`](../../Assets/Scripts/stage_channel.py), copy the staged catalog and hash contract into `Web/`, and run the catalog-gated site build. After publishing, compare the live HTTPS bytes with the staged hash. Keep the v1 URL available to installed clients if a later schema or host changes.

Bundled rules work offline. At launch, before online checks and every six hours while the app process runs, the client:

1. requests the fixed official HTTPS URL without using an HTTP cache;
2. uses `ETag` and `Last-Modified` for conditional requests;
3. limits the response to 2 MiB;
4. decodes and validates schema version, URLs, unique IDs, generation time, and revision;
5. atomically caches the accepted document with its source and HTTP validators;
6. falls back to the last validated cache, then the bundled bootstrap catalog.

Future catalog-based install flows must resolve candidates against `RemoteCatalogService.freshSnapshotBeforeUpdate()`. Current Sparkle updates use embedded bundle configuration, and current Homebrew/MAU commands are compiled into the app and revalidate local ownership immediately before installation; catalogs cannot provide install recipes.

Catalog entries may use the legacy singular `provider` field or an ordered `providers` array. The client tries the array in order, accepts the first successful channel-compatible result, and reports a retryable failure only when every configured source fails. Software identities without a source remain pending.

GitHub-backed monorepos can filter product-specific tag prefixes and extract a comparable semantic version from release names, avoiding stale `releases/latest` pointers and unrelated product tags. A `platformDownloadPage` provider can instead scope a version capture to one OS heading on an official download page; the bundled qBittorrent rule uses it so a Windows/Linux/source release cannot trigger a Mac update.

See the [catalog guide](catalog.md) for producer guidance and [`Assets/Contentgen/Catalog/example.catalog.json`](../../Assets/Contentgen/Catalog/example.catalog.json) for a minimal payload.

The local [catalog editor](../../Web/catalog-editor/README.md) provides searchable table and rule forms. It saves validated drafts outside Git and exports a complete JSON candidate for the existing staging and publication gates; it does not publish.

## Project shape

- `ApplicationScanner`: local app and nested-manager discovery, enriched with package-manager provenance.
- `PackageInventoryScanner`: bounded, direct-process adapters and parsers for Homebrew, npm, Python/pip, pipx, uv tool, and Cargo inventory.
- `DirectInstallScanner`: reviewed default-path checks for standalone CLIs (including Starship's documented direct-install locations), with broken-link and package-manager deduplication.
- `UpdateDetectionEngine`: deterministic classification with provenance-first precedence.
- `RemoteCatalogService`: transport, validation, rollback protection, and caching.
- `AppInventoryViewModel`: presentation state, grouping, filtering, and scan orchestration.
- `Assets/Contentgen/Catalog/`: public schema and an example producer output.
- `Web/catalog-editor/`: local browser editor for preparing validated catalog candidates.

## Repository

- `Apple/UpdateAtlas/`: application source and bundled bootstrap data.
- `Apple/UpdateAtlas/Assets.xcassets/AppIcon.appiconset/`: generated icon sizes; its 1024 px PNG is the high-resolution source.
- `Apple/UpdateAtlasTests/`: catalog transport, detection, version-provider, inventory presentation, and preference tests.
- `Assets/Contentgen/Catalog/`: public remote-catalog contract and sample data.
- `Assets/Docs/`: architecture, technical notes, product sources, CLI and catalog contracts, translation records, and the changelog.
- `Assets/Scripts/`: checks and release helpers.
- `.github/`: CI, issue forms, pull-request guidance, and the contributing and security notes.

## License

Copyright (C) 2026 Alperen Alan. Original application and CLI code, catalog data, site source, documentation and artwork in this repository are licensed under [GNU GPL version 3 only](../../LICENSE) (`GPL-3.0-only`). Distributed modified versions must meet its source and notice obligations. The license does not make an unofficial build an official Update Atlas release. Sparkle retains its own license and [third-party notices](../../THIRD_PARTY_NOTICES.md).


## Additional discovery in the CLI

`scan` and `check` use the same saved Discovery preferences as the GUI. Add `--folder /absolute/path`
(repeatable) for command-only roots; `--docker` or `--no-docker` overrides the saved Docker choice
without persisting it. Folder and Docker flags also work with the existing output filters. `--kind`
accepts `wineBottle`, `containerContext`, `composeProject`, `container`, `containerImage` and
`containerVolume` in addition to existing kinds. `discovery` is an optional additive schema-v1
object containing the source, role, platform/state and relevant store/image/service facts; paths
still require `--include-paths`. Docker objects and Wine bottles use `releaseChannel: notApplicable`
instead of a guessed software release channel. Parent IDs remain opaque and support `--manager`/`--children-of`.
A missing Docker CLI or unreadable Galaxy database is a diagnostic, never evidence of an empty
successful source. Docker image tags have no version comparison or update/install action.

Ollama CLI links are represented beneath the discovered Ollama app only when their exact
resolved binary matches that app. A bounded, identity-checked app plist supplies the version;
standalone binaries do not borrow it. The existing npm package cf is displayed as Cloudflare
CLI (cf), retaining its provenance-derived ID and npm-owned update evidence. These additions
do not introduce a CLI update action. See [Product sources](Product-Sources.md#ollama-and-cloudflare-cli).
