#!/usr/bin/env python3
"""Copy the live VSCodium setup of this machine into this repository.

Called by ../../save-setup.sh. Standard library only. Reads VSCodium's files,
writes only inside codium/. Prints one line per item; exit code 1 on failure.

Captured per profile: settings.json, keybindings.json, tasks.json, snippets/, extension list.
Shared: shader icons, ~/.clang-format.
"""
import json
import os
import re
import shutil
import sqlite3
import sys
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
import vsc_helper as h  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
PROFILES = ROOT / "profiles"
HOME = Path.home()
FAILS = 0


def ok(m): print(f"  \033[32m✔\033[0m {m}")
def note(m): print(f"  \033[33m⚠\033[0m {m}")


def fail(m):
    global FAILS
    FAILS += 1
    print(f"  \033[31m✘\033[0m {m}")


def locate():
    native = Path(os.environ.get("XDG_CONFIG_HOME", HOME / ".config")) / "VSCodium/User"
    if native.is_dir():
        return native, Path(os.environ.get("VSCODE_EXTENSIONS", HOME / ".vscode-oss/extensions"))
    flat = HOME / ".var/app/com.vscodium.codium"
    return flat / "config/VSCodium/User", flat / "data/codium/extensions"


def copy(src: Path, dst: Path, label: str):
    dst.parent.mkdir(parents=True, exist_ok=True)
    same = dst.exists() and dst.read_bytes() == src.read_bytes()
    if not same:
        shutil.copyfile(src, dst)
    if dst.read_bytes() == src.read_bytes():
        ok(f"{label} ({'already up to date' if same else 'updated'})")
    else:
        fail(f"{label}: copy does not match the original")


def disabled_ids(profile_dir: Path):
    """Extensions the user switched off in this profile (kept in VSCodium's state database)."""
    db = profile_dir / "globalStorage/state.vscdb"
    if not db.exists():
        return set()
    try:
        con = sqlite3.connect(f"{db.as_uri()}?mode=ro", uri=True, timeout=5)
        row = con.execute("select value from ItemTable where key='extensionsIdentifiers/disabled'").fetchone()
        con.close()
        return {e["id"].lower() for e in json.loads(row[0])} if row else set()
    except (sqlite3.Error, ValueError, KeyError) as e:
        note(f"could not read disabled extensions from {db}: {e}")
        return set()


def write_list(path: Path, ids: set, default_header: str):
    """Rewrite an extension list, keeping existing order and comments for ids that stay."""
    old = path.read_text(encoding="utf-8").splitlines() if path.exists() else [default_header]
    out, seen, removed = [], set(), []
    for line in old:
        word = line.split("#")[0].strip().lower()
        if not word:
            out.append(line)
        elif word in ids:
            out.append(line)
            seen.add(word)
        else:
            removed.append(word)
    added = sorted(ids - seen)
    out += added
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("\n".join(out) + "\n", encoding="utf-8")
    return added, removed


def main():
    user, ext = locate()
    if not (user / "settings.json").exists():
        fail(f"no VSCodium settings found in {user}")
        return 1
    ok(f"found VSCodium user folder: {user}")

    # name -> folder in the repo; the names used so far are kept, new profiles get a slug
    index = PROFILES / "profiles.tsv"
    known = {}
    if index.exists():
        known = dict(line.split("\t") for line in index.read_text(encoding="utf-8").splitlines() if "\t" in line)
    live = [("Default", user)] + [(n, Path(p)) for n, p in h.profiles(str(user))]
    subdirs = {}
    for name, _ in live:
        sub = known.get(name) or re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-") or "profile"
        while sub in subdirs.values():
            sub += "-2"
        subdirs[name] = sub
    index.write_text("".join(f"{n}\t{s}\n" for n, s in subdirs.items()), encoding="utf-8")
    ok(f"{len(live)} profiles: {', '.join(subdirs)}")
    for name in known.keys() - subdirs.keys():
        note(f"profile '{name}' no longer exists here; its folder profiles/{known[name]} is kept but not installed")

    installed, disabled = {}, {}
    for name, folder in live:
        print(f"  \033[1m{name}\033[0m")
        dst = PROFILES / subdirs[name]
        for f in ("settings.json", "keybindings.json", "tasks.json"):
            if not (folder / f).exists():
                continue
            try:
                h.load_jsonc(str(folder / f))
            except ValueError as e:
                fail(f"{f} is not valid JSON, not copied: {e}")
                continue
            copy(folder / f, dst / f, f)
        for s in sorted((folder / "snippets").glob("*")) if (folder / "snippets").is_dir() else []:
            if s.is_file():
                copy(s, dst / "snippets" / s.name, f"snippets/{s.name}")
        source = (ext if name == "Default" else folder) / "extensions.json"
        if not source.exists():
            fail(f"extension list not found: {source}")
            continue
        ids = {e["identifier"]["id"].lower() for e in json.loads(source.read_text(encoding="utf-8"))}
        disabled[name] = disabled_ids(folder)
        off = ids & disabled[name]
        if off:
            note(f"installed but disabled, left out: {', '.join(sorted(off))}")
        installed[name] = ids - off
        ok(f"{len(installed[name])} extensions found")

    if len(installed) != len(live):
        fail("extension lists not written because at least one profile could not be read")
        return 1
    print("  \033[1mExtension lists\033[0m")
    base = set.intersection(*installed.values())
    lists = [("shared baseline", PROFILES / "baseline-extensions.txt", base)]
    lists += [(n, PROFILES / subdirs[n] / "extensions.txt", ids - base) for n, ids in installed.items()]
    for label, path, ids in lists:
        added, removed = write_list(path, ids, f"# {label} profile = baseline + these.")
        ok(f"{label}: {len(ids)}" + (f", added {', '.join(added)}" if added else "")
           + (f", removed {', '.join(removed)}" if removed else ""))
    (PROFILES / "disabled-extensions.tsv").write_text(
        "".join(f"{n}\t{i}\n" for n in disabled for i in sorted(disabled[n])), encoding="utf-8")

    print("  \033[1mShared files\033[0m")
    icons = sorted((ext / "icons").glob("shader-*.svg"))
    for i in icons:
        copy(i, ROOT / "icons" / i.name, f"icons/{i.name}")
    if (HOME / ".clang-format").exists():
        copy(HOME / ".clang-format", ROOT / "templates/clang-format", "~/.clang-format")
    return 1 if FAILS else 0


if __name__ == "__main__":
    sys.exit(main())
