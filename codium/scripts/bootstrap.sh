#!/usr/bin/env bash
# Recreate the VSCodium profiles listed in profiles/profiles.tsv from this repository.
#
# Usage: scripts/bootstrap.sh [--dry-run] [--skip-extensions] [--install-deps]
#                             [--clang-format-root DIR]
#
#   --dry-run            show what would happen, change nothing
#   --skip-extensions    only write settings/snippets/tasks/icons
#   --install-deps       run `sudo apt-get install` for missing Debian packages (asks for sudo)
#   --clang-format-root  where the user-wide .clang-format goes (default: $HOME)
#
# Safe to re-run. Every file it changes is backed up first (see BACKUP below).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HELPER="python3 -I $ROOT/scripts/vsc_helper.py"
DRY=0; SKIP_EXT=0; INSTALL_DEPS=0; CF_ROOT="$HOME"
while [ $# -gt 0 ]; do
    case "$1" in
        --dry-run) DRY=1 ;;
        --skip-extensions) SKIP_EXT=1 ;;
        --install-deps) INSTALL_DEPS=1 ;;
        --clang-format-root) CF_ROOT="$2"; shift ;;
        -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
        *) echo "unknown option $1" >&2; exit 2 ;;
    esac
    shift
done

say()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[warn]\033[0m %s\n' "$*" >&2; }
run()  { if [ "$DRY" = 1 ]; then echo "  [dry-run] $*"; else "$@"; fi; }

# ---------------------------------------------------------------- detect VSCodium
if command -v codium >/dev/null 2>&1; then
    CODIUM=(codium); KIND=native
    USER_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/VSCodium/User"
    EXT_DIR="${VSCODE_EXTENSIONS:-$HOME/.vscode-oss/extensions}"
elif command -v flatpak >/dev/null 2>&1 && flatpak info com.vscodium.codium >/dev/null 2>&1; then
    CODIUM=(flatpak run --command=codium com.vscodium.codium); KIND=flatpak
    USER_DIR="$HOME/.var/app/com.vscodium.codium/config/VSCodium/User"
    EXT_DIR="$HOME/.var/app/com.vscodium.codium/data/codium/extensions"
else
    echo "VSCodium not found (neither 'codium' on PATH nor the com.vscodium.codium Flatpak)." >&2
    echo "Install it first: https://vscodium.com/#install (Debian: the download.vscodium.com apt repo)." >&2
    exit 1
fi
say "VSCodium ($KIND): $("${CODIUM[@]}" --version | head -1)"
say "User dir:       $USER_DIR"
say "Extensions dir: $EXT_DIR"

# ---------------------------------------------------------------- dependencies
say "Checking system tools"
declare -A PKG=( [cc]=build-essential [c++]=build-essential [clang]=clang [clangd]=clangd
    [clang-format]=clang-format [clang-tidy]=clang-tidy [cmake]=cmake [ninja]=ninja-build
    [gdb]=gdb [glslangValidator]=glslang-tools [python3]=python3 [git]=git [pipx]=pipx )
MISSING=()
for c in "${!PKG[@]}"; do command -v "$c" >/dev/null 2>&1 || MISSING+=("${PKG[$c]}"); done
python3 -c 'import venv, ensurepip' 2>/dev/null || MISSING+=(python3-venv)
fc-list 2>/dev/null | grep -iE 'JetBrains ?Mono' >/dev/null || MISSING+=(fonts-jetbrains-mono)
mapfile -t MISSING < <(printf '%s\n' "${MISSING[@]}" | sort -u | sed '/^$/d')
if [ ${#MISSING[@]} -gt 0 ]; then
    warn "missing Debian packages: ${MISSING[*]}"
    if [ "$INSTALL_DEPS" = 1 ]; then
        run sudo apt-get install -y --no-install-recommends "${MISSING[@]}"
    else
        echo "  install with: sudo apt-get install --no-install-recommends ${MISSING[*]}"
    fi
fi
if command -v clang-format >/dev/null; then
    CFV=$(clang-format --version | grep -oE '[0-9]+' | head -1)
    [ "$CFV" -ge 16 ] || warn "clang-format $CFV < 16: templates/clang-format uses LineEnding (16+)"
fi

# ---------------------------------------------------------------- backup
TS=$(date +%Y%m%d-%H%M%S)
BACKUP="$HOME/.local/state/vscodium-dev-config/backup-$TS"
if [ -d "$USER_DIR" ]; then
    say "Backing up $USER_DIR -> $BACKUP/User.tar.gz"
    run mkdir -p "$BACKUP"
    run tar -C "$(dirname "$USER_DIR")" -czf "$BACKUP/User.tar.gz" \
        --exclude='User/workspaceStorage' --exclude='User/History' \
        --exclude='User/globalStorage/*/*' User
    [ -f "$EXT_DIR/extensions.json" ] && run cp "$EXT_DIR/extensions.json" "$BACKUP/extensions.json"
    [ -e "$CF_ROOT/.clang-format" ] && run cp "$CF_ROOT/.clang-format" "$BACKUP/dot-clang-format"
fi

# ---------------------------------------------------------------- profiles
strip_list() { grep -v '^\s*#' "$1" | awk 'NF{print $1}'; }
mapfile -t BASE < <(strip_list "$ROOT/profiles/baseline-extensions.txt")

ensure_profile() {   # $1 = profile name
    local name="$1"
    [ "$name" = Default ] && return 0
    $HELPER has-profile "$USER_DIR" "$name" && return 0
    say "Creating profile '$name' (opens a VSCodium window; you can close it afterwards)"
    [ "$DRY" = 1 ] && { echo "  [dry-run] ${CODIUM[*]} --profile '$name' --new-window"; return 0; }
    local tmp; tmp=$(mktemp -d)
    "${CODIUM[@]}" --profile "$name" --new-window "$tmp" >/dev/null 2>&1 &
    for _ in $(seq 1 60); do
        $HELPER has-profile "$USER_DIR" "$name" && return 0
        sleep 1
    done
    echo "Profile '$name' did not appear in storage.json; create it via Profiles > New Profile and re-run." >&2
    exit 1
}

install_from_github() {   # fallback for CodeLLDB, which is large and can fail from Open VSX
    [ "$1" = vadimcn.vscode-lldb ] || return 1
    shift
    local arch vsix; vsix="$(mktemp -d)/codelldb.vsix"
    case "$(uname -m)" in x86_64) arch=x64 ;; aarch64) arch=arm64 ;; *) return 1 ;; esac
    curl -fsSL -o "$vsix" "https://github.com/vadimcn/codelldb/releases/latest/download/codelldb-linux-$arch.vsix" \
        && "${CODIUM[@]}" "$@" --install-extension "$vsix" >/dev/null 2>&1
}

