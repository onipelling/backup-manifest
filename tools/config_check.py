#!/usr/bin/env python3
"""Validate config/manifest.yml and optionally print shell assignments.

The config is a deliberately small YAML subset: top level scalars plus one
list of strings. Anything outside that shape is reported as an error.
"""

import argparse
import sys

ALLOWED_KEYS = ("root", "algorithm", "manifest", "exclude", "follow_symlinks")
ALLOWED_ALGORITHMS = ("sha256",)
RESERVED = ("=", "\n", "\r")


def parse_scalar(text):
    text = text.strip()
    if len(text) >= 2 and text[0] == text[-1] and text[0] in "\"'":
        return text[1:-1]
    if text == "true":
        return True
    if text == "false":
        return False
    return text


def parse(text):
    data = {}
    current = None
    for number, raw in enumerate(text.splitlines(), start=1):
        stripped = raw.rstrip().strip()
        if not stripped or stripped.startswith("#"):
            continue
        if stripped.startswith("- "):
            if current is None or not isinstance(data.get(current), list):
                raise ValueError("line %d: list item without a list key" % number)
            data[current].append(parse_scalar(stripped[2:]))
            continue
        if ":" not in stripped:
            raise ValueError("line %d: expected 'key: value'" % number)
        key, _, value = stripped.partition(":")
        key = key.strip()
        if key in data:
            raise ValueError("line %d: duplicate key %r" % (number, key))
        if value.strip():
            data[key] = parse_scalar(value)
            current = None
        else:
            data[key] = []
            current = key
    return data


def validate(data):
    unknown = sorted(set(data) - set(ALLOWED_KEYS))
    if unknown:
        raise ValueError("unknown keys: %s" % ", ".join(unknown))
    missing = [key for key in ("root", "algorithm", "manifest") if key not in data]
    if missing:
        raise ValueError("missing keys: %s" % ", ".join(missing))
    for key in ("root", "manifest"):
        value = data[key]
        if not isinstance(value, str) or not value:
            raise ValueError("%s must be a non-empty string" % key)
    if data["algorithm"] not in ALLOWED_ALGORITHMS:
        raise ValueError("algorithm must be one of: %s" % ", ".join(ALLOWED_ALGORITHMS))
    if "follow_symlinks" in data and not isinstance(data["follow_symlinks"], bool):
        raise ValueError("follow_symlinks must be true or false")
    excludes = data.get("exclude", [])
    if not isinstance(excludes, list) or not all(isinstance(item, str) for item in excludes):
        raise ValueError("exclude must be a list of strings")
    for key, value in data.items():
        items = value if isinstance(value, list) else [value]
        for item in items:
            if isinstance(item, str) and any(char in item for char in RESERVED):
                raise ValueError("%s contains a reserved character" % key)
    return data


def shell_lines(data):
    yield "root=%s" % data["root"]
    yield "algorithm=%s" % data["algorithm"]
    yield "manifest=%s" % data["manifest"]
    yield "follow_symlinks=%s" % ("true" if data.get("follow_symlinks") else "false")
    yield "exclude=%s" % " ".join(data.get("exclude", []))


def main(argv=None):
    parser = argparse.ArgumentParser(description="validate the manifest config")
    parser.add_argument("path")
    parser.add_argument("--shell", action="store_true", help="print shell assignments")
    args = parser.parse_args(argv)
    try:
        with open(args.path, "r", encoding="utf-8") as handle:
            data = validate(parse(handle.read()))
    except (OSError, ValueError) as error:
        print("config error: %s" % error, file=sys.stderr)
        return 1
    if args.shell:
        for line in shell_lines(data):
            print(line)
    else:
        print("config ok: %s" % args.path)
    return 0


if __name__ == "__main__":
    sys.exit(main())
