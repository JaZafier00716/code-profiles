# VSCodium profiles (`codium/`)

This folder rebuilds three VSCodium profiles (**Default**, **C/C++**, **Python**) from the exports in
[JaZafier00716/code-profiles](https://github.com/JaZafier00716/code-profiles) @ `8ddf034`.
See `SOURCES.md` for what was recovered, what was adapted, and what is new.

The original VS Code exports are in [`../code/`](../code/). Run the scripts straight from this
folder (e.g. `~/code-profiles/codium/scripts/bootstrap.sh`); they locate everything relative to themselves.

## Quick start (new machine)

`../setup-new-machine.sh` does all of this. By hand:

```bash
# 1. VSCodium itself (official apt repo, see https://vscodium.com/#install)
# 2. Toolchains:
sudo apt-get install --no-install-recommends $(grep -v '^#' deps/debian-packages.txt | awk '{print $1}')
# 3. Close VSCodium, then:
scripts/bootstrap.sh --dry-run    # preview
scripts/bootstrap.sh              # creates profiles, installs extensions, writes settings
scripts/verify.sh                 # checks profiles, extensions, icons, toolchains, templates
```

`bootstrap.sh` is idempotent. It backs up `User/` (settings, profiles, snippets, storage.json)
to `~/.local/state/vscodium-dev-config/backup-<timestamp>/` before it writes anything.
When a profile doesn't exist yet, it opens a VSCodium window with `--profile NAME` so that
VSCodium creates the profile itself. Close that window afterwards.

## Updating from the live setup

`../save-setup.sh` runs `scripts/capture.py`, which copies the current settings, keybindings, tasks,
snippets and extension lists of every profile back into `profiles/`. New profiles are picked up
automatically. Extensions you disabled are left out and listed in `profiles/disabled-extensions.tsv`.

## Layout

```
profiles/profiles.tsv              profile name -> folder, written by capture.py
profiles/baseline-extensions.txt   shared extensions installed into every profile
profiles/default/   settings.json (+ applyToAllProfiles list = shared settings)
profiles/cpp/       settings.json, extensions.txt, tasks.json, snippets/{c,cpp,glsl}.json
profiles/python/    settings.json, extensions.txt
icons/              shader-*.svg  -> copied to <extensions dir>/icons/
templates/clang-format             -> ~/.clang-format (user-wide fallback style)
templates/cpp-cmake/, python-project/   starting points (scripts/new-project.sh)
deps/debian-packages.txt
source/extracted/   settings & extension lists pulled out of the original exports
```

## How sharing works

* **Settings:** keys listed in `workbench.settings.applyToAllProfiles` (in the Default profile)
  apply to every profile, and other profiles cannot override them. These are the theme, icon
  theme, minimap, autosave, cSpell languages, git, EOL/whitespace and shader icon associations.
  Everything else is per profile.
* **Extensions:** profiles do not inherit extensions. The baseline list is installed explicitly
  into each profile. Files on disk are shared, so this costs no extra space. In the GUI you can
  also use the *Apply Extension to all Profiles* action on an individual extension.

## Where configuration lives (and nested folders)

| Concern | Where | Why it survives opening a subfolder |
|---|---|---|
| Editor prefs, formatters | profile `settings.json` | User-level, so independent of the folder |
| C/C++ style | `~/.clang-format` | clang-format/clangd search **upward** from the file, so any project under `$HOME` without its own `.clang-format` gets 4-space LLVM style. A project file always wins. |
| clangd flags | `clangd.arguments`/`fallbackFlags` in profile | User-level |
| Compilation DB | `build/compile_commands.json` (CMake Tools exports it by default) | clangd looks in every parent dir and its `build/` subdir |
| Build/debug single files | profile `tasks.json` + `launch` in profile settings | User-level, so available in any folder |
| CMake source/build dirs | CMake Tools (`${workspaceFolder}`) or `CMakePresets.json` | **Folder-dependent.** Open the folder that has the top-level CMakeLists.txt to build. |
| Python interpreter | per project `.venv` + `.vscode/settings.json` (template) | **Folder-dependent.** The Python extension only scans the opened folder for `.venv`. In a subfolder, pick the interpreter once (`Python: Select Interpreter`), and it is remembered for that folder. |
| Ruff config | `pyproject.toml` / `ruff.toml` | Ruff searches upward, so nested folders work (verified) |
| basedpyright config | `[tool.basedpyright]` in `pyproject.toml` | Read from the workspace root. In a subfolder, the user-level `typeCheckingMode: standard` applies. |

No settings use absolute paths. The only machine-specific item is the extensions directory,
which the scripts detect (native: `~/.vscode-oss/extensions`, Flatpak:
`~/.var/app/com.vscodium.codium/data/codium/extensions`).

## Rollback

```bash
B=~/.local/state/vscodium-dev-config/backup-<timestamp>
# close VSCodium first
tar -C ~/.config/VSCodium -xzf "$B/User.tar.gz"        # restores settings/profiles/storage.json
cp "$B/extensions.json" ~/.vscode-oss/extensions/      # if present
cp "$B/dot-clang-format" ~/.clang-format               # if present, otherwise: rm ~/.clang-format
rm -r ~/.vscode-oss/extensions/icons                   # remove replacement icons
```

You can also delete a single profile in the GUI (Profiles editor). Uninstall an extension from
one profile with `codium --profile "C/C++" --uninstall-extension <id>`.
