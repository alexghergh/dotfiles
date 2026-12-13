"""Generic guard / script that turns regular shell scripts into harness inputs.

Every script in this folder is a hook, and every hook runs in one of two ways.
Without arguments it is a plain shell command. With `--harness <name>`, where
the name is `claude`, `codex` or `gemini`, it runs as that agent's hook: it
reads the agent's JSON payload on stdin and prints its answer in the format the
agent expects. This file holds everything that differs between the agents, so
the hook scripts themselves know nothing about them.

There are two kinds of hooks, and each kind ends with its own call.

1. A guard script is a check; it checks a tool call and ends with
   `harness_adapter.run(check, part)`. `check` takes a text and returns `None`
   when the text is fine, or a `(decision, reason)` pair when it is not. The
   decision `deny` refuses the call, `ask` asks the user, and `warn` lets the
   call through and only tells the model the reason. A `deny` or `ask` guard
   runs before the tool call, a `warn` guard after it. `part` names what the
   guard checks:

   - `call`: the arguments of the tool call, as one JSON text.
   - `command`: the shell command the call runs.
   - `new-text`: the text an edit adds to a file.
   - `access`: what the call touches, one line each: `read <path>` and
     `write <path>` for a file tool, `run <command>` for a shell command, with
     the command's line breaks turned into spaces.

   A call without that part is let through unchecked. From a shell, a guard
   reads the text on stdin and answers like a linter: exit code 0 when the text
   is fine or only draws a warning, 1 for `deny`, 2 for `ask`, with the reason
   on stderr.

2. A prompt hook adds text to every prompt the user sends, and ends with
   `harness_adapter.inject(text)`. From a shell, it prints the text.
"""

import argparse
import json
import re
import sys
from collections.abc import Callable
from typing import Any, Literal

type Decision = Literal["deny", "ask", "warn"]
type Verdict = tuple[Decision, str] | None
type Check = Callable[[str], Verdict]
type Part = Literal["call", "command", "new-text", "access"]
# a hook payload is whatever JSON the agent sends
type Payload = dict[str, Any]
type PartPicker = Callable[[Payload], str | None]

_EXIT_CODES: dict[Decision, int] = {"deny": 1, "ask": 2, "warn": 0}


def run(check: Check, part: Part) -> None:
    """Run the guard `check` on stdin, from a shell or as an agent's hook."""
    name = _harness_name()

    if name is None:
        verdict = check(sys.stdin.read())
        if verdict is not None:
            decision, reason = verdict
            print(reason, file=sys.stderr)
            sys.exit(_EXIT_CODES[decision])
        return

    parts, reply, _ = _HARNESSES[name]
    text = parts[part](json.load(sys.stdin))
    reply(None if text is None else check(text))


def inject(text: str) -> None:
    """Print text for the model, from a shell or as an agent's prompt hook."""
    name = _harness_name()
    if name is None:
        print(text)
        return
    _HARNESSES[name][2](text, json.load(sys.stdin))


def _harness_name() -> str | None:
    """Parse the command line; return the harness name, or None for a shell."""
    parser = argparse.ArgumentParser(
        description=sys.modules["__main__"].__doc__
    )
    parser.add_argument(
        "--harness",
        choices=sorted(_HARNESSES),
        help="read this agent's hook payload on stdin, instead of the text",
    )
    name: str | None = parser.parse_args().harness
    return name


def _access_lines(kind: str, items: list[str]) -> str | None:
    """Return one `access` line per item, or None when there are none."""
    lines = [f"{kind} {' '.join(item.split())}" for item in items]
    return "\n".join(lines) if lines else None


# claude code: {"tool_name": "Bash", "tool_input": {"command": ...}}; codex
# sends the same shape, with edits as `apply_patch` and the patch in `command`

_CLAUDE_FILE_KEYS = ("file_path", "notebook_path", "path")
_CLAUDE_EDIT_TOOLS = ("Edit", "Write", "MultiEdit", "NotebookEdit")

_PATCH_FILE_RE = re.compile(
    r"^\*\*\* (?:Add File|Update File|Delete File|Move to): (.+)$",
    re.MULTILINE,
)


def _claude_codex_input(payload: Payload) -> dict[str, Any]:
    """Return the tool arguments of a Claude Code or Codex call."""
    tool_input: dict[str, Any] = payload.get("tool_input") or {}
    return tool_input


def _claude_codex_command(payload: Payload) -> str | None:
    """Return the shell command of a Claude Code or Codex call, or None."""
    if payload.get("tool_name") != "Bash":
        return None
    command: str = _claude_codex_input(payload).get("command") or ""
    return command


def _claude_codex_access(payload: Payload) -> str | None:
    """Return what a Claude Code or Codex call touches, or None."""
    tool_input = _claude_codex_input(payload)
    name = payload.get("tool_name")
    if name == "Bash":
        return _access_lines("run", [str(tool_input.get("command") or "")])
    if name == "apply_patch":
        patch: str = tool_input.get("command") or ""
        return _access_lines("write", _PATCH_FILE_RE.findall(patch))
    paths = [
        str(tool_input[key])
        for key in _CLAUDE_FILE_KEYS
        if isinstance(tool_input.get(key), str)
    ]
    kind = "write" if name in _CLAUDE_EDIT_TOOLS else "read"
    return _access_lines(kind, paths)


