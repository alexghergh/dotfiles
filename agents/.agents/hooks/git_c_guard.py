#!/usr/bin/env python3
"""Refuse a shell command that uses `git -C`.

This is a habit correction, not a safety guard. The agents' allow rules match a
command by how it starts, so `git status` runs without a prompt while `git -C
<path> status` matches nothing and prompts every time. Running git from the
repo's own folder keeps the prompt-free form.
"""

import re

import harness_adapter

_GIT_C_RE = re.compile(r"\bgit\s+-C")

_REASON = (
    "git -C matches no allow rule and always prompts; run git from the "
    "repo cwd instead"
)


def check(command: str) -> harness_adapter.Verdict:
    """Return a refusal when the command uses `git -C`."""
    if _GIT_C_RE.search(command):
        return ("deny", _REASON)
    return None


harness_adapter.run(check, part="command")
