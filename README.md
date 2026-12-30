# code-profiles
Coding extensions profiles for individual stacks

| Folder | Editor | Contents |
|---|---|---|
| [`code/`](code/) | VS Code | Exported `.code-profile` files: main_profile, Embedded (C/C++), Python, Haskell, Web |
| [`codium/`](codium/) | VSCodium | Reproducible Default, C/C++ and Python profiles (settings, Open VSX extension lists, shader icons, templates, bootstrap/verify scripts) built from the `code/` exports |

The VS Code exports can be imported via *Profiles → Import Profile*.

## Move the setup to another machine

On the machine you use now, copy the live VSCodium and terminal setup into this repo and
`~/dotfiles`, then commit and push both:

```bash
~/code-profiles/save-setup.sh
```

On the new Debian, Ubuntu or Linux Mint machine:

```bash
sudo apt install git
git clone https://github.com/JaZafier00716/code-profiles.git ~/code-profiles
~/code-profiles/setup-new-machine.sh      # or --editor-only / --terminal-only
```

Both scripts print a line for every step and a summary at the end, and are safe to re-run.
See [codium/README.md](codium/README.md) for how the VSCodium part works.
