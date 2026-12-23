# Node and npm proof

Run `python3 -B Apple/Proofs/NodeNPM/probe.py`. The probe runs only `node --version` and reads npm package manifests and symlink targets. It distinguishes the Homebrew and user-prefixed Node/npm installations, shows the `npx` alias of each npm package, and lists global top-level packages. No installer or registry query runs.
