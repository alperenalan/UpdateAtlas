# Agent skills proof

Run `python3 -B Apple/Proofs/AgentSkills/probe.py`. It reads the global skills lock and checks whether each installed `SKILL.md` exists. It does not read skill instructions, execute `npx`, or check upstream versions.

Build 43 groups valid installed skills under a `skills` inventory row in both the app and CLI. A lockfile entry alone does not establish an installation: its `SKILL.md` must exist.
