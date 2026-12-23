# Homebrew proof of concept

Run `python3 Apple/Proofs/Homebrew/probe.py` from the project root. Use `--brew /path/to/bin/brew` for another installation. The probe reads the selected Homebrew installation and prints JSON; it does not install or update anything.

The probe checks the executable and Homebrew source layout, reads `brew --version`, and uses `brew info --json=v2 --installed`. Formulae with `installed_on_request: true` go to `directInstalls`; formulae with `false` go to `dependencyPackages`. Casks go to `directInstalls`. For formulae with multiple kegs, `linked_keg` selects the active installation when present.

Observed on the development Mac on 2026-10-30: Homebrew 7.0.11 at `/opt/homebrew/bin/brew`; 24 requested installations and 46 dependency formulae. No casks were installed. These are local observations, not a guarantee about other machines.

Source comparison on the same date exposed the cache trap: locally installed Node was `26.12.1_1` and `brew info --json=v2 --installed` reported `outdated: false`, while the official API returned `26.13.0` with formula revision `1`. The source resolver therefore reports `26.13.0_1` as available. The official `Homebrew/brew` latest release and installed manager were both `7.0.11` at this check.

Current source policy: `brew info --json=v2 --installed` establishes ownership, tap, pin state, and installed package version. Its locally cached `outdated` field does not decide the update status. For each unpinned package from `homebrew/core` or `homebrew/cask`, Update Atlas fetches the matching item from Homebrew's official JSON API, verifies the tap, token and generation date, then compares versions. Formula revisions are included as `_N`; ambiguous versions and third-party taps remain unresolved. A failed network check is reported as a failure, never as current. Homebrew itself uses the official `Homebrew/brew` stable GitHub release as its version source. The update mechanism label is `Homebrew`.

The manager row, requested formulae/casks and dependency formulae remain separate. Node/pyenv environments nest beneath their Homebrew owners. Homebrew's `bin/npm` has a second symlink inside the Node keg; ownership matching uses the first hop so npm appears beneath Node. Installed inventory identifiers remain unchanged when tap metadata is added, so older saved history can still match these items.
