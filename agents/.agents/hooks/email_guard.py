#!/usr/bin/env python3
"""Refuse a text that contains the user's email address.

Agents tend to fill in contact details on their own, e.g. a `User-Agent` or
`From` header for Wikipedia or SEC, whose API policies ask for a contact
address.

The addresses come from `~/.config/agents/private-emails`.

Without the list the guard refuses every text, so that a new machine does not
run unprotected without anyone noticing.

Note that an address read at runtime, such as `$(git config user.email)` inside
a `curl` call, is not caught.
"""

import os
import re

import harness_adapter

_LIST_PATH = os.path.expanduser("~/.config/agents/private-emails")

_REASON = (
    "the call contains the user's email address; never send it to an "
    "outside service or write it into a file; if a command or file "
    "needs it, ask the user to add it"
)

_NO_LIST_REASON = (
    f"the email guard has no address list at {_LIST_PATH}; ask "
    "the user to create it"
)


def _address_pattern(entry: str) -> str:
    """Build the pattern for one line of the address list."""
    if "@" not in entry:
        entry += "@"
    # an entry only matches at the start of an address, not inside a longer name
    return r"(?<![\w.+-])" + re.escape(entry).replace("@", "(?:@|%40)")


def check(text: str) -> harness_adapter.Verdict:
    """Return a refusal when the text contains one of the user's addresses."""
    try:
        with open(_LIST_PATH) as address_list:
            lines = [line.strip() for line in address_list]
    except FileNotFoundError:
        return ("deny", _NO_LIST_REASON)
    entries = [line for line in lines if line and not line.startswith("#")]
    if not entries:
        return ("deny", _NO_LIST_REASON)
    pattern = "|".join(_address_pattern(entry) for entry in entries)
    if re.search(pattern, text, re.IGNORECASE):
        return ("deny", _REASON)
    return None


harness_adapter.run(check, part="call")
