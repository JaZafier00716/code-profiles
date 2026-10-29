#!/usr/bin/env bash
# Copy a project template:  scripts/new-project.sh cpp|python <target-dir>
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
case "${1:-}" in cpp) src=cpp-cmake ;; python) src=python-project ;; *) echo "usage: $0 cpp|python DIR" >&2; exit 2 ;; esac
dst="${2:?target dir}"
[ -e "$dst" ] && [ -n "$(ls -A "$dst" 2>/dev/null)" ] && { echo "$dst is not empty" >&2; exit 1; }
mkdir -p "$dst" && cp -r "$ROOT/templates/$src/." "$dst/"
if [ "$1" = python ]; then
    echo "Next: cd $dst && python3 -m venv .venv && .venv/bin/pip install pytest ruff ipykernel"
    echo "      (or: uv sync, if you use uv)"
else
    echo "Next: open $dst in the C/C++ profile; CMake Tools -> Configure (preset 'debug')."
fi
