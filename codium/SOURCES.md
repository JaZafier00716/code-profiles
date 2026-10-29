# Provenance and decisions

Source: <https://github.com/JaZafier00716/code-profiles> at commit
`8ddf0349fae23862755871977c4525665355ccca` (2026-09-17, three commits total, no later history).
The exports were later moved into `code/` in the same repo (contents unchanged); this
folder is `codium/`. Note: the Embedded export's file name starts with a space
(`" Embedded.code-profile"`) and its profile name is `C / C++ / Embedded`.

Extension availability was checked against the Open VSX API (open-vsx.org) on 2026-10-29.

## What the exports contain

Each `.code-profile` has `name`, `settings`, `extensions` and `globalState` only. They hold
**no keybindings, snippets, tasks, custom SVG icons or file associations**, and the repo history
has no other files. The `globalState` blobs only contain UI state (view visibility, counters),
so nothing useful was taken from them. Extracted settings and extension lists are kept in
`source/extracted/` for reference.

| Profile export | Settings keys | Extensions |
|---|---|---|
| main_profile | 21 | 63 (2 disabled) |
| Embedded ("C / C++ / Embedded") | 10 | 16 |
| Python | 5 | 20 |

Tags used in the settings files: **[R]** recovered as-is, **[R\*]** recovered and adapted,
**[N]** newly added. 4-space C/C++ indentation and LF line endings were **not** in the exports.
They come from the task description and are tagged [N].

## Settings decisions

| Setting (source) | Decision |
|---|---|
| `workbench.colorTheme: "Default Dark+"` (main) | Now `"Dark+"`, the id used by newer builds, which the Python export already used. Shared via applyToAllProfiles. |
| `workbench.settings.applyToAllProfiles: [colorCustomizations]` (main) | Extended. It is the supported way to share settings, so the baseline keys are listed there. |
| `terminal.integrated.enableMultiLinePasteWarning: false` (main) | Changed to `"never"`, because the setting is now an enum. |
| `editor.defaultFormatter` prettier, `[javascript]` TS (main) | Kept in Default. |
| `[c]`/`[cpp]` formatter `ms-vscode.cpptools` (main) | Dropped from Default. cpptools is not on Open VSX and its licence forbids use outside Microsoft products. C/C++ uses clangd instead. |
| `cmake.*` (main) | Moved to the C/C++ profile. `cmake.showOptionsMovedNotification` was dropped because it no longer exists in CMake Tools 1.24. |
| `haskell.*`, `[haskell]`, `prisma.*` (main) | Not used. The Haskell and Web profiles are out of scope, and their exports are untouched in the source repo. |
| `C_Cpp.intelliSenseEngine: disabled`, `C_Cpp.default.intelliSenseMode` (Embedded) | Dropped (no cpptools). This confirms clangd was already your C/C++ engine. |
| `[c]` block, formatOnSave, formatOnPaste (Embedded) | Kept, and the `[c]` block was applied to `[cpp]` too. `formatOnType` is explicitly false, as it was by default. |
| global clangd defaultFormatter (Embedded) | Scoped to `[c]`/`[cpp]`, because clangd cannot format JSON or Markdown. |
| `editor.fontFamily: JetBrainsMono Nerd Font` (Python) | Kept, with fallbacks added. |

## Extensions: omitted or replaced

Not on Open VSX, so they cannot be installed in VSCodium from the configured registry:

| Extension | Replacement / note |
|---|---|
| ms-vscode.cpptools, cpptools-extension-pack, cpp-devtools | clangd (language server + formatting) and CodeLLDB (debugging). Licence restricts cpptools to Microsoft products. |
| ms-python.vscode-pylance | detachhead.basedpyright (Pylance-like features + type checking). `python.languageServer: None` avoids running Jedi as well. |
| ms-vscode-remote.remote-containers | No equivalent on Open VSX. Use ms-azuretools.vscode-containers for Docker; Dev Containers would need the devcontainer CLI. |
| visualstudioexptteam.vscodeintellicode, intellicode-api-usage-examples | Microsoft-only. None. |
| ms-toolsai.datawrangler | Microsoft-only. rainbow-csv + notebooks cover basic needs. |
| hars.cppsnippets | Small replacement snippets in `profiles/cpp/snippets/` [N]. |
| ajshort.include-autocomplete | clangd already completes `#include`s. **Warning:** Open VSX has a look-alike `ajsqnhort.include-autocomplete`. Do not install it. |
| Web/Haskell extras (1yib bundles, haskero, haskelly, phoityne, polacode, next/react snippets...) | Out of scope. Several are also missing from Open VSX. |

Available but deliberately not installed:

| Extension | Reason |
|---|---|
| twxs.cmake | Redundant: CMake Tools 1.24 provides CMake language support, and twxs.cmake has been unmaintained since 2020. |
| donjayamanne.python-extension-pack, python-environment-manager | The pack's members are listed explicitly. The env manager is superseded by ms-python.vscode-python-envs. |
| ms-azuretools.vscode-docker | 2.0 is now a shim for vscode-containers, which is installed. |
| felipecaputo.git-project-manager | Overlaps alefragnani.project-manager. |
| Web/Haskell tooling from main_profile (prettier-eslint, eslint, biome, tailwind, svelte, prisma, sanity, php, nsis, haskell...) | Specialised. Belongs in the Web/Haskell profiles, not the everyday Default. |

## Recreated assets

`icons/shader-*.svg` are **new replacement icons**, not originals. No custom icons exist in
the repository or its history. Material Icon Theme only accepts custom SVGs inside the
extensions directory, referenced relative to its `dist/` folder, so they are copied to
`<extensions dir>/icons/`. That is a sibling of the theme folder, which is user-owned and
survives theme updates.
