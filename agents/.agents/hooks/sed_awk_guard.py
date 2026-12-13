#!/usr/bin/env python3
"""Ask before a shell command runs sed or awk in a form that is not read-only.

sed and awk can run commands, read files and write files from their script, so
an allow rule for `sed --sandbox` or `awk --sandbox` is safe only if the whole
call really is that harmless form. The guard looks at every simple command in
the shell command whose program is sed, awk or gawk, and asks unless each one
has a harmless shape:

- every flag is in a read-only list, so there is no in-place edit and no gawk
  profile or dump output;
- the `--sandbox` flag is present, so the script itself can run, read and write
  nothing: GNU sed rejects its e, r and w commands when parsing, and GNU gawk
  stops at system(), redirections and getline;
- the command has no input or output redirection;
- no word carries a shell expansion outside single quotes (`$var`, `$(...)` or
  backticks, double-quoted ones included), because the guard cannot know what it
  expands to.

A sed line print such as `sed -n '5,10p' file` is harmless without `--sandbox`
and passes too. `--help` and `--version`, given as real options, make the
program print and exit without touching files.

The parser removes quotes from words, so a program name split by quotes, such as
`s''ed`, is still recognized.
"""

import re
from dataclasses import dataclass, field

import harness_adapter

_PROGRAMS = ("sed", "awk", "gawk")
_WORD_RE = re.compile(r"\b(sed|awk|gawk)\b")

# programs that run another command; an allow rule sees through them, so the
# guard has to as well
_WRAPPERS = {
    "timeout",
    "time",
    "nice",
    "nohup",
    "stdbuf",
    "env",
    "command",
    "xargs",
}

# cluster: short flags without a value, combinable (e.g. -nEz); arg: short
# flags that take a value, attached or as the next word; long: option name ->
# whether it takes a separate value word
_SED_CLUSTER = set("nErszu")
_SED_ARG = set("efl")
_SED_LONG = {
    "--sandbox": False,
    "--posix": False,
    "--quiet": False,
    "--silent": False,
    "--regexp-extended": False,
    "--separate": False,
    "--null-data": False,
    "--unbuffered": False,
    "--debug": False,
    "--help": False,
    "--version": False,
    "--expression": True,
    "--file": True,
    "--line-length": True,
}

_AWK_CLUSTER = set("bnMOrS")
_AWK_ARG = set("Fvfe")
_AWK_LONG = {
    "--sandbox": False,
    "--csv": False,
    "--posix": False,
    "--traditional": False,
    "--lint": False,
    "--characters-as-bytes": False,
    "--non-decimal-data": False,
    "--bignum": False,
    "--optimize": False,
    "--re-interval": False,
    "--help": False,
    "--version": False,
    "--field-separator": True,
    "--assign": True,
    "--file": True,
    "--source": True,
}

_ASSIGN_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*=")
_WRAPPER_ARG_RE = re.compile(r"^[0-9]+[smhd]?$")

# a sed script that is one line address (a number or $) or range plus the p
# command; it only prints, with or without --sandbox
_PRINT_RE = re.compile(r"^(\d+|\$)(,(\d+|\$))?p$")

# shell operators, longest first; redirections mark the command, separators
# end it
_OPS = [
    "&>>",
    "<<<",
    ">>",
    "<<",
    "&>",
    ">&",
    "<&",
    ">|",
    "||",
    "&&",
    "|&",
    ";",
    "|",
    "&",
    "<",
    ">",
    "(",
    ")",
]
_REDIRECTS = {"&>>", "<<<", ">>", "<<", "&>", ">&", "<&", ">|", "<", ">"}


@dataclass
class _Word:
    """One shell word with its quotes removed."""

    text: str
    # a `$` or backtick outside single quotes
    has_expansion: bool


@dataclass
class _SimpleCommand:
    """One command between shell separators such as `|`, `;` and `&&`."""

    words: list[_Word] = field(default_factory=list)
    redirect: bool = False


def check(command: str) -> harness_adapter.Verdict:
    """Ask when the command runs sed or awk in a form that is not read-only."""
    try:
        commands = _lex(command)
    except ValueError:
        if _WORD_RE.search(command):
            return (
                "ask",
                "the command mentions sed/awk but could not be parsed",
            )
        return None
    for simple in commands:
        reason = _check_simple_command(simple)
        if reason:
            return ("ask", reason)
    return None


def _check_simple_command(command: _SimpleCommand) -> str | None:
    """Return why a simple command needs the user's approval, or None."""
    words = command.words
    if not any(_base_name(word.text) in _PROGRAMS for word in words):
        return None

    any_expansion = any(word.has_expansion for word in words)
    idx, program = _resolve_program(words)

    if program not in _PROGRAMS:
        # sed or awk is mentioned, but the program could not be worked out,
        # e.g. an expansion sits where the program name would be
        if any_expansion or command.redirect:
            return "the sed/awk call could not be resolved to a read-only form"
        return None

    if command.redirect:
        return f"{program}: redirection is not allowed in a read-only call"
    if any_expansion:
        return (
            f"{program}: a variable or command substitution is not allowed in "
            "a read-only call"
        )

    args = [word.text for word in words[idx + 1 :]]
    reason, saw_sandbox, saw_help_or_version = _check_flags(program, args)
    if reason:
        return reason
    if saw_help_or_version:
        return None
    if not saw_sandbox and not _is_line_print(command):
        return f"{program}: a read-only sed/awk call must pass --sandbox"
    return None