def _claude_codex_new_text(payload: Payload) -> str | None:
    """Return the text a Claude Code or Codex edit adds, or None."""
    tool_input = _claude_codex_input(payload)
    name = payload.get("tool_name")
    if name == "apply_patch":
        patch: str = tool_input.get("command") or ""
        return "\n".join(
            line[1:] for line in patch.splitlines() if line.startswith("+")
        )
    if name == "MultiEdit":
        edits: list[dict[str, Any]] = tool_input.get("edits") or []
        return "\n".join(str(edit.get("new_string") or "") for edit in edits)
    if name in ("Edit", "Write", "NotebookEdit"):
        text: str = (
            tool_input.get("new_string")
            or tool_input.get("content")
            or tool_input.get("new_source")
            or ""
        )
        return text
    return None


def _claude_codex_reply(verdict: Verdict) -> None:
    """Print a verdict in the format Claude Code and Codex share."""
    if verdict is None:
        return
    decision, reason = verdict
    output: dict[str, str]
    if decision == "warn":
        output = {"hookEventName": "PostToolUse", "additionalContext": reason}
    else:
        output = {
            "hookEventName": "PreToolUse",
            "permissionDecision": decision,
            "permissionDecisionReason": reason,
        }
    print(json.dumps({"hookSpecificOutput": output}))


def _claude_inject(text: str, payload: Payload) -> None:
    """Print text for Claude Code to add to the prompt."""
    print(text)


def _codex_inject(text: str, payload: Payload) -> None:
    """Print text for Codex to add to the prompt."""
    output = {"hookEventName": "UserPromptSubmit", "additionalContext": text}
    print(json.dumps({"hookSpecificOutput": output}))


# antigravity: {"toolCall": {"name": "run_command", "args": {...}}}; its file
# tools are not documented; the argument names below are the ones its binary
# contains, e.g. `write_to_file` takes `TargetFile` and `CodeContent`, and
# `multi_replace_file_content` takes a `ReplacementChunks` list

_GEMINI_PATH_KEYS = (
    "TargetFile",
    "AbsolutePath",
    "DirectoryPath",
    "SearchPath",
    "File",
    "Path",
)
_GEMINI_TEXT_KEYS = ("CodeContent", "ReplacementContent")
_GEMINI_EDIT_TOOLS = (
    "write_to_file",
    "replace_file_content",
    "multi_replace_file_content",
)


def _gemini_call(payload: Payload) -> tuple[str, dict[str, Any]]:
    """Return the tool name and arguments of an Antigravity call."""
    call: dict[str, Any] = payload.get("toolCall") or {}
    return str(call.get("name") or ""), call.get("args") or {}


def _gemini_command(payload: Payload) -> str | None:
    """Return the shell command of an Antigravity call, or None."""
    name, args = _gemini_call(payload)
    if name != "run_command":
        return None
    return str(args.get("CommandLine") or "")


def _gemini_access(payload: Payload) -> str | None:
    """Return what an Antigravity call touches, or None."""
    name, args = _gemini_call(payload)
    if name == "run_command":
        return _access_lines("run", [str(args.get("CommandLine") or "")])
    paths = [
        str(args[key])
        for key in _GEMINI_PATH_KEYS
        if isinstance(args.get(key), str)
    ]
    kind = "write" if name in _GEMINI_EDIT_TOOLS else "read"
    return _access_lines(kind, paths)


def _gemini_new_text(payload: Payload) -> str | None:
    """Return the text an Antigravity edit adds, or None."""
    _, args = _gemini_call(payload)
    if payload.get("error"):
        return None
    chunks: list[dict[str, Any]] = args.get("ReplacementChunks") or []
    texts = [
        str(source[key])
        for source in [args, *chunks]
        for key in _GEMINI_TEXT_KEYS
        if isinstance(source.get(key), str)
    ]
    return "\n".join(texts) if texts else None


def _gemini_reply(verdict: Verdict) -> None:
    """Print a verdict in the format the Antigravity CLI expects."""
    if verdict is None:
        print("{}")
        return
    decision, reason = verdict
    if decision == "warn":
        # a hook after an antigravity tool call can only replace the call's
        # result, which it never sees; for an edit the result is a confirmation
        result = "The edit was applied. " + reason
        print(json.dumps({"overwriteResult": result}))
    else:
        print(json.dumps({"decision": decision, "reason": reason}))


def _gemini_inject(text: str, payload: Payload) -> None:
    """Print text for Antigravity to add before a turn's first model call."""
    # the hook runs before every model call of a turn, not once per prompt
    if payload.get("invocationNum"):
        print("{}")
        return
    step = {"systemMessage": {"systemMessage": text}}
    print(json.dumps({"injectSteps": [step]}))


# each part picker returns the text to check, or None when the call has no
# such part
_CLAUDE_CODEX_PARTS: dict[Part, PartPicker] = {
    "call": lambda payload: json.dumps(_claude_codex_input(payload)),
    "command": _claude_codex_command,
    "new-text": _claude_codex_new_text,
    "access": _claude_codex_access,
}

_GEMINI_PARTS: dict[Part, PartPicker] = {
    "call": lambda payload: json.dumps(_gemini_call(payload)[1]),
    "command": _gemini_command,
    "new-text": _gemini_new_text,
    "access": _gemini_access,
}

# harness name -> (how to pick each part out of its payload, how to reply, how
# to inject text); codex sends the same payload as claude code and reads the
# same reply
_HARNESSES: dict[
    str,
    tuple[
        dict[Part, PartPicker],
        Callable[[Verdict], None],
        Callable[[str, Payload], None],
    ],
] = {
    "claude": (_CLAUDE_CODEX_PARTS, _claude_codex_reply, _claude_inject),
    "codex": (_CLAUDE_CODEX_PARTS, _claude_codex_reply, _codex_inject),
    "gemini": (_GEMINI_PARTS, _gemini_reply, _gemini_inject),
}
