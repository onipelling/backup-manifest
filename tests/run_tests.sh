#!/usr/bin/env bash
# End-to-end checks for bin/manifest using a throwaway home directory.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
MANIFEST_CLI="$REPO_ROOT/bin/manifest"
CHECKER="$REPO_ROOT/tools/config_check.py"

failures=0

report() {
    local label="$1"
    local status="$2"
    if [ "$status" -eq 0 ]; then
        printf 'ok   %s\n' "$label"
    else
        printf 'fail %s\n' "$label"
        failures=$((failures + 1))
    fi
}

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

mkdir -p "$work/home/docs" "$work/home/.git"
printf 'alpha\n' > "$work/home/notes.txt"
printf 'beta\n' > "$work/home/docs/todo.txt"
printf 'gamma\n' > "$work/home/.git/HEAD"

cat > "$work/config.yml" <<YAML
root: "$work/home"
algorithm: "sha256"
manifest: ".manifest.sha256"
exclude:
  - ".git"
  - "docs"
follow_symlinks: false
YAML

python3 "$CHECKER" "$work/config.yml"
report "config validates" $?

python3 "$CHECKER" --shell "$work/config.yml" | grep -q '^exclude=.git docs$'
report "excludes are emitted" $?

"$MANIFEST_CLI" -c "$work/config.yml" write
report "write produces a manifest" $?

test -f "$work/home/.manifest.sha256"
report "manifest file exists" $?

grep -q 'notes.txt' "$work/home/.manifest.sha256"
report "manifest lists tracked files" $?

if grep -q 'todo.txt' "$work/home/.manifest.sha256"; then
    report "excluded tree is skipped" 1
else
    report "excluded tree is skipped" 0
fi

"$MANIFEST_CLI" -c "$work/config.yml" verify >/dev/null
report "verify accepts a clean tree" $?

printf 'alpha changed\n' > "$work/home/notes.txt"
if "$MANIFEST_CLI" -c "$work/config.yml" verify >/dev/null 2>&1; then
    report "verify detects edits" 1
else
    report "verify detects edits" 0
fi

"$MANIFEST_CLI" -c "$work/config.yml" config | grep -q "^root=$work/home$"
report "config command prints root" $?

if [ "$failures" -ne 0 ]; then
    printf '%d failing checks\n' "$failures"
    exit 1
fi
printf 'all checks passed\n'
