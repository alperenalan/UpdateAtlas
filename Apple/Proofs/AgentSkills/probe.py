#!/usr/bin/env python3
"""Read-only proof of skills CLI's installed skill records."""

import json
from pathlib import Path


def inspect(home=Path.home()):
    lock = home / ".agents/.skill-lock.json"
    result = {"lockPath": str(lock), "lockPresent": lock.is_file(),
              "installedSkills": [], "missingSkillFiles": [], "updateStatus": "notChecked",
              "npxRun": False, "updateRun": False}
    if not result["lockPresent"]:
        return result
    data = json.loads(lock.read_text())
    for name, record in sorted(data.get("skills", {}).items()):
        file = home / ".agents/skills" / name / "SKILL.md"
        if file.is_file():
            result["installedSkills"].append({"name": name, "sourceType": record.get("sourceType")})
        else:
            result["missingSkillFiles"].append(name)
    result["installedCount"] = len(result["installedSkills"])
    return result


if __name__ == "__main__":
    print(json.dumps(inspect(), indent=2))
