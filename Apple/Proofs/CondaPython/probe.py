#!/usr/bin/env python3
"""Read-only proof of local Conda environment receipts, if installed."""

import json
from pathlib import Path


def inspect(home=Path.home()):
    roots = [home / name for name in ("miniconda3", "anaconda3", "miniforge3", "mambaforge")]
    roots += [Path("/opt/anaconda3"), Path("/opt/miniconda3")]
    environments = []
    for root in roots:
        for folder in [root] + (sorted((root / "envs").iterdir())[:100] if (root / "envs").is_dir() else []):
            metadata = folder / "conda-meta"
            if not metadata.is_dir():
                continue
            packages = []
            for receipt in sorted(metadata.glob("*.json"))[:5000]:
                try:
                    record = json.loads(receipt.read_text())
                    if record.get("name") and record.get("version"):
                        packages.append({"name": record["name"], "version": record["version"]})
                except (OSError, ValueError):
                    pass
            environments.append({"path": str(folder), "condaPackages": packages})
    return {"manager": "Conda", "installedEnvironments": environments,
            "updateStatus": "notChecked", "updateRun": False}


if __name__ == "__main__":
    print(json.dumps(inspect(), indent=2))
