# CLI updater proofs

Each product has a separate, read-only `probe.py` under `ClaudeCode/`, `CodexCLI/`, `MuseCode/`, or `OpenCode/`. Run one from the project root with `PYTHONDONTWRITEBYTECODE=1 python3 Apple/Proofs/CLIUpdaters/<product>/probe.py`.

The probes report the exact installation path, local version evidence, and the command Update Atlas would offer after confirmation. They never invoke an update command. Claude, Codex and Muse versions come from native launcher targets or local launcher state. OpenCode runs only `--version` with auto-update checks disabled and isolated XDG directories under `.temporary_files/`; these directories are deleted afterward.

The probes report `updateStatus: notChecked` because a present version alone does not prove whether a newer release is available.
