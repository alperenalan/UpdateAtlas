"""Small, read-only probes for vendor-managed CLI installations."""

import json
import os
from pathlib import Path
import re
import subprocess
import tempfile


def inspect(product, home=Path.home(), scratch=None):
    paths = {
        "claude": home / ".local/bin/claude",
        "codex": home / ".local/bin/codex",
        "muse": home / ".local/bin/muse",
        "opencode": home / ".opencode/bin/opencode",
    }
    path = paths[product]
    result = {"product": product, "path": str(path), "installed": path.is_file(),
              "installedVersion": None, "updateStatus": "notChecked", "updateRun": False}
    if not result["installed"]:
        return result
    resolved = path.resolve()
    result["resolvedPath"] = str(resolved)
    if product == "claude":
        root = home / ".local/share/claude/versions"
        if resolved.parent == root and re.fullmatch(r"\d+(?:\.\d+){2,3}", resolved.name):
            result["installedVersion"] = resolved.name
            result["versionEvidence"] = "native versioned launcher"
        result["updateCommand"] = "claude update"
    elif product == "codex":
        root = home / ".codex/packages/standalone/releases"
        match = re.fullmatch(r"(\d+(?:\.\d+){2,3})-aarch64-apple-darwin", resolved.parent.parent.name)
        if resolved.parent.parent.parent == root and resolved.name == "codex" and match:
            result["installedVersion"] = match.group(1)
            result["versionEvidence"] = "standalone current release link"
        result["updateCommand"] = "codex update"
    elif product == "muse":
        state = path.parent / ".muse-version"
        if state.is_file() and state.stat().st_size < 100:
            version = state.read_text().strip()
            if re.fullmatch(r"\d+(?:\.\d+){2,3}-R\d+(?:\.\d+)?", version):
                binary = path.parent / f"muse-bin-{version}"
                if binary.is_file():
                    result["installedVersion"] = version
                    result["versionEvidence"] = "launcher state and matching binary"
        result["updateCommand"] = "MUSE_SYNC_UPDATE=1 MUSE_NO_AUTO_UPDATE=0 muse --version"
    else:
        result["updateCommand"] = "opencode upgrade"
        scratch = Path(scratch or Path.cwd() / ".temporary_files")
        scratch.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(prefix="opencode-version-", dir=scratch) as folder:
            base = Path(folder)
            environment = os.environ.copy()
            environment.update(OPENCODE_DISABLE_AUTOUPDATE="1",
                               XDG_DATA_HOME=str(base / "data"), XDG_CACHE_HOME=str(base / "cache"),
                               XDG_STATE_HOME=str(base / "state"), XDG_CONFIG_HOME=str(base / "config"))
            for directory in ("data", "cache", "state", "config"):
                (base / directory).mkdir()
            try:
                run = subprocess.run([str(path), "--version"], env=environment,
                                     capture_output=True, text=True, timeout=10, check=False)
                match = re.fullmatch(r"opencode v(\d+(?:\.\d+){2,3})", run.stdout.strip()) if run.returncode == 0 else None
                if match:
                    result["installedVersion"] = match.group(1)
                    result["versionEvidence"] = "isolated --version command"
            except (OSError, subprocess.TimeoutExpired):
                pass
    return result


def main(product):
    print(json.dumps(inspect(product), indent=2, ensure_ascii=False))
