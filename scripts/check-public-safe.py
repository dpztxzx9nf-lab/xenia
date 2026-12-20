#!/usr/bin/env python3
"""Fail if tracked files contain secrets or personal info that should not be public."""
import re
import subprocess
import sys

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

bad = []
for raw in files:
    if not raw:
        continue
    path = raw.decode()
    if path == "scripts/check-public-safe.py":
        continue
    try:
        data = open(path, "rb").read()
    except OSError:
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
            bad.append(f"{path}:{line}: {label}")

if bad:
    print("Not safe to make public:")
    print("\n".join(bad))
    sys.exit(1)
print("Public-safe scan passed.")
