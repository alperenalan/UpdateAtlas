#!/usr/bin/env python3
"""Read-only proof of pyenv's installed Python versions and pip packages."""

import json
import os
from pathlib import Path
import subprocess


def packages(python):
    environment = os.environ.copy()
    environment.update(PIP_DISABLE_PIP_VERSION_CHECK="1", PIP_NO_CACHE_DIR="1")
    try:
        run = subprocess.run([str(python), "-m", "pip", "list", "--format=json"],
                             env=environment, capture_output=True, text=True,
                             timeout=10, check=False)
        return json.loads(run.stdout) if run.returncode == 0 else None
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return None


def inspect(home=Path.home()):
    versions = home / ".pyenv/versions"
    installations = []
    if versions.is_dir():
        for folder in sorted(versions.iterdir())[:100]:
            python = folder / "bin/python3"
            if python.is_file() and os.access(python, os.X_OK):
                installations.append({"environment": str(folder), "pythonPath": str(python),
                                      "pipPackages": packages(python)})
    return {"manager": "pyenv", "versionsRoot": str(versions),
            "installations": installations, "updateRun": False}


if __name__ == "__main__":
    print(json.dumps(inspect(), indent=2))
