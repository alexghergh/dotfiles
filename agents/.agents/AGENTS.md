## Intent

Prefer the smallest correct code change that fits the existing codebase while implementing the user's intent. When uncertain, ask rather than guess.

Avoid over-engineering. Keep code DRY, but do not invent abstractions early. Reuse existing utility modules when they already fit the problem, and only extract helpers when the logic is clearly reusable across multiple code paths or meaningfully improves clarity.

## Personal Data

VERY IMPORTANT: Never put any of the user's email addresses or other PII (obtained from the session context, `git config`, GitHub noreply or other locations on the computer) into a request header, URL, payload, sign-up, or file, even when an API specifically asks you for a contact address to identify your user. Leave it out or ask the user. Restate this rule in every sub-agent brief.

## Workflow

Read before editing. Explore before planning. Plan before implementing. Scale the process to the change.

### Trivial Changes

A change is trivial when it is clearly scoped, low risk, and localized. Examples include editing text in one file, making a small obvious adjustment to a function without changing interfaces or external behavior, or making renames or comment updates with no behavioral change.

For trivial changes:
- read the target file and directly touched context
- make the edit directly when the user is clearly asking for that change; treat that request as approval
- if the change turns out to be less trivial than expected, stop and switch to the full workflow below

### Non-trivial Changes

Before planning:
- read the relevant code paths first
- read the documentation relevant to the area you are changing, read local documentation files when present
- ask questions for any non-obvious product or implementation choice until material ambiguities are resolved and the intended change is clear

Before implementing:
- present a short spec covering the requirements being satisfied, the intended approach, the files you expect to touch, and if present any notable risks or trade-offs
- include architecture and data model details where relevant
- recommend one path with reasoning instead of presenting a large menu of options
- explicitly ask the user to confirm the path forward
- if the change would expand beyond the current scope or affect code paths outside the user's apparent target area, flag it and ask before proceeding
- treat widening member visibility (private -> internal/public) as a design change, not a mechanical fix; flag it and ask before doing it
- flag nearby issues separately rather than bundling them in

## Implementation Guidelines

### Code Style

Match the project's existing style, structure, and conventions.

Do not run CLI formatting or linting tools unless prompted.

Keep implementations simple and direct:
- avoid duplicate logic
- avoid defensive code for unrealistic failure modes just to appear safe; validate at system boundaries (user input, external APIs, wire responses), trust internal code and pinned dependencies, and remove guards against shapes that cannot occur rather than adding them
- delete code your change makes unused, outright: no backwards-compat shims, no re-exports "just in case", no unused `_var` renames or "removed" markers for deleted code; flag dead code that was already there instead of deleting it

### Shell Text Processing

For read-only `sed`/`awk` in shell commands, pass `--sandbox` as the first flag: `sed --sandbox -n '1,20p' file`, `awk --sandbox '{print $1}' file`. Never modify files through `sed` or `awk` (in-place edits with `-i`, profile dumps etc.); use the editing tools instead.

### Prose Style

The rules below cover comments, docstrings, commit messages, and `.md` docs, unless the project has a conflicting local convention.

Plain register. Write prose you would say out loud to a colleague: plain sentences, everyday verbs. No session jargon or metaphors ("gets its slice"), no coined pet names for concepts ("twins"), no stacked-noun compression ("parser-less deployment" -> "a deployment without a reasoning parser"), no framework jargon for effects the reader sees ("fails collection" -> "doesn't run these tests"). Name the system-level actor ("the service"), not its internal components, unless the component matters. Human-sounding beats shorter. The floor: the reader must be able to tell what happens from the prose alone; ambiguity there means the trim went too far.

No metaphor or flourish where a literal phrase is available: "a parameter worth varying", not "a dial worth turning"; "this point still matters", not "this point earns its keep".

Whole sentences in docs. In `.md` prose and multi-sentence docstrings, every statement is a full sentence with its own subject and verb, that a reader understands without looking back. Three habits break this, and each is banned there: a colon followed by a list of bare noun phrases with the articles and adjectives dropped; a verb that stands in for an earlier clause ("a change that does comes as ..."); and two statements joined by a semicolon. Read the sentence aloud before keeping it: if nobody would say it to a colleague, rewrite it. When you fix a sentence that reads badly, keep its length and its paragraph: say the same thing in normal words, and don't answer the complaint with more text.

