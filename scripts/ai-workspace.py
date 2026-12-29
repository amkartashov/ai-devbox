#!/usr/bin/env python3
"""Add or remove a folder entry in a VS Code workspace file."""

import json
import os
import sys


def main() -> int:
    if len(sys.argv) != 5:
        print(
            "Usage: ai-workspace.py <workspace-file> <add|remove> <name> <path>",
            file=sys.stderr,
        )
        return 2

    file, action, name, path = sys.argv[1:]

    try:
        with open(file, encoding="utf-8") as handle:
            data = json.load(handle)
    except (OSError, ValueError) as exc:
        print(f"Could not update workspace: {exc}", file=sys.stderr)
        return 1

    folders = data.setdefault("folders", [])
    if not isinstance(folders, list):
        print("Could not update workspace: 'folders' is not a list", file=sys.stderr)
        return 1

    if action == "add":
        if any(
            isinstance(folder, dict) and folder.get("path") == path
            for folder in folders
        ):
            return 0
        folders.append({"name": name, "path": path})
    elif action == "remove":
        remaining = [
            folder
            for folder in folders
            if not (isinstance(folder, dict) and folder.get("path") == path)
        ]
        if len(remaining) == len(folders):
            return 0
        data["folders"] = remaining
    else:
        print(f"Unknown action: {action}", file=sys.stderr)
        return 2

    tmp = file + ".tmp"
    try:
        with open(tmp, "w", encoding="utf-8") as handle:
            json.dump(data, handle, indent=2)
            handle.write("\n")
        try:
            os.chmod(tmp, os.stat(file).st_mode & 0o7777)
        except OSError:
            pass
        os.replace(tmp, file)
    except OSError as exc:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        print(f"Could not update workspace: {exc}", file=sys.stderr)
        return 1

    print(
        f"Updated {os.path.basename(file)}: {action} {name} "
        "(reload VS Code to apply)."
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
