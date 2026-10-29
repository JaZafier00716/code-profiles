#!/usr/bin/env python3
"""Helper for bootstrap.sh / verify.sh. Standard library only.

Subcommands:
  profile-dir <user_dir> <name>      print the settings dir of a profile ("Default" -> <user_dir>)
  has-profile <user_dir> <name>      exit 0 if the profile exists
  list-profiles <user_dir>           print profile names
  merge-settings <src> <dst>         install src (JSONC) at dst, keeping unknown keys already in dst
  check-json <file>                  exit 1 if the file is not valid JSONC
  formatters <settings>              print every extension id referenced as a formatter / theme owner
"""
import json
import os
import sys
import urllib.parse


def strip_jsonc(text: str) -> str:
    """Remove // and /* */ comments and trailing commas, respecting strings."""
    out, i, n, in_str = [], 0, len(text), False
    while i < n:
        c = text[i]
        if in_str:
            out.append(c)
            if c == "\\" and i + 1 < n:
                out.append(text[i + 1])
                i += 2
                continue
            if c == '"':
                in_str = False
            i += 1
            continue
        if c == '"':
            in_str = True
            out.append(c)
            i += 1
        elif text.startswith("//", i):
            while i < n and text[i] != "\n":
                i += 1
        elif text.startswith("/*", i):
            j = text.find("*/", i + 2)
            i = n if j < 0 else j + 2
        else:
            out.append(c)
            i += 1
    s = "".join(out)
    # trailing commas
    res, in_str, i = [], False, 0
    while i < len(s):
        c = s[i]
        if in_str:
            res.append(c)
            if c == "\\" and i + 1 < len(s):
                res.append(s[i + 1])
                i += 2
                continue
            if c == '"':
                in_str = False
        elif c == '"':
            in_str = True
            res.append(c)
        elif c == ",":
            j = i + 1
            while j < len(s) and s[j] in " \t\r\n":
                j += 1
            if j < len(s) and s[j] in "}]":
                i += 1
                continue
            res.append(c)
        else:
            res.append(c)
        i += 1
    return "".join(res)


def load_jsonc(path: str):
    with open(path, encoding="utf-8") as f:
        text = f.read()
    if not text.strip():
        return {}
    return json.loads(strip_jsonc(text))


def profiles(user_dir: str):
    storage = os.path.join(user_dir, "globalStorage", "storage.json")
    if not os.path.exists(storage):
        return []
    data = load_jsonc(storage)
    result = []
    for p in data.get("userDataProfiles", []) or []:
        loc = p.get("location", "")
        if isinstance(loc, dict):  # serialized URI
            loc = loc.get("path", "")
        if loc.startswith("file://"):
            loc = urllib.parse.unquote(urllib.parse.urlparse(loc).path)
        if not os.path.isabs(loc):
            loc = os.path.join(user_dir, "profiles", loc)
        result.append((p.get("name", ""), loc))
    return result


def profile_dir(user_dir: str, name: str):
    if name == "Default":
        return user_dir
    for n, loc in profiles(user_dir):
        if n == name:
            return loc
    return None


def formatter_ids(obj, acc):
    if isinstance(obj, dict):
        for k, v in obj.items():
            if k in ("editor.defaultFormatter", "notebook.defaultFormatter") and isinstance(v, str):
                acc.add(v)
            formatter_ids(v, acc)
    return acc


def main(argv):
    cmd = argv[1]
    if cmd == "profile-dir":
        d = profile_dir(argv[2], argv[3])
        if not d:
            sys.exit(1)
        print(d)
    elif cmd == "has-profile":
        sys.exit(0 if profile_dir(argv[2], argv[3]) else 1)
    elif cmd == "list-profiles":
        print("Default")
        for n, loc in profiles(argv[2]):
            print(f"{n}\t{loc}")
    elif cmd == "check-json":
        try:
            load_jsonc(argv[2])
        except Exception as e:  # noqa: BLE001
            print(f"INVALID {argv[2]}: {e}", file=sys.stderr)
            sys.exit(1)
    elif cmd == "formatters":
        for i in sorted(formatter_ids(load_jsonc(argv[2]), set())):
            print(i)
    elif cmd == "merge-settings":
        src, dst = argv[2], argv[3]
        ours = load_jsonc(src)
        existing = load_jsonc(dst) if os.path.exists(dst) else {}
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        extra = {k: v for k, v in existing.items() if k not in ours}
        changed = [k for k in existing if k in ours and existing[k] != ours[k]]
        if not extra:
            # Nothing of the user's would be lost: install the commented source verbatim.
            with open(src, encoding="utf-8") as f, open(dst, "w", encoding="utf-8") as g:
                g.write(f.read())
        else:
            merged = dict(ours)
            merged.update(extra)  # keep the user's additional keys
            with open(dst, "w", encoding="utf-8") as g:
                rel = os.path.relpath(src, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
                g.write("// Generated by dev-config merge: managed keys from dev-config/" + rel + "\n")
                g.write("// plus pre-existing keys that dev-config does not manage.\n")
                json.dump(merged, g, indent=4, ensure_ascii=False)
                g.write("\n")
        for k in changed:
            print(f"  replaced: {k}")
        for k in extra:
            print(f"  kept existing: {k}")
    else:
        sys.exit(f"unknown command {cmd}")


if __name__ == "__main__":
    main(sys.argv)