def _lex(command: str) -> list[_SimpleCommand]:
    """Split a shell command into simple commands, keeping track of quoting.

    Raises `ValueError` on an unbalanced quote.
    """
    commands: list[_SimpleCommand] = []
    current = _SimpleCommand()
    buf: list[str] = []
    buf_exp = False
    started = False

    def end_word() -> None:
        nonlocal buf, buf_exp, started
        if started:
            current.words.append(_Word("".join(buf), buf_exp))
            buf, buf_exp, started = [], False, False

    def end_command() -> None:
        nonlocal current
        end_word()
        if current.words or current.redirect:
            commands.append(current)
        current = _SimpleCommand()

    i, n = 0, len(command)
    while i < n:
        ch = command[i]
        if ch == "'":
            j = command.index("'", i + 1)  # ValueError if unbalanced
            buf.append(command[i + 1 : j])
            started = True
            i = j + 1
        elif ch == '"':
            j = i + 1
            while j < n and command[j] != '"':
                if command[j] == "\\" and j + 1 < n:
                    # backslash-newline continues the line
                    if command[j + 1] != "\n":
                        buf.append(command[j + 1])
                    j += 2
                    continue
                if command[j] in "$`":
                    buf_exp = True
                buf.append(command[j])
                j += 1
            if j >= n:
                raise ValueError("unbalanced double quote")
            started = True
            i = j + 1
        elif ch == "\\":
            if i + 1 < n and command[i + 1] == "\n":
                i += 2
            elif i + 1 < n:
                buf.append(command[i + 1])
                started = True
                i += 2
            else:
                i += 1
        elif ch in "$`":
            buf_exp = True
            buf.append(ch)
            started = True
            i += 1
        elif ch == "\n":
            end_command()
            i += 1
        elif ch.isspace():
            end_word()
            i += 1
        elif ch in ";|&<>()":
            end_word()
            op = next((c for c in _OPS if command.startswith(c, i)), ch)
            if op in _REDIRECTS:
                current.redirect = True
            else:
                end_command()
            i += len(op)
        else:
            buf.append(ch)
            started = True
            i += 1
    end_command()
    return commands


def _base_name(path: str) -> str:
    """Return the last part of a program path."""
    return path.rsplit("/", 1)[-1]


def _resolve_program(words: list[_Word]) -> tuple[int, str]:
    """Return the program's index and name, past assignments and wrappers."""
    idx = 0
    while idx < len(words):
        text = words[idx].text
        if _ASSIGN_RE.match(text):
            idx += 1
            continue
        if _base_name(text) in _WRAPPERS:
            idx += 1
            while idx < len(words):
                arg = words[idx].text
                if (
                    arg.startswith("-")
                    or _WRAPPER_ARG_RE.match(arg)
                    or _ASSIGN_RE.match(arg)
                ):
                    idx += 1
                    continue
                break
            continue
        break
    if idx >= len(words):
        return idx, ""
    return idx, _base_name(words[idx].text)


def _check_flags(
    program: str, args: list[str]
) -> tuple[str | None, bool, bool]:
    """Return `(reason or None, saw_sandbox, saw_help_or_version)` for the args.

    `--help` and `--version` count only as real options: before a `--` and not
    taken as the value of a flag. Anywhere else they are a file name or part of
    a script, and must not excuse the other checks.
    """
    cluster, arg_flags, longs = (
        (_SED_CLUSTER, _SED_ARG, _SED_LONG)
        if program == "sed"
        else (_AWK_CLUSTER, _AWK_ARG, _AWK_LONG)
    )
    saw_sandbox = False
    saw_help_or_version = False
    j = 0
    seen_ddash = False
    while j < len(args):
        tok = args[j]
        if seen_ddash or not tok.startswith("-") or tok == "-":
            j += 1
            continue
        if tok == "--":
            seen_ddash = True
            j += 1
            continue
        if tok.startswith("--"):
            name = tok.split("=", 1)[0]
            if name == "--sandbox":
                saw_sandbox = True
            if name in ("--help", "--version"):
                saw_help_or_version = True
            if name not in longs:
                reason = f"{program}: flag {name} is not in the read-only list"
                return reason, saw_sandbox, saw_help_or_version
            if longs[name] and "=" not in tok:
                j += 1
        else:
            body = tok[1:]
            for k, ch in enumerate(body):
                if ch in cluster:
                    continue
                if ch in arg_flags:
                    if k == len(body) - 1:
                        j += 1
                    break
                reason = f"{program}: flag -{ch} is not in the read-only list"
                return reason, saw_sandbox, saw_help_or_version
        j += 1
    return None, saw_sandbox, saw_help_or_version


def _is_line_print(command: _SimpleCommand) -> bool:
    """Return whether the command is a sed line print (`-n '<lines>p'`)."""
    # the script has to be the first positional word, so it can be inspected
    # here; -e, -f and the like put it elsewhere
    words = command.words
    if command.redirect or any(word.has_expansion for word in words):
        return False
    idx, program = _resolve_program(words)
    if program != "sed":
        return False
    quiet = False
    positionals = []
    seen_ddash = False
    for tok in (word.text for word in words[idx + 1 :]):
        if seen_ddash or not tok.startswith("-") or tok == "-":
            positionals.append(tok)
        elif tok == "--":
            seen_ddash = True
        elif tok.startswith("--"):
            name = tok.split("=", 1)[0]
            if name in ("--quiet", "--silent"):
                quiet = True
            elif (
                name in ("--expression", "--file", "--source", "--line-length")
                or name not in _SED_LONG
            ):
                return False
        else:
            for ch in tok[1:]:
                if ch == "n":
                    quiet = True
                elif ch in _SED_ARG or ch not in _SED_CLUSTER:
                    return False
    return quiet and bool(positionals) and bool(_PRINT_RE.match(positionals[0]))


harness_adapter.run(check, part="command")
