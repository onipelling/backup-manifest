# backup-manifest

Home directories drift. This tool writes a checksum manifest for a directory
tree and later tells you which files were added, edited, or deleted, without
a network connection or a package install.

## What it does

- Walks the configured root and hashes every regular file with sha256.
- Skips paths listed under `exclude`, including everything below them.
- Writes one `<digest>  <relative path>` line per file, sorted for stable diffs.
- `verify` re-hashes the tree and reports missing or changed files.
- Exits 1 when verify finds problems, 0 when the tree matches.

## Usage

```sh
bin/manifest write
bin/manifest verify
bin/manifest config
```

`write` overwrites the manifest in place. Run it after a known-good snapshot,
then keep the manifest next to your backups.

## Configuration

`config/manifest.yml` is a small YAML subset: top level keys plus one list.
The loader understands `root`, `algorithm` (sha256 only), `manifest`,
`exclude`, and `follow_symlinks`; anything else is rejected by
`tools/config_check.py` before a single file is hashed.

## Caveats

- Only regular files are tracked; directories, sockets, and symlinks are ignored.
- Config values cannot contain `=` or newlines, because they reach the shell
  as `key=value` lines.
- A manifest is a snapshot, not a backup: it proves change, not recoverability.
- Hashing a large tree takes time, so exclude caches and build output.

## Tests

```sh
tests/run_tests.sh
```
