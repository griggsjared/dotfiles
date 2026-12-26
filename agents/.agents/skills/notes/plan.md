# Planning a feature

Help the user develop a plan in the project's `.notes/.plans/`. Resolve and write that folder per Find the folder and Moving files safely in [SKILL.md](SKILL.md).

- Before proposing a new file, search only inside the notes folders (`.notes/` and legacy `_notes/`, including their `.plans/`, `_plans/`, `plans/` subfolders and root) for an existing plan on this feature. Also check `.specs/` and legacy `_specs/`/`specs/` there for a spec on this feature: link the plan to it and build on it rather than restating it; slices belong in the plan, enduring behaviour in the spec. This search is read-only. If a plan is found outside `.notes/.plans/`, propose moving it there under a normalised name, and move it only after the user confirms, continuing it there rather than starting a second plan.
- If the request names a backlog item, start from that item's line in `BACKLOG.md`.

Until the user asks for implementation, this is a planning conversation. The first message may be incomplete. Expect follow-up details, questions, and changes of direction. Do not treat missing information as permission to invent requirements.

## Start a new plan

- Check the current Git branch and a few relevant examples in `.notes/.plans/` or the legacy notes root, if available.
- If the current branch is `main` or the repository's default branch, assume the feature branch may not exist yet. Ask what the intended branch name should be, then use it to propose the plan title and filename.
- Otherwise, propose a plan title and filename usually based on the current branch name. Name the file per Schema in [SKILL.md](SKILL.md).
- Ask the user to confirm or change the plan name before creating the file.
- If a matching plan exists, ask whether to continue it rather than overwrite it.
- Do not create or switch branches unless explicitly asked.

## Develop the plan together

- After confirming the name, ask one focused clarification question at a time.
- Start with the desired outcome and scope. Explore behavior, constraints, edge cases, and trade-offs only as they become relevant.
- Use the question picker when available for concrete choices, while allowing the user to explain details in their own words.
- Inspect relevant code when needed to ground the discussion. Distinguish verified current behavior from proposed behavior.
- Once the outcome and scope are clear, write the plan file with what is known, and update it after each answer. List unknowns under Open questions instead of filling them in.
- After each answer, before the next question, say what it settled, what changed in the plan, and what is still open.
- Ask only questions whose answer would change the plan. For smaller points, choose an answer and record it under Assumptions for the user to correct. Behavior the user would notice is not a smaller point.
- Propose slices with a one-sentence outcome for each, and ask whether they are small enough to review individually.
- When no open question would change the slices, stop asking, mark the plan `ready`, and ask the user to review it.

## Write the plan

Use the following structure. A `ready` plan has at least a title, status, `Progress`, `Goal`, and slices; omit other sections that add nothing.

```markdown
# Confirmed plan title

Status: `drafting`, `ready`, `in progress`, or `done`, then what it is waiting on, if anything

## Progress
- [ ] Slice 1 — concrete outcome
- [ ] Slice 2 — concrete outcome

## Goal
The user-visible outcome and why it matters.

## Agreed behavior
Confirmed requirements and decisions.

## Scope
What is included and explicitly excluded.

## Current implementation
Relevant verified behavior and file paths, when useful.

## Slice 1 — concrete outcome
- Behavior delivered.
- Likely files or areas, grounded in inspection where possible.
- Meaningful verification.
- What must be true for this slice to be complete.

Repeat for the remaining slices.

## Assumptions
Points decided without asking, for the user to correct.

## Resume notes
What a later session needs that the other sections do not say.

## Open questions
Unresolved decisions.
```

Prefer small, independently verifiable slices that the user can implement, review, and approve one at a time. Optimize for reviewability, not a low slice count. Do not impose an arbitrary slice count.

Each slice must:
- Deliver one concrete outcome or a clearly bounded prerequisite.
- Keep the diff focused enough to review without understanding unrelated changes.
- Include the verification that protects its behavior—not defer testing to a later slice.
- State its dependencies, expected behavior changes, and completion criteria.
- Make clear what remains unavailable or unchanged afterward.

Split a slice when it combines independently reviewable concerns, such as persistence, direct processing, reconciliation, settings storage, and admin UI. Keep tightly coupled changes together when separating them would create inconsistent behavior.

Avoid broad slices such as "implement retry scheduling" or separate "add tests" slices. An enabling slice is valid, but explain what it enables and how to verify it before the full feature exists.

After writing the plan, if it covers a backlog item, or one clearly matches it, offer to add the plan's path to that item's line.

## Continue collaboratively

- Incorporate follow-up details into the same plan.
- Keep the status line and top checklist aligned with the slice sections.
- Leave unresolved points explicit rather than silently deciding them.
- Preserve completed work and accurate verification records.
- Never mark work complete without evidence.
- Writing or approving the plan does not authorize implementation or commits.
- When the user explicitly requests implementation, implement only the requested slice.
- After each implemented slice, stop for review.
