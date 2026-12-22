#!/usr/bin/env python3
"""Fail if tracked files contain secrets or personal info that should not be public."""
import os
import re
import subprocess
import sys
from private_terms import contains_private_term, private_patterns

# Never pass the private configuration to pull-request code. The generic
# checks still run there; the full scan is required locally and on main.
generic_pr = (
    sys.argv[1:] == ["--generic-only"]
    and os.environ.get("GITHUB_ACTIONS") == "true"
    and os.environ.get("GITHUB_EVENT_NAME") == "pull_request"
)
if sys.argv[1:] and not generic_pr:
    raise SystemExit("Invalid scan mode; scan blocked.")
private = [] if generic_pr else private_patterns()

files = subprocess.check_output(["git", "ls-files", "-z"]).split(b"\0")
patterns = [
    ("private key", re.compile(rb"BEGIN [A-Z ]*PRIVATE KEY")),
    ("github token", re.compile(rb"ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}")),
    ("aws key", re.compile(rb"AKIA[0-9A-Z]{16}")),
    ("email", re.compile(rb"[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}", re.I)),
    ("windows user path", re.compile(rb"[A-Za-z]:\\\\Users\\\\[^\\\s]+", re.I)),
    ("windows user path", re.compile(rb"[A-Za-z]:\\Users\\[^\\\s]+", re.I)),
    ("unix home path", re.compile(rb"/home/[A-Za-z0-9._-]+")),
    ("workers.dev host", re.compile(rb"[A-Za-z0-9.-]+\.workers\.dev", re.I)),
    ("ipv4 address", re.compile(rb"\b(?:\d{1,3}\.){3}\d{1,3}\b")),
]
# License and engine text can contain emails or version-like numbers. Allow known public ones.
allow_email = re.compile(rb"noreply\.github\.com$|quaternius|example\.com$", re.I)
allow_ip = {b"127.0.0.1", b"0.0.0.0"}


def blocked_filename(path):
    name = path.rsplit("/", 1)[-1].casefold()
    # Examples still go through the content scan below.
    if name in {".env.example", ".dev.vars.example"}:
        return False
    return (
        name in {".env", ".dev.vars", ".xenia-private-terms.json"}
        or name.startswith((".env.", ".dev.vars."))
        or name in {"export_presets.cfg", "id_rsa", "id_ed25519"}
        or name.endswith((".pem", ".key", ".p12", ".pfx", ".sqlite", ".sqlite3", ".db"))
    )


def finding(path, detail):
    # File names themselves can contain private info. Actions logs are public.
    return detail if os.environ.get("GITHUB_ACTIONS") == "true" else f"{path!r}: {detail}"

bad = []
for raw in files:
    if not raw:
        continue
    path = os.fsdecode(raw)
    if contains_private_term(raw, private):
        bad.append("private term in tracked filename")
        continue
    if blocked_filename(path):
        bad.append(finding(path, "local configuration, key or database filename"))
        continue
    try:
        data = open(path, "rb").read()
    except OSError:
        bad.append(finding(path, "could not read tracked file"))
        continue
    if contains_private_term(data, private):
        bad.append("private term in tracked content")
    if path == "scripts/check-public-safe.py":
        continue
    if b"\0" in data[:8000]:
        continue
    for label, rx in patterns:
        for m in rx.finditer(data):
            hit = m.group(0)
            if label == "email" and allow_email.search(hit):
                continue
            if label == "ipv4 address":
                parts = hit.split(b".")
                if hit in allow_ip or any(int(p) > 255 for p in parts):
                    continue
                # Godot and library versions are dotted numbers, not addresses, when a part is not a normal octet? already checked.
                # Skip versions like 4.8.0.0? still looks like ip. Check nearby word "version".
                start = max(0, m.start() - 24)
                ctx = data[start:m.end() + 8].lower()
                if b"version" in ctx or b"godot" in ctx:
                    continue
            line = data[: m.start()].count(b"\n") + 1
            bad.append(finding(path, f"line {line}: {label}"))

if bad:
    print("Not safe to make public:")
    print("\n".join(bad))
    sys.exit(1)
print("Generic public-safe scan passed (PR; private terms not supplied)." if generic_pr else "Public-safe scan passed.")
