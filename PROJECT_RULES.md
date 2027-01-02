# Update Atlas: this project's own rules

`README.md` says what the app is and how to build it. This file holds what an agent must know
before changing something. Work items are in Jira ATLAS, lasting knowledge is in Confluence; the
README links both.

## This repository is public

- Read the whole diff before a push, the commit message too: no keys, personal paths, private
  notes or other companies' logos.
- Private files are hidden only by folder name. When one moves, change `.gitignore`,
  `Assets/Scripts/check_public_tree.py` and `Assets/Scripts/backup-private-notes.sh` in the same commit.
- After editing `Assets/Docs/Private/`, run `sh Assets/Scripts/backup-private-notes.sh`. No normal
  commit saves those files.

## What reaches people

- A push to `main` that changes `Web/` publishes the site at once. Installed apps read their update
  feed and catalog from there, so each such change needs Alperen's word.
- Installed copies know only the feed URL, its fallback, the catalog URL and the Sparkle public key
  they shipped with. The fallback is `Web/site/appcast.xml` on `main`, read from GitHub while the
  site is down: never move that file or rename the repository or the branch. Never change these, edit an old feed item, remove a catalog entry or lower its revision.
- For a release, the ZIP is public first and the feed changes after it. The steps are in
  `Assets/Docs/Private/Publishing.md`, on Alperen's Mac only.
- Cloudflare's build command calls files in `Assets/Scripts/` by path and is set only in its
  dashboard. Moving those files means changing it too.

## Never changes

- The bundle ids `com.alperenalan.updateatlas`, `.dev` and `.cli`, the saved setting keys, and the
  files `installation-history-v1.json` and `catalog-v1.cache.json`. Add a new key with a default;
  never rename one. Test over an older store.
- CLI output is schema 1: fields are added, never renamed or removed.
- The catalog schema's `$id` keeps its old `__Assets__` path. It is an identifier, not a file path.

## What the app may claim

- A false update is the worst bug here. "Up to Date" and "update available" need a verified check;
  anything else stays labelled as unverified.
- Match software by bundle id, signing team or package id, never by its visible name.
- The catalog holds data only: no commands, no installers.
- A scan never installs anything. An update starts only after the user confirms it.
- The software list never leaves the Mac.
- The app and the CLI show the same facts: change and test both.

## Texts and look

- App and site texts exist in seven languages, and each changed line needs the reads described in
  `Assets/Docs/Localization/README.md`. Never write a verdict for another reader.
- Site pages are generated: edit `Web/site_copy.psv` or `Web/generate_site.py`, never the HTML.
- The look is native macOS: system components, colours and fonts.

## Building and testing

- The Xcode project is generated. After adding, renaming or deleting a file run
  `xcodegen generate --spec Apple/project.yml`, then choose the `UpdateAtlasDev` scheme again. A file
  the CLI uses must also be listed under `UpdateAtlasCLI` in `project.yml`.
- Try changes in Update Atlas Dev. `/Applications/Update Atlas.app` is the copy Alperen uses.
- An Xcode build can rewrite `Localizable.xcstrings`. Commit only your own lines.
- Known test traps are in `Assets/Docs/Technical-Notes.md`. A CI run that fails with no steps never
  got a machine; start it again.

## Folders

- `Assets` and `Build` replace `__Assets__` and `__Builds__`. Do not create the old folders again:
  `check_public_tree.py` refuses them.
- Finished builds go in `Build/v<version>-build-<number>-macos/`. Git ignores the folder.
- No plans, session logs or backlogs in Git: work goes to Jira, lasting knowledge to Confluence.
