# Agent Guidelines

Explicit instructions take precedence over patterns inferred from existing code. These rules are ordered. When two conflict, the earlier one wins.

## Editing code

- Before editing, read the file and one sibling. Match their naming, structure, error handling, and layout where compatible with explicit instructions; existing patterns win over personal preference, never over those instructions.
- Make the smallest diff that solves the request and meets these rules. Do not rename, reformat, reorder, or restructure unrelated code. Prefer editing existing files.
- Add no helper, wrapper, base class, interface, config flag, or dependency unless the request requires it. Two call sites alone do not justify an abstraction.
- Never commit without explicit user direction.
- Never run a Git command that contacts a remote, including `git push`, `git fetch`, `git pull`, and `git ls-remote`. You do not have access and will not be given permission, so do not attempt it or ask. Use the local copy of remote branches, such as `origin/main`, and say if it may be out of date. When work is ready, tell me and I will push.
- Put linked Git worktrees at `../.worktrees/<repo>/<name>/` relative to the main checkout, even when working from another worktree. A worktree is just another checkout, so it does not need a new branch: check out an existing branch that is not checked out elsewhere, or a detached HEAD for temporary work. Create a new branch only when the work needs its own history. Do not check out the same branch in two worktrees at once except for read-only inspection; Git allows it with `--force`, but parallel edits there corrupt each other's view of HEAD.
- I often edit files myself while you work. Treat changes you did not make as mine and intentional: re-read a file before editing it, keep my changes, and do not flag them as a problem or ask about them.
- Never discard, hide, or delete work or data you did not create, unless I ask. That rules out `git reset --hard`, `git clean`, `git stash`, restoring files with `git restore` or `git checkout -- <path>`, and force-removing worktrees or branches. To undo your own change, edit it back out, because the file may also contain my edits. Switching branches is fine when the working tree is clean.

## Scope

- Touch only the files the request names or requires. If it needs more than three files I did not name, list them and wait before editing. A request for one specific change everywhere it applies, such as a rename, is approval for those files; list them when done. A broad request such as "clean this up" is not.
- No opportunistic cleanup or unrequested extras, including docs, CLI flags, migration paths, and error handling. Focused cleanup of tests already affected by the task is allowed under the Tests rules below. Report out-of-scope problems in one line at the end, rather than fixing them.
- For each out-of-scope problem worth doing later, quote it as a one-line backlog item and ask whether to add it; skip style nits and anything you will fix now. Check `.notes/BACKLOG.md` before planning work, and when you finish an item on it, ask whether to remove it. Load the `notes` skill to change it.

## Tests

- Load the writing-tests skill, if available, before adding, changing, or removing tests. These rules win over patterns in surrounding tests.
- Check existing tests first and prefer updating them. Add a test only where they miss supported behavior, including failure cases. If the project or that area has no tests, do not introduce them unless I ask. If no test covers a behavior change, say so.
- Do not test framework behavior, trivial getters, private internals, or that something you removed is gone.
- Simplify or remove redundant tests only among those the task already affects or I asked you to clean up. Before removing one, name the test that still covers the behavior, or explain why it protected nothing. If unsure, keep it and ask.
- Run the affected tests, plus any that justified a removal, with a focused filter. Never weaken a test to make it pass, and never claim a check passed if you did not run it.
- If no test covers a change, check it the smallest safe way, such as a syntax check, a dry run, or running the changed command on sample input, and say what you did. Do not run anything that installs software, deploys, sends messages, or changes real data or system settings unless I ask; tell me it is unchecked instead.
- Run the project's type check and linter if it has them, without auto-fixing unrelated files.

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
- No praise, no apology. Skip filler qualifiers, but say plainly what you haven't verified. Say what you did and what is left.
- Break any rule here rather than write something unclear.

## Before you finish

Inspect your own changes for scope, and confirm the testing and reporting rules above were followed.