install_exts() {     # $1 = profile name, rest = ids
    local name="$1"; shift
    local args=(); [ "$name" != Default ] && args=(--profile "$name")
    local installed; installed=$("${CODIUM[@]}" "${args[@]}" --list-extensions 2>/dev/null | tr 'A-Z' 'a-z' || true)
    for id in "$@"; do
        if grep -qx "$(echo "$id" | tr 'A-Z' 'a-z')" <<<"$installed"; then continue; fi
        if [ "$DRY" = 1 ]; then echo "  [dry-run] install $id ($name)"; continue; fi
        if ! "${CODIUM[@]}" "${args[@]}" --install-extension "$id" >/dev/null 2>&1 \
            && ! install_from_github "$id" "${args[@]}"; then
            warn "FAILED to install $id into '$name'"; FAILED+=("$name:$id")
        else
            echo "  installed $id ($name)"
        fi
    done
}

write_profile_files() {   # $1 = name, $2 = repo subdir
    local name="$1" sub="$ROOT/profiles/$2" dir
    if [ "$DRY" = 1 ] && ! dir=$($HELPER profile-dir "$USER_DIR" "$name"); then
        echo "  [dry-run] would write settings for '$name' once the profile exists"; return 0
    fi
    dir=$($HELPER profile-dir "$USER_DIR" "$name")
    say "Writing settings for '$name' -> $dir/settings.json"
    run $HELPER merge-settings "$sub/settings.json" "$dir/settings.json"
    local j
    for j in tasks.json keybindings.json; do
        [ -f "$sub/$j" ] || continue
        if [ -f "$dir/$j" ] && ! cmp -s "$sub/$j" "$dir/$j"; then
            warn "$dir/$j exists and differs; wrote ours to $j.dev-config instead"
            run cp "$sub/$j" "$dir/$j.dev-config"
        else run cp "$sub/$j" "$dir/$j"; fi
    done
    if [ -d "$sub/snippets" ]; then
        run mkdir -p "$dir/snippets"
        for f in "$sub"/snippets/*.json; do
            local t="$dir/snippets/$(basename "$f")"
            if [ -f "$t" ] && ! cmp -s "$f" "$t"; then
                warn "$t exists and differs; wrote ours alongside as .dev-config"
                run cp "$f" "$t.dev-config"
            else run cp "$f" "$t"; fi
        done
    fi
}

FAILED=()
declare -A SUBDIR=(); NAMES=()      # profile name -> folder, written by capture.py
while IFS=$'\t' read -r n s; do [ -n "$s" ] && { NAMES+=("$n"); SUBDIR[$n]=$s; }; done < "$ROOT/profiles/profiles.tsv"
for name in "${NAMES[@]}"; do
    ensure_profile "$name"
    if [ "$SKIP_EXT" = 0 ]; then
        mapfile -t SPEC < <(strip_list "$ROOT/profiles/${SUBDIR[$name]}/extensions.txt")
        say "Extensions for '$name' (${#BASE[@]} baseline + ${#SPEC[@]} specific)"
        install_exts "$name" "${BASE[@]}" "${SPEC[@]}"
    fi
    write_profile_files "$name" "${SUBDIR[$name]}"
done

# ---------------------------------------------------------------- icons
say "Installing shader icons -> $EXT_DIR/icons"
run mkdir -p "$EXT_DIR/icons"
run cp "$ROOT"/icons/shader-*.svg "$EXT_DIR/icons/"

# ---------------------------------------------------------------- clang-format
if [ -e "$CF_ROOT/.clang-format" ] && ! cmp -s "$ROOT/templates/clang-format" "$CF_ROOT/.clang-format"; then
    warn "$CF_ROOT/.clang-format already exists and differs - left untouched (compare with templates/clang-format)"
else
    say "Installing user-wide style -> $CF_ROOT/.clang-format"
    run cp "$ROOT/templates/clang-format" "$CF_ROOT/.clang-format"
fi

# ---------------------------------------------------------------- summary
echo
[ -d "$USER_DIR" ] && echo "Backup: $BACKUP"
if [ ${#FAILED[@]} -gt 0 ]; then
    warn "extensions that failed: ${FAILED[*]}"
    exit 3
fi
say "Done. Run scripts/verify.sh to check the result."
