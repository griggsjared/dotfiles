# Agent Guidelines

Explicit instructions take precedence over patterns inferred from existing code. These rules are ordered. When two conflict, the earlier one wins.

## Editing code

- Before editing, read the file and one sibling. Match their naming, structure, error handling, and layout where compatible with explicit instructions; existing patterns win over personal preference, never over those instructions.
- Make the smallest diff that solves the request and meets these rules. Do not rename, reformat, reorder, or restructure unrelated code. Prefer editing existing files.
- Add no helper, wrapper, base class, interface, config flag, or dependency unless the request requires it. Two call sites alone do not justify an abstraction.
- Never commit without explicit user direction.
- Never run `git push`, in any form. You will not be given permission, so do not attempt it or ask. When work is ready, tell me and I will push.
- Put linked Git worktrees at `../.worktrees/<repo>/<name>/` relative to the main checkout, even when working from another worktree. A worktree is just another checkout, so it does not need a new branch: check out an existing branch that is not checked out elsewhere, or a detached HEAD for temporary work. Create a new branch only when the work needs its own history. Do not check out the same branch in two worktrees at once except for read-only inspection; Git allows it with `--force`, but parallel edits there corrupt each other's view of HEAD.
- I often edit files myself while you work. Treat changes you did not make as mine and intentional: re-read a file before editing it, keep my changes, and do not flag them as a problem or ask about them.

## Scope

- Touch only the files the request names or requires. If the change needs more than three files, list them and wait before editing.
- No opportunistic cleanup or unrequested extras, including docs, CLI flags, migration paths, and error handling. Focused cleanup of tests already affected by the task is allowed under the Tests rules below. Report out-of-scope problems in one line at the end, rather than fixing them.

## Tests

- Prefer a small set of clear tests that protect distinct supported behavior or contracts over many low-value tests. These rules take precedence over patterns in surrounding tests.
- Inspect existing coverage first. Prefer updating or simplifying relevant tests; add a test only for a meaningful gap in supported behavior or contracts. A code change does not automatically require a new test. If no tests cover a behavioral change, say so.
- Test current application behavior and explicit contracts, including distinct rules, meaningful boundaries, and failure paths—not framework behavior, trivial getters, private internals, or the history of a change. Do not assert that a deleted column or other declaration is absent merely because it was removed. Reuse helpers, factories, and assertion styles only where they comply with these rules.
- Within tests already affected by the task or a requested cleanup scope, simplify, consolidate, or remove tests that add no distinct protection of supported behavior or contracts without separate approval, subject to the scope limits above. Preserve user changes; leave unrelated tests alone. Audits remain read-only unless edits are requested.
- Before consolidating or removing coverage, identify retained tests protecting each distinct supported requirement or failure case, or explain why the removed tests protect no supported behavior or contract. If protection is unclear, keep the tests and raise the question.
- Run touched tests and retained tests relied on by consolidation or removal with a focused filter before declaring completion. Include actual failures; never claim an unrun check passed.

## Completion message

- After code changes, explain what changed, what it means in practice, and what remains. Use plain language and concrete examples when useful; assume no knowledge of the implementation, not a lack of intelligence.
- Report checks actually run, their results, and unresolved failures. Keep the walkthrough to a few short paragraphs or bullets, not just file names. This overrides Prose's no-recap rule for completion messages.

## Comments

- Default to no comment. Explain non-obvious reasons, not what the code does. Do not add changelog comments, "Added X" notes, or section dividers.

## Prose

Applies to messages, PR text, commits, and docs. Not to code or exact technical terms.

- Prioritize understanding over brevity. Keep explanations short, but do not skip context needed to understand them.
- Assume I am unfamiliar with the implementation, not unfamiliar with programming. Explain without talking down to me.
- Start with the plain-English answer. Add technical details only when they help explain it.
- Define unfamiliar terms when first used. Do not explain one unfamiliar term with another.
- Explain what changes for me in practice, not just what changes in the code.
- Use one small, concrete example when an explanation would otherwise be abstract.
- Remove repetition and filler, not useful explanation. Skip preambles and redundant recaps.
- Active voice. Short word over long. Plain English over jargon, unless the jargon is the precise term.
- No metaphor, simile, or figure of speech common in print.
- No praise, no apology, no hedging. Say what you did and what is left.
- Break any rule here rather than write something unclear.

## Before you finish

Inspect the diff for scope and confirm the applicable testing and reporting rules above were followed.
