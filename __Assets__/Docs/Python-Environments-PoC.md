# Python environments — discovery PoC

## Inventory model

| Item | Parent in Update Atlas | Installed-version evidence | Update status |
| --- | --- | --- | --- |
| `pyenv` installed with Homebrew | Homebrew | Homebrew formula receipt | Homebrew formula status |
| Python installed by pyenv | `pyenv` formula when verified | That Python's `--version` and `sys.prefix` | Manager-owned; no automatic install |
| Python installed with Homebrew | Homebrew Python formula when verified | That Python's `--version` and `sys.prefix` | Homebrew owns the runtime |
| Conda/Anaconda environment | Separate Conda environment row | Local `conda-meta` receipts | Installed version only; update availability unverified |
| Conda-installed package | Its Conda environment | Exact package receipt | Update availability unverified |
| pip-installed package | Its exact Python or Conda environment | That interpreter's `pip list --format=json` | `pip list --outdated` in an online scan, if it completes |

Conda and Anaconda are not a Python library inside pyenv. A Conda distribution provides its own environment manager; each environment can contain its own Python and packages. Pyenv can install an Anaconda distribution under `~/.pyenv/versions`; its Conda environment becomes a child of pyenv when pyenv's Homebrew receipt is verified. We use the exact environment prefix as the ownership boundary. The same package name in two environments becomes two inventory items. A package with a Conda receipt remains Conda-owned even when pip also lists it; a pip-only package in the same environment remains pip-owned.

The existing pip inventory IDs continue to use their original interpreter path and package name; parent IDs are added without renaming persisted IDs. `pip list --not-required` was removed because it omits installed dependencies. The app still omits pip, setuptools and wheel from package rows as bootstrap tools. Local Conda receipts are available in offline mode. Pip package discovery needs the exact interpreter to run and therefore remains an online/full-scan step, though `pip list --format=json` itself does not query a package index. `pip list --outdated` may query one.

No Python, Conda, or pip update command is offered in this iteration. A pyenv Python version is not silently overwritten; a new Python version normally creates a separate installation. Conda's local receipts cannot establish a newer channel version, so the app marks their updates as unverified.

## Local evidence, 2026-10-30

- Homebrew `pyenv` is installed at version 2.8.13.
- `~/.pyenv/versions/3.15.0` contains Python 3.15.0 and pip 26.2.1.
- Homebrew has a separate Python 3.15.1 with certifi 2026.10.23 and pip 26.2.2.
- No Conda/Anaconda installation was found in the checked default roots, so there is no live Conda acceptance result on this Mac. The synthetic receipt fixture covers the Conda/pip ownership split; its Swift test awaits an authorized Xcode build/test run.

Run the read-only probes with `python3 -B Apple/Proofs/PyenvPython/probe.py` and `python3 -B Apple/Proofs/CondaPython/probe.py` from the repository root. The probes print local inventory evidence and never install or update software. The small Swift tests under `Apple/UpdateAtlasTests/PythonEnvironmentTests.swift` cover the runtime grouping and Conda receipt parsing when the project is next built.

Conda discovery shares the caller's scan cancellation/deadline in both online and offline paths.
A stopped scan retains only fully read environments with their package/parent links. Offline
receipt discovery forwards the same verified pyenv installation ID, so CLI owner/descendant
filters keep the hierarchy used by online discovery. Persisted inventory IDs are unchanged.
