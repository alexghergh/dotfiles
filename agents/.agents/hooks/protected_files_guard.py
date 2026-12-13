#!/usr/bin/env python3
"""Keep agents away from credential files and from their own configuration.

Two lists of files are protected.

1. Credential files may not be read or written. They are recognized by name,
   wherever they are: `.env` files, anything inside a `secrets` folder, private
   keys and certificate bundles, password databases, the files where common
   tools keep a login or token, and the user's address list. The exact list is
   in `_CREDENTIAL_RE`. Names that ordinary projects also use, such as
   `config.json` or `auth.json`, count only inside the tool's own folder.
2. Agent configuration may be read but not written: the settings and hooks of
   Claude Code, Codex and Antigravity, and the shared hooks, skills and
   directives in `~/.agents`. A hook or setting runs commands outside every
   sandbox, so an agent that can change them can escape its own. The paths are
   in `_CONFIG_PATHS`, and match through symlinks, so the dotfiles copies are
   protected too. Every repo's `.git` folder counts as well: deleting its
   `objects` loses all unpushed history, and the Claude Code sandbox cannot
   protect it in every repo, because on Linux it ignores a wildcard in the
   middle of a write rule such as `~/**/.git` (claude-code#92684).

A file tool call that breaks a rule is refused. A shell command that names a
credential file is refused, and one that names agent configuration or a `.git`
folder asks the user, because the guard cannot tell whether the command only
reads it. Git itself never names its folder, so plain `git` commands pass. The
guard only sees the text of a call: a command that builds a path while it runs
gets past it, which is why the agents' own sandbox rules stay in place as well.
"""

import os
import re
import shlex

import harness_adapter

_CREDENTIAL_RE = re.compile(
    # a file or folder with this name anywhere
    r"(^|/)(\.env(\.[^/]*)?|secrets"
    r"|id_rsa|id_dsa|id_ecdsa|id_ecdsa_sk|id_ed25519|id_ed25519_sk"
    r"|\.git-credentials|\.credentials\.json|rclone\.conf"
    r"|\.netrc|\.pgpass|\.npmrc|\.pypirc)(/|$)"
    # a file with this extension
    r"|\.(pem|key|p12|pfx|kdbx)$"
    # a generic name, only inside its tool's folder
    r"|(^|/)(\.aws/credentials|\.cargo/credentials(\.toml)?|\.kube/config"
    r"|\.docker/config\.json|\.codex/auth\.json"
    r"|\.config/agents/private-emails)$"
)

# relative to the home folder; a folder protects everything inside it
_CONFIG_PATHS = (
    ".claude/settings.json",
    ".claude/hooks",
    ".codex/config.toml",
    ".codex/rules",
    ".gemini/antigravity-cli/settings.json",
    ".gemini/config",
    ".agents/hooks",
    ".agents/skills",
    ".agents/directives.md",
)

_GIT_FOLDER_RE = re.compile(r"(^|/)\.git(/|$)")

# characters that separate a path from the syntax around it, e.g. in
# `>~/.codex/config.toml`, `--file=~/.claude/settings.json`, or a quoted path
# inside an inline script such as `python3 -c 'rmtree(".git")'`
_SEPARATOR_RE = re.compile(r"[<>|&;()=,'\"\s]")

_CREDENTIAL_REASON = (
    "the call touches a credential file; these are off limits, ask the user "
    "instead"
)
_CONFIG_WRITE_REASON = (
    "the call changes agent configuration (settings, hooks, skills or "
    "directives) or a .git folder; only the user changes these, and git "
    "changes go through git commands"
)
_CONFIG_COMMAND_REASON = (
    "the command names agent configuration (settings, hooks, skills or "
    "directives) or a .git folder; read it with a file tool, use git "
    "commands for the repo, or ask the user to change it"
)


def check(access: str) -> harness_adapter.Verdict:
    """Return a refusal or a question when a call touches a protected file."""
    verdict: harness_adapter.Verdict = None
    for line in access.splitlines():
        kind, _, target = line.partition(" ")
        paths = _command_paths(target) if kind == "run" else [target]
        if any(_CREDENTIAL_RE.search(path) for path in paths):
            return ("deny", _CREDENTIAL_REASON)
        if not any(_is_config(path) for path in paths):
            continue
        if kind == "write":
            return ("deny", _CONFIG_WRITE_REASON)
        if kind == "run":
            verdict = ("ask", _CONFIG_COMMAND_REASON)
    return verdict


def _command_paths(command: str) -> list[str]:
    """Return the words of a shell command that may be paths."""
    try:
        words = shlex.split(command)
    except ValueError:
        words = command.split()
    pieces = (piece for word in words for piece in _SEPARATOR_RE.split(word))
    return [piece for piece in pieces if piece]


def _is_config(path: str) -> bool:
    """Return whether the path is agent configuration or a `.git` folder."""
    if _GIT_FOLDER_RE.search(path):
        return True
    path = path.replace("${HOME}", "~").replace("$HOME", "~")
    if "/" not in path:
        return False
    candidates = _forms(os.path.expanduser(path))
    return any(
        candidate == protected or candidate.startswith(protected + "/")
        for candidate in candidates
        for protected in _protected_forms()
    )


def _protected_forms() -> set[str]:
    """Return every protected path, as written and with symlinks resolved."""
    home = os.path.expanduser("~")
    return {
        form
        for relative in _CONFIG_PATHS
        for form in _forms(os.path.join(home, relative))
    }


def _forms(path: str) -> set[str]:
    """Return the absolute path, and the same path with symlinks resolved."""
    absolute = os.path.abspath(path)
    return {absolute, os.path.realpath(absolute)}


harness_adapter.run(check, part="access")
