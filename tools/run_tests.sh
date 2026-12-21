#!/usr/bin/env bash
set -euo pipefail

cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
godot_bin="${GODOT:-godot}"
log=$(mktemp)
trap 'rm -f "$log"' EXIT

run_godot() {
    # A GDScript error can abort just one function and still reach quit(0).
    "$godot_bin" "$@" 2>&1 | tee "$log"
    if grep -Fq 'SCRIPT ERROR:' "$log"; then
        echo "Godot reported a script error: $*" >&2
        exit 1
    fi
}

run_godot --headless --import --path .

# Only opt-in suites: tests/ also contains helpers and renderer-only scripts.
export LC_ALL=C
shopt -s nullglob
suites=(tests/*.headless)
if (( ${#suites[@]} == 0 )); then
    echo "No headless suites registered in tests/" >&2
    exit 1
fi

for suite in "${suites[@]}"; do
    script="${suite%.headless}.gd"
    if [[ ! -f "$script" ]]; then
        echo "$suite: missing $script" >&2
        exit 1
    fi
    args=(--headless --path .)
    case "$(<"$suite")" in
        default)  ;;
        fixed-60) args+=(--fixed-fps 60) ;;
        *) echo "$suite: expected default or fixed-60" >&2; exit 1 ;;
    esac
    echo "Running $script"
    run_godot "${args[@]}" --script "res://$script"
done
