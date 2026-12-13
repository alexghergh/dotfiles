#!/usr/bin/env python3
"""Warn the model after an edit that added non-ASCII characters.

The ASCII rule in `~/.agents/AGENTS.md` covers prose, comments and docs, with
exceptions such as third-party names and text that has to stay verbatim. Only
the model knows the context, so this never blocks: it lists what the edit added
and asks the model to check it against the rule.
"""

import harness_adapter

_SHOWN_LINES = 5


def check(text: str) -> harness_adapter.Verdict:
    """Return a warning when the text contains non-ASCII characters."""
    offenses = []
    for number, line in enumerate(text.splitlines(), 1):
        found = sorted({char for char in line if ord(char) > 127})
        if found:
            chars = " ".join(f"{char!r} (U+{ord(char):04X})" for char in found)
            offenses.append(f"line {number}: {chars}")
    if not offenses:
        return None
    shown = offenses[:_SHOWN_LINES]
    if len(offenses) > _SHOWN_LINES:
        shown.append(f"and {len(offenses) - _SHOWN_LINES} more lines")
    return (
        "warn",
        f"This edit added non-ASCII characters ({'; '.join(shown)}; line "
        "numbers count from the start of the added text). Re-read the ASCII "
        "rule in ~/.agents/AGENTS.md. If the characters are intended and the "
        "context allows them, keep them; otherwise rewrite them with ASCII "
        "equivalents.",
    )


harness_adapter.run(check, part="new-text")
