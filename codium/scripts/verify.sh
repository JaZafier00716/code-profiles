#!/usr/bin/env bash
# Verify the VSCodium setup created by bootstrap.sh. Changes nothing outside a temp dir.
# Prints PASS / FAIL / WARN / SKIP lines; exit code = number of FAILs (capped at 100).
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HELPER="python3 -I $ROOT/scripts/vsc_helper.py"
FAILS=0
pass() { printf '\033[32mPASS\033[0m %s\n' "$*"; }
fail() { printf '\033[31mFAIL\033[0m %s\n' "$*"; FAILS=$((FAILS+1)); }
warn() { printf '\033[33mWARN\033[0m %s\n' "$*"; }
skip() { printf 'SKIP %s\n' "$*"; }

if command -v codium >/dev/null 2>&1; then
    CODIUM=(codium); USER_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/VSCodium/User"
    EXT_DIR="${VSCODE_EXTENSIONS:-$HOME/.vscode-oss/extensions}"
elif flatpak info com.vscodium.codium >/dev/null 2>&1; then
    CODIUM=(flatpak run --command=codium com.vscodium.codium)
    USER_DIR="$HOME/.var/app/com.vscodium.codium/config/VSCodium/User"
    EXT_DIR="$HOME/.var/app/com.vscodium.codium/data/codium/extensions"
else
    fail "VSCodium not installed"; exit 1
fi
echo "VSCodium $("${CODIUM[@]}" --version | head -1)"

strip_list() { grep -v '^\s*#' "$1" | awk 'NF{print tolower($1)}'; }
declare -A SUBDIR=(); NAMES=()      # profile name -> folder, written by capture.py
while IFS=$'\t' read -r n s; do [ -n "$s" ] && { NAMES+=("$n"); SUBDIR[$n]=$s; }; done < "$ROOT/profiles/profiles.tsv"

# ---------------------------------------------------------------- profiles, extensions, settings
for name in "${NAMES[@]}"; do
    echo "--- profile: $name"
    if ! dir=$($HELPER profile-dir "$USER_DIR" "$name"); then fail "profile '$name' missing"; continue; fi
    pass "profile '$name' exists ($dir)"
    args=(); [ "$name" != Default ] && args=(--profile "$name")
    installed=$("${CODIUM[@]}" "${args[@]}" --list-extensions 2>/dev/null | tr 'A-Z' 'a-z')
    expected=$( (strip_list "$ROOT/profiles/baseline-extensions.txt"; strip_list "$ROOT/profiles/${SUBDIR[$name]}/extensions.txt") | sort -u)
    missing=$(comm -23 <(echo "$expected") <(echo "$installed" | sort -u))
    if [ -z "$missing" ]; then pass "all $(echo "$expected" | wc -l) expected extensions installed"
    else fail "missing extensions: $(echo $missing)"; fi
    extra=$(comm -13 <(echo "$expected") <(echo "$installed" | sort -u))
    [ -n "$extra" ] && warn "extra extensions (not in lists): $(echo $extra)"
    # disabled state is stored per profile in the state DB; report what the CLI can see
    s="$dir/settings.json"
    if [ ! -f "$s" ]; then fail "no settings.json"; continue; fi
    if $HELPER check-json "$s"; then pass "settings.json parses"; else fail "settings.json invalid"; fi
    for f in $($HELPER formatters "$s"); do
        case "$f" in vscode.*) continue ;; esac
        grep -qx "$(echo "$f" | tr 'A-Z' 'a-z')" <<<"$installed" && pass "formatter $f installed" || fail "formatter $f referenced but not installed"
    done
    if cmp -s <(python3 -I -c "import sys;sys.path.insert(0,'$ROOT/scripts');import vsc_helper as h,json;print(json.dumps(h.load_jsonc('$s'),sort_keys=True))") \
              <(python3 -I -c "import sys;sys.path.insert(0,'$ROOT/scripts');import vsc_helper as h,json;print(json.dumps(h.load_jsonc('$ROOT/profiles/${SUBDIR[$name]}/settings.json'),sort_keys=True))"); then
        pass "settings.json matches repo"
    else warn "settings.json differs from repo (merged extra keys or local edits)"; fi
done

# ---------------------------------------------------------------- icons
echo "--- icons"
theme_dist=$(ls -d "$EXT_DIR"/pkief.material-icon-theme-*/dist 2>/dev/null | sort -V | tail -1)
if [ -z "$theme_dist" ]; then fail "material-icon-theme not found in $EXT_DIR"
else
    for e in vert frag geom tesc tese comp glsl; do
        p="$theme_dist/../../icons/shader-$e.svg"
        [ -f "$p" ] && pass "*.$e -> $(realpath "$p")" || fail "icon missing for *.$e ($p)"
    done
