# Planning a feature

Keep plans in the project's `.notes/.plans/` in one consistent shape. This file covers what a plan looks like; the user sets the pace. Resolve and write that folder per Find the folder and Moving files safely in [SKILL.md](SKILL.md).

- Before proposing a new file, search only inside the notes folders (`.notes/` and legacy `_notes/`, including their `.plans/`, `_plans/`, `plans/` subfolders and root) for an existing plan on this feature. Also check `.specs/` and legacy `_specs/`/`specs/` there for a spec on this feature: link the plan to it and build on it rather than restating it; slices belong in the plan, enduring behaviour in the spec. This search is read-only. If a plan is found outside `.notes/.plans/`, propose moving it there under a normalised name, and move it only after the user confirms, continuing it there rather than starting a second plan.
- If the request names a backlog item, start from that item's line in `BACKLOG.md`.

## Follow the user's lead

- "Put that in a plan" or similar: write the plan now from what the conversation already settled. Do not start an interview.
- "Let's plan this out" or similar: discuss it first, and write the plan once the outcome and scope are clear or the user asks for it.
- A change or detail mentioned later: update the plan to match, without making a step of it.
- Writing or updating a plan is not a request to implement it. When the user asks for implementation, do the part they asked for.

Inspect relevant code when needed, and keep verified current behavior distinct from proposed behavior. Ask only questions whose answer would change the plan. Put unknowns under Open questions instead of inventing requirements, and record smaller choices you made under Assumptions. Behavior the user would notice is not a smaller choice.

## Name and place it

- Name the file per Schema in [SKILL.md](SKILL.md), using the ticket, the current feature branch, or the topic. Choose the name yourself and state the path.
- If a matching plan exists, continue it. Ask only when it is unclear whether it covers the same work.
- Do not create or switch branches unless asked.

## Write the plan

Use the following structure. A `ready` plan has at least a title, status, `Progress`, `Goal`, and slices; omit other sections that add nothing.

```markdown
# Plan title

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

## How to run this
Working agreements for whoever implements it, such as branch, commits, and when to stop for review.

## Current implementation
Relevant verified behavior and file paths, when useful.

## Slice 1 — concrete outcome
- Behavior delivered.
- Likely files or areas, grounded in inspection where possible.
- Meaningful verification.
- What must be true for this slice to be complete.

Repeat for the remaining slices.

## Assumptions
Points the agent decided without asking, and why, for the user to correct.

## Resume notes
What a later session needs that the other sections do not say.

## Open questions
Unresolved decisions.
```

Prefer small slices that can each be implemented, verified, and reviewed on their own. Optimize for reviewability, not a low slice count. Do not impose an arbitrary slice count.

Each slice must:
- Deliver one concrete outcome or a clearly bounded prerequisite.
- Keep the diff focused enough to review without understanding unrelated changes.
- Include the verification that protects its behavior—not defer testing to a later slice.
- State its dependencies, expected behavior changes, and completion criteria.
- Make clear what remains unavailable or unchanged afterward.

Split a slice when it combines independently reviewable concerns, such as persistence, direct processing, reconciliation, settings storage, and admin UI. Keep tightly coupled changes together when separating them would create inconsistent behavior.

Avoid broad slices such as "implement retry scheduling" or separate "add tests" slices. An enabling slice is valid, but explain what it enables and how to verify it before the full feature exists.

After writing the plan, if it covers a backlog item, or one clearly matches it, offer to add the plan's path to that item's line.

## Keep it current

- Keep the status line and top checklist aligned with the slice sections.
- Leave unresolved points explicit rather than silently deciding them.
- Preserve completed work and accurate verification records.
- Never mark work complete without evidence.
