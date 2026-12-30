#!/usr/bin/env bash
# Run on a new Debian, Ubuntu or Linux Mint machine, as your normal user (it asks for sudo itself):
#
#   sudo apt install git
#   git clone https://github.com/JaZafier00716/code-profiles.git ~/code-profiles
#   ~/code-profiles/setup-new-machine.sh
#
# Installs VSCodium with all profiles, settings and extensions, then clones ~/dotfiles and
# sets up the terminal. Safe to re-run. Options: --editor-only, --terminal-only
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES="$HOME/dotfiles"; DOTFILES_REPO="JaZafier00716/dotfiles"
RESULTS=(); FAILED=0

step() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
ok()   { printf '  \033[32m✔\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m⚠\033[0m %s\n' "$*"; }
bad()  { printf '  \033[31m✘\033[0m %s\n' "$*"; }
result() {   # <0 = success> <text>
    if [ "$1" = 0 ]; then RESULTS+=("$(ok "$2")"); else RESULTS+=("$(bad "$2")"); FAILED=1; fi
}

install_vscodium() {
    step "Installing VSCodium"
    if command -v codium >/dev/null; then ok "already installed: $(codium --version | head -1)"; return 0; fi
    # official repository, see https://vscodium.com/#install
    local key=/usr/share/keyrings/vscodium-archive-keyring.gpg t; t=$(mktemp -d)
    if wget -qO "$t/pub.gpg" https://gitlab.com/paulcarroty/vscodium-deb-rpm-repo/raw/master/pub.gpg \
        && gpg --dearmor < "$t/pub.gpg" > "$t/key.gpg" && [ -s "$t/key.gpg" ] \
        && sudo install -m 644 "$t/key.gpg" "$key"
    then ok "signing key added"; else bad "could not get the VSCodium signing key"; return 1; fi
    if ! grep -rqs download.vscodium.com /etc/apt/sources.list.d/; then
        echo "deb [arch=amd64,arm64 signed-by=$key] https://download.vscodium.com/debs vscodium main" \
            | sudo tee /etc/apt/sources.list.d/vscodium.list >/dev/null || { bad "could not add the repository"; return 1; }
    fi
    ok "VSCodium repository added"
    sudo apt-get update -q && sudo apt-get install -y codium
    if command -v codium >/dev/null; then ok "installed: $(codium --version | head -1)"
    else bad "VSCodium could not be installed"; return 1; fi
}

get_dotfiles() {
    step "Getting $DOTFILES_REPO"
    if [ -d "$DOTFILES/.git" ]; then
        if git -C "$DOTFILES" pull -q --ff-only; then ok "$DOTFILES is up to date"
        else warn "could not update $DOTFILES, using it as it is"; fi
        return 0
    fi
    # the repo is private: use an SSH key if this machine has one, otherwise sign in with the GitHub CLI
    if GIT_SSH_COMMAND='ssh -o BatchMode=yes' git clone -q "git@github.com:$DOTFILES_REPO.git" "$DOTFILES" 2>/dev/null; then
        ok "cloned over SSH"; return 0
    fi
    if ! command -v gh >/dev/null; then sudo apt-get install -y gh || { bad "could not install the GitHub CLI"; return 1; }; fi
    if ! gh auth status --hostname github.com >/dev/null 2>&1; then
        echo "  Sign in to GitHub in the browser window that opens:"
        gh auth login --hostname github.com --git-protocol https --web || { bad "GitHub sign-in failed"; return 1; }
    fi
    gh auth setup-git --hostname github.com
    if git clone -q "https://github.com/$DOTFILES_REPO.git" "$DOTFILES"; then ok "cloned over HTTPS"
    else bad "could not clone $DOTFILES_REPO"; return 1; fi
}

main() {
    local editor=1 terminal=1 rc
    case "${1:-}" in
        --editor-only) terminal=0 ;;
        --terminal-only) editor=0 ;;
        "") ;;
        *) sed -n '2,10p' "$0"; exit 2 ;;
    esac

    step "Checking"
    if [ "$(id -u)" = 0 ]; then bad "run this as your normal user, not with sudo"; exit 1; fi
    if ! command -v apt-get >/dev/null; then bad "this script needs apt (Debian, Ubuntu, Mint)"; exit 1; fi
    if sudo -v; then ok "sudo works"; else bad "sudo is needed to install packages"; exit 1; fi
    sudo apt-get update -q
    if sudo apt-get install -y git curl wget gpg python3 fontconfig ca-certificates; then ok "basic tools installed"
    else bad "basic tools could not be installed"; exit 1; fi

    if [ $editor = 1 ]; then
        if install_vscodium; then
            result 0 "VSCodium installed"
            step "Profiles, settings, extensions and compilers (takes a few minutes)"
            echo "  A VSCodium window opens for each new profile. That is expected."
            "$ROOT/codium/scripts/bootstrap.sh" --install-deps; rc=$?
            result $rc "Profiles, settings and extensions installed"
            step "Verifying VSCodium"
            "$ROOT/codium/scripts/verify.sh"; rc=$?
            result $rc "VSCodium verification ($rc failed checks)"
            if [ -s "$ROOT/codium/profiles/disabled-extensions.tsv" ]; then
                warn "Switched off on the old machine. Disable these by hand if they show up:"
                sed 's/^/      /' "$ROOT/codium/profiles/disabled-extensions.tsv"
            fi
        else result 1 "VSCodium installed"; fi
    fi

    if [ $terminal = 1 ]; then
        if get_dotfiles; then
            result 0 "dotfiles repo cloned"
            if [ -x "$DOTFILES/install.sh" ]; then "$DOTFILES/install.sh"; result $? "Terminal set up"
            else result 1 "install.sh is missing in $DOTFILES; run save-setup.sh on the old machine first"; fi
        else result 1 "dotfiles repo cloned"; fi
    fi

    step "Summary"
    printf '%s\n' "${RESULTS[@]}"
    if [ $FAILED = 0 ]; then printf '\n\033[1;32mEverything succeeded. Log out and back in to get zsh.\033[0m\n'
    else printf '\n\033[1;31mSome steps failed, see the ✘ and FAIL lines above. It is safe to run this again.\033[0m\n'; exit 1; fi
}
main "$@"
