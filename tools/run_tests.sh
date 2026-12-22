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
    if [[ ! -s "$suite" ]]; then
        echo "$suite: empty registration" >&2
        exit 1
    fi
    while IFS= read -r variant || [[ -n "$variant" ]]; do
        read -r -a fields <<< "$variant"
        args=(--headless --path .)
        case "${fields[0]:-}" in
            default)  ;;
            fixed-60) args+=(--fixed-fps 60) ;;
            *) echo "$suite: expected default or fixed-60" >&2; exit 1 ;;
        esac
        args+=(--script "res://$script")
        if (( ${#fields[@]} > 1 )); then
            if [[ ${fields[1]} != -- || ${#fields[@]} -lt 3 ]]; then
                echo "$suite: use -- before script arguments" >&2
                exit 1
            fi
            args+=("${fields[@]:1}")
        fi
        echo "Running $script ($variant)"
        run_godot "${args[@]}" </dev/null
    done < "$suite"
done
