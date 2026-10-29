# code-profiles
Coding extensions profiles for individual stacks

| Folder | Editor | Contents |
|---|---|---|
| [`code/`](code/) | VS Code | Exported `.code-profile` files: main_profile, Embedded (C/C++), Python, Haskell, Web |
| [`codium/`](codium/) | VSCodium | Reproducible Default, C/C++ and Python profiles (settings, Open VSX extension lists, shader icons, templates, bootstrap/verify scripts) built from the `code/` exports |

The VS Code exports can be imported via *Profiles → Import Profile*.
For VSCodium run `codium/scripts/bootstrap.sh` then `codium/scripts/verify.sh` (see [codium/README.md](codium/README.md)).
