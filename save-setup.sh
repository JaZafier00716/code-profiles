#!/usr/bin/env bash
# Run on the machine whose setup you want to keep.
# Copies the live VSCodium setup into this repo and the terminal setup into ~/dotfiles,
# shows what changed, then commits and pushes both repos.
#
# Usage: ./save-setup.sh [--no-push]     (--no-push: update the files only, no commit)
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES="${DOTFILES:-$HOME/dotfiles}"
PUSH=1; RESULTS=(); FAILED=0

step() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
ok()   { printf '  \033[32m✔\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m⚠\033[0m %s\n' "$*"; }
bad()  { printf '  \033[31m✘\033[0m %s\n' "$*"; }
result() {   # <0 = success> <text>
    if [ "$1" = 0 ]; then RESULTS+=("$(ok "$2")"); else RESULTS+=("$(bad "$2")"); FAILED=1; fi
}
ask() { local a; read -r -p "  $1 [y/N] " a </dev/tty && [[ "$a" =~ ^[Yy] ]]; }

update_repo() {   # get newer commits from GitHub first, so the push cannot be rejected later
    local r="$1" behind
    if ! git -C "$r" fetch -q origin; then bad "$(basename "$r"): cannot reach GitHub"; return 1; fi
    behind=$(git -C "$r" rev-list --count 'HEAD..@{upstream}') || return 1
    if [ "$behind" = 0 ]; then ok "$(basename "$r"): nothing new on GitHub"; return 0; fi
    if git -C "$r" pull -q --rebase --autostash; then ok "$(basename "$r"): pulled $behind commit(s)"
    else bad "$(basename "$r"): pull failed, resolve it in $r and run this again"; return 1; fi
}

# Added lines that look like credentials. Prints file:line only, never the value.
find_secrets() {
    git -C "$1" diff --cached -M -U0 --no-color | awk '
        /^\+\+\+ /{f=substr($0,7);next}
        /^@@/{split($3,a,",");n=substr(a[1],2)+0;next}
        /^\+/{print f ":" n ":" substr($0,2);n++}' |
    grep -iE 'gh[pousr]_[a-z0-9]{20}|github_pat_|glpat-|sk-[a-z0-9_-]{20}|AKIA[0-9A-Z]{16}|AIza[a-z0-9_-]{30}|xox[abp]-|PRIVATE KEY-|(token|secret|passwo?r?d|api_?key)[a-z0-9_]*["'\'']?[[:space:]]*[:=][[:space:]]*["'\'']?[^[:space:]"'\''$(){}]{8,}' |
    cut -d: -f1,2 | grep -v '^save-setup\.sh:'     # that would be the pattern above
}

publish() {   # <repo> <commit message>
    local r="$1" n hits branch; n=$(basename "$r")
    step "Publishing $n"
    git -C "$r" add -A || { bad "git add failed"; return 1; }
    if git -C "$r" diff --cached --quiet; then ok "no changes since the last commit"
    else
        git -C "$r" -c core.quotepath=off diff --cached -M --stat | sed 's/^/  /'
        hits=$(find_secrets "$r")
        if [ -n "$hits" ]; then
            warn "These lines look like passwords or tokens. Check them before you continue:"
            sed 's/^/      /' <<<"$hits"
        else ok "no passwords or tokens found in the changes"; fi
        if ! ask "Commit and push these changes to $(git -C "$r" remote get-url origin | sed -E 's#//[^@/]*@#//#')?"; then
            git -C "$r" reset -q; bad "not published; the files stay in $r"; return 1
        fi
        if git -C "$r" commit -q -m "$2"; then ok "committed $(git -C "$r" rev-parse --short HEAD)"
        else bad "commit failed"; return 1; fi
    fi
    branch=$(git -C "$r" branch --show-current)
    if ! git -C "$r" push -q origin "$branch"; then
        bad "push failed. Sign in with 'gh auth login' (HTTPS) or check your SSH key, then run this again"; return 1
    fi
    # ask GitHub itself which commit it has now
    if [ "$(git -C "$r" ls-remote origin "refs/heads/$branch" | cut -f1)" = "$(git -C "$r" rev-parse HEAD)" ]
    then ok "GitHub has the latest commit"
    else bad "GitHub does not have the latest commit"; return 1; fi
}

main() {
    case "${1:-}" in
        --no-push) PUSH=0 ;;
        "") ;;
        *) sed -n '2,7p' "$0"; exit 2 ;;
    esac

    step "Checking"
    local r c
    for c in git python3; do
        if command -v $c >/dev/null; then ok "$c"; else bad "$c is missing"; exit 1; fi
    done
    for r in "$ROOT" "$DOTFILES"; do
        if [ -d "$r/.git" ]; then ok "repo $r"; else bad "$r is not a git repo"; exit 1; fi
    done
    if [ $PUSH = 1 ]; then
        for r in "$ROOT" "$DOTFILES"; do update_repo "$r" || exit 1; done
    fi

    local vs term
    step "VSCodium setup -> $ROOT/codium"
    python3 -I "$ROOT/codium/scripts/capture.py"; vs=$?
    result $vs "VSCodium setup captured"

    "$DOTFILES/capture.sh"; term=$?
    result $term "Terminal setup captured"

    if [ $PUSH = 0 ]; then warn "--no-push: nothing committed"
    else
        if [ $vs = 0 ]; then publish "$ROOT" "Update VSCodium setup from $(hostname)"; result $? "code-profiles pushed"
        else result 1 "code-profiles not pushed because the capture failed"; fi
        if [ $term = 0 ]; then publish "$DOTFILES" "Update terminal setup from $(hostname)"; result $? "dotfiles pushed"
        else result 1 "dotfiles not pushed because the capture failed"; fi
    fi

    step "Summary"
    printf '%s\n' "${RESULTS[@]}"
    if [ $FAILED = 0 ]; then printf '\n\033[1;32mEverything succeeded.\033[0m\n'
    else printf '\n\033[1;31mSome steps failed, see the ✘ lines above.\033[0m\n'; exit 1; fi
}
main "$@"