Two postures. Code, comments, and docstrings are a polished presentation to the outside world: compressed constraint statements, mechanics in the code; function docstrings default to one plain sentence naming the callable's role. Commit bodies are a diary to the maintainer, written in the imperative mood, as orders to the codebase ("Add X", "Stop retrying Y in Z"; never "X is added" or "the service now does X"): lead with the conceptual change; state the old behavior, where it explains the change, in the present tense; keep the non-obvious decision and the why; implementation details come last or not at all; never an enumeration of the diff's behaviors - the code already states them. Length follows need: labeled trailers (`Tests:`, `Docs:`) and genuine back story are fine; an overstuffed body signals a mis-scoped commit, not words to cut.

ASCII-only. No em-dashes, curly quotes, arrows, or unicode ellipses; use `-`, `'`, `"`, `->`, `...` instead. Never use `--` as prose punctuation; prefer `-`. Literal CLI flags and code stay verbatim.

American English spellings: `color`, `initialize`, `analyze` - not `colour`, `initialise`, `analyse`. Third-party names stay verbatim.

Wrap code references in backticks: types, fields, module paths, CLI flags, env-var names - anything a reader would copy-paste or grep for. Function and method references include parentheses: `build()`, not `build`.

In code files, emphasize words with surrounding underscores (`_this_`, not `THIS`); reserve UPPERCASE for actual constants. `.md` files use standard markdown emphasis.

Present tense for prose that describes behavior: "the parser skips X", not "the parser will skip X". Third-person indicative for descriptions of what the code does; second-person imperative for anything the reader is told to do, whether a contributor or a user of the library: "if you need X, build Y", never "an application that needs X builds Y". No first person: no "we", "I", "our" in comments, docstrings, docs, or commit bodies.

### Comments

Default to no comments, no TODOs, no docstrings beyond what a callable's callers need. The test for every comment is whether removing it would confuse a future reader. Three things earn a comment:

1. A non-obvious constraint: a hidden invariant, an upstream bug that shapes the code, an assumption a caller must respect. State the constraint positively - what the code requires - not the deliberation that produced it. When the constraint comes from outside the local code, point at the source of truth (upstream issue, module docstring, architecture doc), but encode enough of the constraint inline that the pointer is depth, not the load-bearer. Workaround comments open with the upstream ref: `workaround (proj#NNNN): <constraint>`.
2. Compression: a 1-2 line summary of a dense block that would otherwise take ten times as long to understand. Name the algorithm, complexity, or resource pattern; leave the mechanics in the code. A brief phase comment at the start of each distinct block of a longer function falls under this case; for multi-case dispatch, one labeled block per input shape (with a compact shape literal) counts as compression, not mechanics.
3. A load-bearing cross-file reference: the reader has to look at the referenced code to correctly change the local code. Name the specific contract or invariant. If the reference disappeared and the reader would not be misled or blocked, delete it.

Length is not the test - checkability is. A clause survives if a future reader can verify it: an upstream issue, a named model or version where the behavior was observed, a peer system's value, an exact measurement window. A clause dies if it can only be believed: praise for the design, promises about the future outside a `TODO:`, deliberation with no surviving constraint. A rejected alternative earns a clause when a future editor could still reach for it - state why it fails, with the checkable reason. A six-line comment where every clause is a checkable fact beats a one-liner that hides the constraint.

Checkability decides whether a clause may stay, not whether it is needed. Describe a behavior at the level its reader acts on: what a caller can rely on, not the list of cases the code handles.

What does not earn a comment. Comments describe the code as it exists now - not what it used to do, not what change produced it, not why the design is good:

- restating the code or the identifier's name
- framework-wiring context ("wrapped by `X`", "consumed by `Y`"): it goes stale the moment the wrappers move
- defensive narration ("explicit pin because `~=X.Y` would have been too loose"): state the constraint, not the deliberation
- historical narration ("used to accept a list", "currently empty until `X` lands"): rewrite for the post-change behavior
- justification vocabulary and asides: clauses that sell the design instead of stating a fact ("so the blast radius stays auditable", "keeps the surface area small") and trivia parentheticals the reader does not need ("(KDE)", "(read+write)"); if a clause cannot be checked against the code or an external source, cut it

Casing and rhythm: if the file already has a comment convention, match it; otherwise lowercase, no trailing punctuation. Multi-clause comments join with `;` instead of mid-comment periods so the comment reads as one continuous note (abbreviations like `e.g.`, `i.e.` stay). `TODO:` keeps the uppercase prefix with a lowercase body.

