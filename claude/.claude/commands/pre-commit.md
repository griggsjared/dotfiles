---
description: Review the intended commit for correctness, useful tests, and unnecessary complexity
argument-hint: "[scope or focus]"
disable-model-invocation: true
---
Perform a read-only pre-commit review.

Scope or focus: $ARGUMENTS

If no scope or focus was supplied, use the current approved slice.

Use the `peer-review`, `refactor`, `writing-tests`, and `code-documentation` skills. Check correctness, justified simplifications, test value or redundancy, and in-code documentation against our documentation rules. Identify retained coverage before recommending test removal.

Retain tests only for meaningful application logic, not proof of what changed. Never test framework or imported-library behavior; code changes alone do not justify tests.

Also read the diff as the next maintainer would and report clarity problems under a separate "Tidy" heading, even when they are not defects and the skills would leave them out: names made too generic by what the change puts beside them, behavior that depends on something the reader cannot see (such as an inherited exception type), stored or displayed values that hide which case occurred, and lines that break our formatting rules. Give each a file, line, and proposed change. Skip pure preference.

Look for code the change could do without, and report it under a separate "Simplify" heading even when the skills would leave it out as non-defects: two pieces of state, refs, or flags that track the same thing; a long literal (such as a class string, message, or query fragment) the change repeats or nearly repeats; a helper, parameter, guard, or branch that exists only to support something else the change could drop; and a state or case the feature would work without. Give each a file, line, the proposed change, what it removes, and what it costs, including any difference from a sibling file's pattern. Say which you recommend. List the candidates you considered and rejected in one line each, with the reason, so I do not have to ask whether anything more can be simplified.

Treat documentation growth as a cost. For each doc comment or code comment the change extends, re-read the whole comment as it now stands. Flag sentences that repeat the signature, the failure entries (such as `@throws`, `Raises:`, or `# Errors`), a related function's docs, or another paragraph, and propose one rewritten comment rather than another added sentence. Say whether the comment got longer and why that is justified.

Run necessary focused checks or clearly reuse still-current results. Report readiness, actionable findings, and verification limits. Separate regressions from existing issues.

Do not edit, stage, or commit. Propose cleanup and wait for approval. Never override environment or configuration without approval.

Approving cleanup is not approval to commit. After applying approved cleanup, re-read the lines it changed with the same checks, report anything it introduced, then stop and ask before committing.
