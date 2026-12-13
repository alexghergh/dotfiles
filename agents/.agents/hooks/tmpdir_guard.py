#!/usr/bin/env python3
"""Claude specific: Refuse a shell command that uses `$TMPDIR`.

This is a habit correction for Claude Code, not a safety guard. Claude Code sets
`TMPDIR` to one folder inside its sandbox and leaves it at `/tmp` outside, so a
file written to `$TMPDIR` in one mode is missing in the other (claude-code
#63313, #78687, both closed as not planned). `/tmp/claude` is writable in every
mode.
"""

import re

import harness_adapter

_TMPDIR_RE = re.compile(r"\$\{?TMPDIR\b")

_REASON = (
    "$TMPDIR is not reliably exposed across sandboxed and unsandboxed "
    "shells; put temp files under /tmp/claude"
)


def check(command: str) -> harness_adapter.Verdict:
    """Return a refusal when the command uses `$TMPDIR`."""
    if _TMPDIR_RE.search(command):
        return ("deny", _REASON)
    return None


harness_adapter.run(check, part="command")
