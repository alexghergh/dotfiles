#!/usr/bin/env python3
"""Give the model the standing directives with every prompt.

The directives are the short list of style rules in `~/.agents/directives.md`,
repeated on every prompt because the model drifts from them over a long
session, even though `AGENTS.md` holds the full rules.
"""

import os

import harness_adapter

with open(os.path.expanduser("~/.agents/directives.md")) as directives:
    harness_adapter.inject(directives.read())
