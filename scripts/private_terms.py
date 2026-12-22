"""Private literal patterns shared by the source and Windows package checks."""
import json
import os
import re
from pathlib import Path

CONFIG_ENV = "XENIA_PRIVATE_TERMS_JSON"
CONFIG_FILE = Path.home() / ".xenia-private-terms.json"


def private_patterns():
    raw = os.environ.get(CONFIG_ENV)
    try:
        if raw is None and os.environ.get("GITHUB_ACTIONS") != "true":
            raw = CONFIG_FILE.read_text(encoding="utf-8")
        terms = json.loads(raw or "null")
        if (
            not isinstance(terms, list)
            or any(not isinstance(term, str) or len(term.strip()) < 3 or term != term.strip() for term in terms)
            or len({term.casefold() for term in terms}) < 2
        ):
            raise ValueError
        return [re.compile(re.escape(term.encode("utf-8")), re.I) for term in terms]
    except (OSError, ValueError, TypeError, UnicodeError):
        raise SystemExit("Private-term configuration missing or invalid; scan blocked.") from None


def contains_private_term(data, patterns):
    return any(pattern.search(data) for pattern in patterns)
