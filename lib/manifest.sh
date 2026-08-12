#!/usr/bin/env bash
# Shared helpers for bin/manifest. Sourced by the CLI, never executed alone.

MANIFEST_ROOT="."
MANIFEST_ALGORITHM="sha256"
MANIFEST_FILE=".manifest.sha256"
MANIFEST_FOLLOW_SYMLINKS="false"
MANIFEST_EXCLUDES=""

log() {
    printf '%s\n' "$*" >&2
}

die() {
    log "error: $*"
    exit 1
}

load_config() {
    local file="$1"
    local key value
    [ -f "$file" ] || die "config not found: $file"
    while IFS='=' read -r key value; do
        [ -n "$key" ] || continue
        case "$key" in
            root) MANIFEST_ROOT="$value" ;;
            algorithm) MANIFEST_ALGORITHM="$value" ;;
            manifest) MANIFEST_FILE="$value" ;;
            follow_symlinks) MANIFEST_FOLLOW_SYMLINKS="$value" ;;
            exclude) MANIFEST_EXCLUDES="$value" ;;
            *) die "unexpected config key: $key" ;;
        esac
    done < <(python3 "$SCRIPT_DIR/../tools/config_check.py" --shell "$file")
}

print_config() {
    printf 'root=%s\n' "$MANIFEST_ROOT"
    printf 'algorithm=%s\n' "$MANIFEST_ALGORITHM"
    printf 'manifest=%s\n' "$MANIFEST_FILE"
    printf 'follow_symlinks=%s\n' "$MANIFEST_FOLLOW_SYMLINKS"
    printf 'exclude=%s\n' "$MANIFEST_EXCLUDES"
}

hash_file() {
    local path="$1"
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$path" | cut -d' ' -f1
    elif command -v shasum >/dev/null 2>&1; then
        shasum -a 256 "$path" | cut -d' ' -f1
    else
        die "no sha256 implementation found"
    fi
}

is_excluded() {
    local rel="$1"
    local pattern
    for pattern in $MANIFEST_EXCLUDES; do
        case "$rel" in
            $pattern|$pattern/*) return 0 ;;
        esac
    done
    return 1
}

walk_files() {
    local root="$1"
    local path rel
    find "$root" -type f -print | while IFS= read -r path; do
        rel="${path#"$root"/}"
        if [ "$rel" = "$MANIFEST_FILE" ]; then
            continue
        fi
        if is_excluded "$rel"; then
            continue
        fi
        printf '%s\n' "$rel"
    done | LC_ALL=C sort
}

write_manifest() {
    local root="$1"
    local output="$2"
    local rel digest
    : > "$output"
    while IFS= read -r rel; do
        digest="$(hash_file "$root/$rel")"
        printf '%s  %s\n' "$digest" "$rel" >> "$output"
    done < <(walk_files "$root")
}

verify_manifest() {
    local root="$1"
    local output="$2"
    local line rel expected actual
    local checked=0 problems=0
    [ -f "$output" ] || die "manifest not found: $output"
    while IFS= read -r line; do
        [ -n "$line" ] || continue
        expected="${line%%  *}"
        rel="${line#*  }"
        checked=$((checked + 1))
        if [ ! -f "$root/$rel" ]; then
            log "missing: $rel"
            problems=$((problems + 1))
            continue
        fi
        actual="$(hash_file "$root/$rel")"
        if [ "$actual" != "$expected" ]; then
            log "changed: $rel"
            problems=$((problems + 1))
        fi
    done < "$output"
    printf 'checked %d entries, %d problems\n' "$checked" "$problems"
    [ "$problems" -eq 0 ]
}