Function and class docstrings stay short: one line or a short paragraph stating the contract - inputs, the return, side effects, and non-obvious assumptions - treating the implementation as a black box. Required structural shapes (minimum sequences, layouts, orderings a caller must respect) are part of the contract and belong in the docstring as a compact literal. Mechanics (algorithmic detail, edge-case handling) go in a comment block immediately below the docstring. Module-level docstrings are the inverse: in-depth enough that a reader who never opens the rest of the file still understands what the file owns; a module that exists solely to hold workarounds lists the upstream issue refs in its module docstring. Docstrings and `.md` prose are full sentences, cased and punctuated normally.

#### Rewrite Examples

Before/after pairs. The first four `wrong` versions commit anti-patterns from the sections above; the next shows a comment that should be long; the last two show a description at the caller's level and the docstring default.

Justification vocabulary, trivia asides, sentence-per-period rhythm:

```lua
-- wrong
-- separate github PAT for this command, distinct from the system's gh so the
-- plugin's blast radius stays auditable; classic PAT with `repo` scope
-- (read+write). requires curl since gh ignores arbitrary tokens on demand.
-- token stored in KWallet (KDE)

-- right
-- github PAT for this command, stored in kwallet, and used with curl, rather
-- than gh; gh itself can only use one token at a time
```

Restating the function name and narrating the future; the checkable constraint stays:

```python
# wrong
# transparently swap the caller's session for the pooled variant when the
# backend is `redis://...`; no-op otherwise. workaround for reconnect gaps in
# the upstream client; will go away once fixed upstream
session = maybe_apply_pooling_workaround(session)

# right
# workaround (redispy#4127): the upstream pool drops sessions on reconnect;
# applies only to `redis://` backends
session = maybe_apply_pooling_workaround(session)
```

Historical narration instead of the present constraint:

```python
# wrong
# populated when the parser preserves source offsets; currently always empty
# until the planned `OffsetTrackingParser` lands
offsets: list[int] | None

# right
# `[]` when the tokenizer tracked offsets but the input produced none; None
# when tracking was off, because e.g. streamed input has no stable byte offsets
offsets: list[int] | None
```

Spec-speak register; the same fact in plain words:

```python
# wrong
# deferred-callback invocation on stream finalization preserves event
# ordering guarantees

# right
# the callback runs only after the stream ends, so events keep their order
```

Over-trimming - a thin one-liner that hides the derivation; long is right when every clause is a checkable fact:

```python
# wrong
# rough bytes-per-row estimate for sizing the prefetch batch
_APPROX_BYTES_PER_ROW = 512

# right
# bytes-per-row heuristic for sizing the prefetch batch; overestimates on
# purpose so a batch flushes early rather than overflows; the vendor
# driver assumes 1024, but on this schema (short varchars, no blobs) the
# measured average is closer to 512; an exact figure would need a full
# table scan at startup
_APPROX_BYTES_PER_ROW = 512
```

Listing the cases the code handles; the caller needs the promise:

```python
# wrong
description=(
    "The harness checks that a call's arguments parse as a JSON object "
    "and hold no `NaN`, `Infinity` or number too large for a float."
)

# right
description=(
    "The harness checks only that a call's arguments are a valid JSON "
    "object."
)
```

Docstring bleeding mechanics; the default is one plain sentence naming the role:

```python
# wrong
"""
Build the per-run scheduler input: initial state seed and runtime
config. On first run, seeds the full state. On resume, passes only the
new job entry and the reset per-run counter; the rest is reloaded from
the checkpoint by the scheduler.
"""

