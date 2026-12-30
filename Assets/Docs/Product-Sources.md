# Where installed and latest versions come from

Some products needed research before Update Atlas could check them: where the installed version is written,
who owns the update, and which public source to compare with. This page keeps the reason, the source and
what is still untested. It replaces the trial notes of October 2026 and their probe scripts, which stay in
the Git history of `__Assets__/Docs/` and `Apple/Proofs/` before the commit that added this page.

Two rules apply to all of them:

- A scan reads files and package-manager records. It never runs an updater, and it does not run a
  standalone tool only to learn its version.
- What cannot be proven stays *source pending*. An unreadable version, an unknown channel or a source that
  is older than the installed version is never shown as Up to Date.

## Command-line tools with their own updater

| Tool | Installed version | Latest version | Command after confirmation |
| --- | --- | --- | --- |
| Claude Code | Directory of the native versioned link | Anthropic's [latest](https://downloads.claude.ai/claude-code-releases/latest) or [stable](https://downloads.claude.ai/claude-code-releases/stable) pointer, chosen by `autoUpdatesChannel` in the user's settings | `claude update` |
| Codex CLI | Standalone `current` release link | [Stable GitHub release](https://api.github.com/repos/openai/codex/releases/latest), tags `rust-v…` only | `codex update` |
| Muse Code | The launcher's version file | None | `muse --version` with `MUSE_SYNC_UPDATE=1`, which makes the launcher check at once |
| OpenCode | Unknown until the user runs Check & Update; kept while the binary is unchanged | None for the CLI | `opencode upgrade` |
| Antigravity CLI (`agy`) | Unknown until the user runs Check & Update | Google's macOS manifest | `agy update` |

**Check & Update** checks path and ownership again, runs the fixed command without a shell, and reads
`--version` before and after. Only a newer installed version counts as an update; an exit code of zero or
the word "updated" does not. Muse's launcher behaviour was read from the launcher, its help does not
document it.

Sources: [Claude Code setup](https://code.claude.com/docs/en/setup),
[OpenCode CLI](https://docs.opencode.ai/docs/cli/), [Muse Code](https://dev.meta.ai/docs/overview),
[Antigravity CLI](https://antigravity.google/docs/cli/troubleshooting/).

## Hermes Agent and Hermes CLI

The CLI is a launcher for the Agent's source checkout, so it is shown beneath the Agent with the same
version and owner. An official checkout follows the stable channel unless its configuration says `main`:
stable compares the installed release tag with the latest GitHub release, `main` compares the commit. A
detached `HEAD` on a release tag is normal. Unknown origins, channels and checkouts without a tag stay
pending. `hermes update --check` is not used, because it can fetch and write Git data.

Source: [Hermes updating guide](https://github.com/NousResearch/hermes-agent/blob/main/website/docs/getting-started/updating.md).

## Google apps

Gemini, Antigravity and Antigravity IDE are three separate bundle identities. Homebrew's cask can lag
behind, so it cannot confirm an update alone; [Publisher packages](Technical-Notes.md#publisher-packages)
describes the publishers' own services. Gemini CLI is an ordinary global npm package.

## Android Studio plugins and SDK packages

User plugins and SDK packages appear beneath Android Studio, read from the settings folder of the current
release and the SDK folder it selected. SDK updates come from `android sdk list`. Plugin updates come from
the JetBrains Marketplace, asked for this exact build; that lookup has no documented public contract, so an
unexpected answer leaves the plugin pending. Bundled plugins are omitted, they update with the IDE. Update
Atlas installs neither.

Sources: [SDK list](https://developer.android.com/tools/agents/android-cli/commands/sdk_list),
[managing plugins](https://www.jetbrains.com/help/idea/managing-plugins.html).

## Canva and Affinity

Affinity 3 is compared by build number with the Sparkle feed its publisher runs; the cask is the fallback.
It has no Sparkle action here, because the bundle does not contain a feed address and key. Affinity
Designer, Photo and Publisher 2 [receive no more updates](https://www.affinity.studio/download), so they are
shown as unsupported instead of Up to Date. Canva Desktop is compared with its cask and updates itself.

## Homebrew

`installed_on_request` separates what the user asked for from dependencies; see Homebrew's
[inventory guide](https://docs.brew.sh/Homebrew-Inventory-and-SBOM). Dependencies can report a newer version
but have no update button of their own. Homebrew's own version comes from `brew --version`, so it is unknown
offline. A cask owns an app only when its metadata names that exact `.app`.

## Node, npm and agent skills

Each Node installation keeps its owner: Homebrew's formula and the runtime inside Hermes are different rows.
npm belongs to its Node, and `npx` is a command of npm, not a second package manager. Global packages belong
to their exact npm folder. The `npx` cache is not an installation.

Agent skills are read from `~/.agents/.skill-lock.json`, and only when the skill's file exists. The lock
holds a content hash and no version, so no update is claimed. Dependencies inside projects are not scanned.

Sources: [npm exec](https://docs.npmjs.com/cli/commands/npm-exec/), [skills CLI](https://www.npmjs.com/package/skills).

## Python and Conda

The environment folder is the boundary: the same package in two environments is two items. A package with a
Conda receipt belongs to Conda even when pip lists it too. `--not-required` is not used, because it hides
installed dependencies; only pip, setuptools and wheel are left out. Conda receipts prove an installed
version and nothing about a newer one. No Python, Conda or pip update command is offered: a new Python
version is normally a separate installation.

## Ollama and Cloudflare CLI

`ollama` is shown beneath the Ollama app only when its link points into that app, and takes the app's
version from there. A standalone `ollama` keeps its own row with no invented version. `cf` is the npm package
of that name, shown as Cloudflare CLI (cf). Sources: [Ollama on macOS](https://docs.ollama.com/macos),
[Cloudflare CLI](https://developers.cloudflare.com/cf/get-started/).

## Not tested on a real installation

No check on a real Mac is recorded for these; only tests with prepared data cover them:

- a real update run of Claude Code, Codex, Muse, OpenCode or `agy` from the app;
- an installed Antigravity IDE, Canva Desktop, Affinity 2 or Conda.
