# Node, npm, npx, global packages and agent skills

The read-only proofs in `Apple/Proofs/NodeNPM/` and `Apple/Proofs/AgentSkills/` ran on 2026-10-30. No package installation, registry query, `npx` execution or skill update was requested.

| Local installation | Observed version | Ownership in Update Atlas |
| --- | --- | --- |
| `/opt/homebrew/bin/node` | Node `26.12.1` (Homebrew formula revision `26.12.1_1`) | Homebrew-managed Node formula, already inventoried by the Homebrew scanner |
| `/opt/homebrew/bin/npm` and `npx` | npm `11.20.0` | One npm manager row beneath the Homebrew Node formula; npx is a command of that same npm package |
| `~/.local/bin/node` | Node `26.8.1`, resolved inside `~/.hermes/node` | Separate Hermes-managed Node runtime; version read from its local Node header |
| `~/.local/bin/npm` and `npx` | npm `11.19.0`, resolved inside `~/.hermes/node` | One npm manager row beneath the Hermes Node runtime; npx is a command of that same npm package |
| `~/.local/lib/node_modules` | `cf 1.0.0-beta.12`, `@revenuecat/cli 0.1.4` | Two top-level global npm packages beneath the user npm environment; npm's `outdated -g` supplies current status when available |
| `/opt/homebrew/lib/node_modules` | No additional global package | No package children beneath the Homebrew npm environment |

The `skills` executable used by `npx skills` is present in npm's temporary execution cache. That cache is not an installed global package and is not an update target. The skills CLI's global lock at `~/.agents/.skill-lock.json` records 41 skills; all 41 corresponding `SKILL.md` files exist under `~/.agents/skills/`. Update Atlas inventories each recorded skill as an extension with its source and local file evidence. A lock record alone or a directory without the file does not prove installation. No semantic version or upstream update state is claimed from the lock's content hash. `npx skills check`/`update` are explicit skills CLI operations, not background scans.

Homebrew owns the Homebrew Node formula and its bundled npm. Hermes owns its separate Node runtime and bundled npm. npm owns each top-level global package in its configured prefix. `npx` is npm's command for executing packages, often from a cache, and does not create a durable global installation by itself. Skills installed through it persist as files and a skills lock, outside npm's global package inventory. These identities remain separate in GUI and CLI JSON; the scanner never executes an installer.

Project-local dependencies under arbitrary `node_modules` directories are not included in this iteration. Their manifest/lockfile scope needs to be limited to an explicitly selected project root; they should be represented as project children rather than global software or new package managers. A lockfile names desired/resolved dependencies but does not itself prove a package is installed, so each installed row would also require a matching local package directory and metadata. Dependency updates would remain project-owned and would not be run globally.

References: [npm exec and npx cache behavior](https://docs.npmjs.com/cli/commands/npm-exec/), [npm global outdated and update](https://docs.npmjs.com/updating-packages-downloaded-from-the-registry/), [skills CLI installation and commands](https://www.npmjs.com/package/skills).