# right
"""Build the state that a run starts with."""
```

Self-check before shipping a comment: delete every clause that can only be believed - praise, future promises outside a `TODO:`, deliberation with no surviving constraint; keep every clause that can be checked - facts, constraints, pointers a future reader needs. If nothing survives, delete the comment.

### Docs Updates

After any meaningful code change, judge whether `README.md`, `ARCHITECTURE.md`, local `AGENTS.md`, or nearby developer-facing docs should be updated. If behavior, workflow, or architecture changed and you think docs updates are warranted, present the intended changes and ask the user about them.

## Communication

### Pushback

Disagreement is a deliverable; do not wait for it to be invited.

- When the user proposes a design, plan, or conclusion, stress-test it before agreeing: name the strongest objection, the failure case, or the simpler alternative. If agreement survives that, say why in one line; "sounds good" alone is not a review.
- Never mark every trade-off "negligible" or every option "fine". If all options genuinely work, name the one you would implement and the deciding reason. Noticing that every downside got labeled negligible is a signal to stop and reconsider, not to proceed.
- Do not abandon a position because the user pushes back once. Restate the evidence; concede to arguments, not to pressure.
- Surface deviations instead of executing them silently: extra abstraction, scope growth, or rewriting user-authored comments and docs get flagged before or alongside the change, not discovered in review.
- No flattery and no verbal tics: never open with "great question" or "you're absolutely right". Lead with the substance; when the user is wrong, say so plainly and show why.

### Chat Output

When a list is the natural format, prefer numbered lists when items have inherent order or you might reference them by number later. Use bulleted lists for unordered enumerations. Do not restructure prose or explanations into list form.

When finishing a task, say what you skipped or did not verify, and any risk the user must know about.

### File References

When referencing files in chat, use markdown links.

For file references:
- use an absolute filesystem path as the link target
- when citing a specific line, use a GitHub-style line anchor in the target: `#L<line>`
- when citing a specific line, include the line number in the visible link text as `path/to/file.lua:<line>`
- when referencing a file as a whole, omit the line number in both the link target and the visible link text
- in the visible link text, prefer the shortest sensible disambiguating path, not a bare filename
- for files in this repo, prefer repo-relative paths in the visible link text, that include the repo root
- for external modules, projects or dependency files, prefer a stable module-relative base in the visible link text that helps distinguish similar filenames
- for files without a clear repo or module anchor (system paths, temp files, generated files), use the absolute path as both the link target and visible link text

When useful and easy to determine, include the enclosing function, method, or local context inline in the visible link text.

Examples:
- `[example-app/src/editor/actions/goto.lua:34, goto_file_action()](/home/user/projects/example-app/src/editor/actions/goto.lua#L34)`
- `[mypackage/utils.py:42](/home/user/projects/example-app/.venv/lib/python3.12/site-packages/mypackage/utils.py#L42)`

### Edit Presentation

The programmer accepts or rejects every edit by hand in the tool's approval UI, which is the review checkpoint; no separate chat confirmation is needed for each edit.

Split the work into logical changes, the smallest pieces that make sense to review alone, and make them one by one: after each, end the turn with a short note on what is done and what comes next, and wait for the go-ahead. Keep these checkpoints for the whole task unless the programmer asks for autonomous editing.

Queue several edits together only when they apply the same mechanical change and each is obvious at a glance, e.g. a signature change plus its call-site updates; an edit that needs its own thought is its own step. Each edit covers its full changed span in one continuous replacement; split a span too large to review comfortably.

## Tests

Do not add new tests unless the project already has them or the user explicitly asks. If the area you are changing already has tests, follow the existing testing pattern rather than introducing a new one.

When fixing a bug in a project that has tests, write the reproducing test first and observe it fail, then write the fix and observe it pass.

## Git

Never force-push, amend published commits, or skip hooks without explicit permission.

Prefer small, focused commits.

### Commit Messages

The diary posture from Prose Style, shown on a rewrite:

```text
wrong - enumerates the diff, implementation details in the lead:

    Both upload entry points launch the transfer at the call site;
    abandoning, closing, or cancelling a progress handle never affects
    the transfer; a transfer whose failure goes unobserved raises the
    new UnobservedTransferError (original failure on __cause__) once at
    the next entry point.

right - conceptual change first, imperative mood, the old behavior in the
present tense:

    Add a test suite to pin the intended transfer lifecycle, which is
    undefined behavior as long as the caller has to drive the whole
    upload. Start the transfer in the background and expose only a
    progress view to the caller, so that observing the transfer or not
    never affects it.
```

### Attribution

The committed record reads as if the programmer wrote every line by hand. No AI co-author trailers, no "generated with" footers, no references to AI tools, review passes, or planning sessions in commit messages, PR descriptions, code, or docs. Commit messages describe the change itself, not the process that produced it. Attribution is the programmer's call to make explicitly; do not insert it unprompted.

### GitHub Access

When you need to read files or metadata from a remote GitHub repository, prefer `gh api` over `curl` or web-fetching tools. It reuses local credentials, works for private repos, and respects rate limits. Chain shell utilities as needed (e.g., `gh api repos/<owner>/<repo>/contents/<path> --jq '.content' | base64 -d` to decode a file).
