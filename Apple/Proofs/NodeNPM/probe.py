#!/usr/bin/env python3
"""Read-only proof of Node, npm, npx, and global package ownership."""

import json
from pathlib import Path
import subprocess


def version(executable):
    if not executable.is_file():
        return None
    try:
        result = subprocess.run([str(executable), "--version"], capture_output=True,
                                text=True, timeout=5, check=False)
        return result.stdout.strip() if result.returncode == 0 else None
    except (OSError, subprocess.TimeoutExpired):
        return None


def environment(prefix, node, npm, npx):
    root = prefix / "lib/node_modules"
    resolved = npm.resolve() if npm.is_file() else None
    npm_package = resolved.parent.parent if resolved else None
    manifest = npm_package / "package.json" if npm_package else None
    metadata = json.loads(manifest.read_text()) if manifest and manifest.is_file() else {}
    packages = []
    if root.is_dir():
        for folder in sorted(root.iterdir()):
            entries = sorted(folder.iterdir()) if folder.name.startswith("@") and folder.is_dir() else [folder]
            for entry in entries:
                file = entry / "package.json"
                if file.is_file():
                    try:
                        item = json.loads(file.read_text())
                        if item.get("name") != "npm":
                            packages.append({"name": item.get("name"), "version": item.get("version")})
                    except (OSError, ValueError):
                        pass
    return {"nodePath": str(node), "nodeResolved": str(node.resolve()) if node.is_file() else None,
            "nodeVersion": version(node), "npmPath": str(npm),
            "npmVersion": metadata.get("version") if metadata.get("name") == "npm" else None,
            "npxPath": str(npx), "npxSharesNpmPackage": npm_package is not None and npx.is_file()
                and npx.resolve() == npm_package / "bin/npx-cli.js",
            "globalRoot": str(root), "globalPackages": packages}


if __name__ == "__main__":
    home = Path.home()
    print(json.dumps({"homebrew": environment(Path("/opt/homebrew"), Path("/opt/homebrew/bin/node"),
                                               Path("/opt/homebrew/bin/npm"), Path("/opt/homebrew/bin/npx")),
                      "userPrefix": environment(home / ".local", home / ".local/bin/node",
                                                home / ".local/bin/npm", home / ".local/bin/npx"),
                      "updateRun": False}, indent=2))
