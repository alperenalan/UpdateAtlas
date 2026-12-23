#!/usr/bin/env python3
"""Read-only Homebrew inventory proof of concept for macOS."""

import argparse
import json
import os
from pathlib import Path
import re
import subprocess


def run(brew, *arguments):
    environment = os.environ.copy()
    environment.update(HOMEBREW_NO_AUTO_UPDATE="1", HOMEBREW_NO_ANALYTICS="1")
    result = subprocess.run([str(brew), *arguments], capture_output=True, text=True,
                            timeout=30, check=False, env=environment)
    if result.returncode:
        raise RuntimeError(f"brew {' '.join(arguments)} exited {result.returncode}: {result.stderr[:200]}")
    return result.stdout


def inspect(brew):
    prefix = brew.parent.parent
    repository = brew.resolve().parent.parent
    if not brew.is_file() or not any((root / "Library/Homebrew/brew.rb").is_file()
                                     for root in (prefix, repository)):
        raise ValueError("Homebrew executable and installation files were not both found")
    version_line = run(brew, "--version").splitlines()[0]
    match = re.fullmatch(r"Homebrew ([0-9][A-Za-z0-9.+-]*)", version_line)
    if not match:
        raise ValueError("Homebrew version output is not recognized")
    inventory = json.loads(run(brew, "info", "--json=v2", "--installed"))
    direct = []
    dependencies = []
    for formula in inventory["formulae"]:
        installed = formula.get("installed") or []
        if not installed:
            continue
        linked = next((item for item in installed if item.get("version") == formula.get("linked_keg")), None)
        current = linked or installed[-1]
        item = {"name": formula["name"], "kind": "formula", "version": current.get("version"),
                "outdated": formula.get("outdated"), "requested": current.get("installed_on_request")}
        (direct if item["requested"] else dependencies).append(item)
    for cask in inventory["casks"]:
        direct.append({"name": cask["token"], "kind": "cask", "version": cask.get("installed"),
                       "outdated": cask.get("outdated"), "requested": True})
    return {"manager": {"name": "Homebrew", "version": match.group(1), "path": str(brew)},
            "directInstalls": sorted(direct, key=lambda item: item["name"]),
            "dependencyPackages": sorted(dependencies, key=lambda item: item["name"]),
            "counts": {"direct": len(direct), "dependencies": len(dependencies)}}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--brew", type=Path, default=Path("/opt/homebrew/bin/brew"))
    arguments = parser.parse_args()
    print(json.dumps(inspect(arguments.brew), ensure_ascii=False, indent=2))