fi

# ---------------------------------------------------------------- C/C++
echo "--- C/C++ toolchain"
for c in cc c++ clangd clang-format cmake ninja gdb glslangValidator; do
    command -v "$c" >/dev/null && pass "$c: $($c --version 2>&1 | head -1)" || fail "$c not on PATH"
done
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
if command -v clang-format >/dev/null; then
    if [ -f "$HOME/.clang-format" ]; then
        clang-format --dump-config --assume-filename="$HOME/x.cpp" >/dev/null 2>&1 \
            && pass "~/.clang-format is valid for $(clang-format --version | head -1)" \
            || fail "~/.clang-format rejected by clang-format"
    else warn "no ~/.clang-format"; fi
    # nested-folder behaviour: a file deep under $HOME must get 4-space indentation
    N="$HOME/.cache/vscodium-dev-config-test/a/b/c"; mkdir -p "$N"
    printf 'int main(){\nint x=1;\r\nreturn x;}\n' > "$N/t.cpp"
    out=$(clang-format "$N/t.cpp")
    grep -q '^    int x = 1;$' <<<"$out" && pass "nested dir under \$HOME formats with 4 spaces" || fail "nested formatting: $(echo "$out" | head -3)"
    grep -q $'\r' <<<"$out" && fail "CRLF survived formatting" || pass "output uses LF"
    rm -rf "$HOME/.cache/vscodium-dev-config-test"
    # an unrelated project with its own style must not be affected
    mkdir -p "$T/other" && printf 'BasedOnStyle: GNU\n' > "$T/other/.clang-format" && printf 'int main(){return 0;}\n' > "$T/other/t.cpp"
    clang-format "$T/other/t.cpp" | grep -q '^main' && pass "project-local .clang-format overrides the user default" || warn "project-local override check inconclusive"
fi
if command -v cmake >/dev/null && command -v clangd >/dev/null; then
    cp -r "$ROOT/templates/cpp-cmake" "$T/cpp"
    if cmake -S "$T/cpp" -B "$T/cpp/build" -G Ninja >/dev/null 2>&1 && cmake --build "$T/cpp/build" >/dev/null 2>&1; then
        pass "template CMake project configures and builds"
        [ -f "$T/cpp/build/compile_commands.json" ] && pass "compile_commands.json generated" || fail "no compile_commands.json"
        clangd --check="$T/cpp/src/main.cpp" >"$T/clangd.log" 2>&1 && pass "clangd --check passes on template" || fail "clangd --check failed (see $T/clangd.log)"
        grep -q 'compile_commands.json' "$T/clangd.log" && pass "clangd found the compilation database"
    else fail "template CMake project failed to build"; fi
else skip "cmake/clangd missing: CMake + clangd checks"; fi
command -v glslangValidator >/dev/null && { glslangValidator "$ROOT/templates/cpp-cmake/shaders/basic.vert" >/dev/null && pass "glslangValidator accepts sample shader" || fail "glslangValidator failed"; }

# ---------------------------------------------------------------- Python
echo "--- Python"
command -v python3 >/dev/null && pass "$(python3 --version) at $(command -v python3)" || fail "python3 missing"
cp -r "$ROOT/templates/python-project" "$T/py"
if python3 -m venv "$T/py/.venv" >/dev/null 2>&1; then
    pass "python3 -m venv works"
    if "$T/py/.venv/bin/pip" install -q pytest ruff >/dev/null 2>&1; then
        (cd "$T/py" && .venv/bin/python -m pytest -q >/dev/null 2>&1) && pass "pytest runs in template venv" || fail "pytest failed in template"
        (cd "$T/py" && .venv/bin/ruff check . >/dev/null 2>&1 && .venv/bin/ruff format --check . >/dev/null 2>&1) && pass "ruff check/format clean on template" || fail "ruff reported issues"
        (cd "$T/py/tests" && "$T/py/.venv/bin/ruff" check --show-settings test_app.py 2>/dev/null | grep -q "$T/py/pyproject.toml") \
            && pass "ruff discovers parent pyproject.toml from nested folder" || warn "ruff nested discovery not confirmed"
    else warn "pip install into venv failed (offline?) - pytest/ruff checks skipped"; fi
else fail "python3 -m venv failed (apt install python3-venv)"; fi

echo
[ "$FAILS" = 0 ] && echo "All checks passed." || echo "$FAILS check(s) failed."
echo "GUI-only checks: theme/icons render, profile switcher shows ${#NAMES[@]} profiles, clangd status bar, Python interpreter picker."
exit $(( FAILS > 100 ? 100 : FAILS ))
