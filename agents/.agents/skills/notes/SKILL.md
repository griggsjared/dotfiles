---
name: notes
description: Use when the user mentions project notes or a note to save or remember (not release notes or code comments), planning a feature or breaking work into slices, writing up a plan, spec, or handoff, picking up, resuming, or continuing previous work or asking where things were left off, reading or changing the backlog or parking something for later, archiving a finished note, or migrating or fixing up a project's notes folder to the standard schema. Finds the project's notes folder (.notes/ preferred, legacy _notes/ recognised) and migrates _notes/ to .notes/ on first write, without the user naming the path.
---

# Notes

Project-local working documents that live in the project but not in Git: plans, handoffs, specs, investigations, and progress notes. Both folder names are ignored globally, so untracked notes are never committed unless a project explicitly opts in; notes a project already tracks stay tracked (see Git below).

## Find the folder

The notes folder sits at the project root — the Git toplevel when in a repo, otherwise the current directory — not in a subdirectory.

- `.notes/` exists: use it.
- Only `_notes/` exists: reading from it needs no migration, but when you are about to write or update a note, rename `_notes/` to `.notes/` first, including renaming `_archived/` or `.archived/` inside it to `.archive/`, `_plans/` or `plans/` to `.plans/`, and `_specs/` or `specs/` to `.specs/`. Follow Moving files safely, and tell the user you migrated it. Do not rename as a side effect of a read-only answer.
- Neither exists: create `.notes/` when writing the first note. Do not create it for a read-only question.
- Both exist: `.notes/` wins for new notes. Search `_notes/` too for an existing note on the topic; if one matches, move that single file into its matching place in `.notes/` (a plan into `.plans/`, a spec into `.specs/`), following Moving files safely, and continue it there. Leave the rest of `_notes/` alone.

## Moving files safely

Every rename or move in this skill (migrating, archiving, sorting) follows these rules:

- Check tracking first: if `git ls-files -- _notes .notes` lists anything, the project tracks its notes. Do not rename the notes folder or its subfolders; keep writing under the existing names and tell the user why. Moving a single file inside a tracked folder is fine when the user asked for it; say it will show in `git status`.
- Plan before moving: list every old path → new path first. Never overwrite a file and never move a folder onto an existing folder (that nests one inside the other); when the destination folder exists, move file by file. If two sources map to the same destination or a destination file already exists, stop and show the clash to the user instead of picking one.
- After moving, update links that pointed at the old paths: entries in `ARCHIVE.md` and relative links in active notes (for example `../_specs/x.md`). These link updates are the only content edits a move makes.

## Schema

One layout everywhere, so any project can be recognised and fixed up at a glance:

```text
.notes/
  BACKLOG.md  ARCHIVE.md  HANDOFF.md  <basic notes>.md   # root: standing docs and things to remember
  .plans/<id>-<feature>.md                              # plans only
  .specs/<id>-<topic>.md                                # specs only
  .archive/<archived notes, mirroring the paths above>  # finished notes, .plans/ and .specs/ retained inside
```

- Root notes use descriptive `kebab-case` names (`some-investigation.md`). `HANDOFF.md`, `PROGRESS.md`, `BACKLOG.md`, and `ARCHIVE.md` are standing documents; do not create them for a one-off note, and do not create `HANDOFF.md`/`PROGRESS.md` equivalents under other names.
- Plans live in `.plans/` and are named `{id}-{feature}.md`: a ticket keeps its identifier (`DEVOPS-123-add-retry-logic.md`); with no ticket but a known kind, the kind is the id (`FEAT`, `FIX` for a `Bug`, `CHORE`, or `SPIKE`), as in `CHORE-tidy-config.md` or `FIX-null-user-crash.md`; with neither, use the plain feature slug. Never invent a ticket number. The feature slug is lowercase `kebab-case` with no `-plan` suffix — the folder says it is a plan. A plan is the temporary route to an outcome: slices and a progress checklist, finished and then archived. Plans may be derived from a spec and should link to it instead of restating it.
- Specs live in `.specs/` and are named `{id}-{topic}.md` when tied to a ticket (`DEVOPS-123-database-schema.md`), otherwise by plain topic (`architecture.md`, `cpu.md`); keep a `spec-01-…` numbering only for an ordered series. A spec is the enduring description of what something is and how it should work — behaviour, architecture, contracts, constraints — read during later work and edited as the system evolves. It does not complete; it is archived (to `.archive/.specs/`) only when superseded or replaced. The test: reopened to remember how something is supposed to work means spec; reopened to finish steps means plan.
- Archived files keep their original relative path under `.archive/` (a plan stays under `.archive/.plans/`, a spec under `.archive/.specs/`) and gain a `YYYY-MM-DD-` prefix for the archive date, so re-archiving the same name later cannot collide. If the prefixed name already exists, add `-2`, `-3`, and so on before `.md` (`2026-12-13-cpu-2.md`).

## Write and update

- Search both folders before creating a file, excluding `.archive/` (and legacy `_archived/`/`.archived/`) unless the user asks about archived notes. Update a matching note instead of creating a duplicate.
- Match the conventions of nearby notes: naming (see Schema), headings, and length.
- Keep notes concise and current: agreed decisions, verified state, open questions, and next steps. Remove or correct statements the note itself shows are stale; do not append a journal.
- State the path you created or moved in your reply, including when you migrated `_notes/`. Do not add a reminder that the folder is git-ignored; the user knows that, and untracked notes are ignored by default unless a project opts in. Mention tracking only when it affects the work — the user asked about Git/committing, the project tracks its notes, or a move will show in `git status`.

## Plan

When the user asks to plan a feature or piece of work, or to update, resume, or implement a plan, or invokes this skill with `plan`, read `plan.md` in this skill's folder and follow it.

## Handoff

`HANDOFF.md` at the notes root passes work between sessions and agents; it needs no separate command.

- **Write** (when the user asks for a handoff): resolve the notes folder per Find the folder — writing counts, so migration/creation applies — and overwrite `HANDOFF.md`, kept lean, with: Summary (what this session accomplished), Completed, In Progress (enough detail to resume), Blockers / Decisions (dependencies, trade-offs, known issues, context not visible in code), Next Steps (prioritised), and Files Touched only when not obvious from Git. Exclude Git state; the next agent checks that themselves.
- **Pick up** (when the user asks to pick up, resume, or continue previous work, or asks where work left off): resolve the notes folder read-only (do not rename or migrate just to read it) and read `HANDOFF.md` there. If it is missing, search once under the project root for a `HANDOFF.md` in a nested `.notes/` or `_notes/` folder. If you find one, say which folder it came from and treat that folder's parent as the project root for the rest of the session, so a later handoff is written back to the same place; if several match, ask which one. If none exists, say so and ask whether to proceed without it. Then give a concise briefing (completed, in progress, blockers/decisions), check Git state (branch, status, recent commits) as supplementary context, and propose 2-3 logical next actions — make no changes until the user confirms which to take.

## Git

`.notes/` and `_notes/` are globally ignored by default unless a project opts in, but the global ignore does not untrack files a project already commits. Never stage or commit notes, and never `git add -f` them, unless the user explicitly asks for them to be tracked. Treat that as background handling, not something to announce in routine replies.

To track notes in one project, that project's `.gitignore` un-ignores the folder (the global ignore still applies everywhere else):

```gitignore
!.notes/
!.notes/**
```

Use `_notes/` in place of `.notes/` for a legacy folder that must stay tracked under its old name.

## Backlog

`BACKLOG.md` at the notes root lists problems, ideas, and follow-ups outside the current task. A one-line follow-up for later is a backlog item, not a new note file. Adding, changing, or removing an item is a write, so resolve the folder per Find the folder first; start a new file with a `# Backlog` heading.

Add, change, or remove items only after the user agrees. Use another project's backlog only when the user asks for it.

One item per line, saying what and where: `- YYYY-MM-DD Type: text`

| Type    | Use it for                                                            |
| ------- | --------------------------------------------------------------------- |
| `Bug`   | Something is broken or wrong                                          |
| `Feat`  | New behaviour, or a missing piece of it                               |
| `Chore` | Upkeep with no behaviour change: dependencies, refactors, tests, docs |
| `Spike` | Something to investigate before deciding what to do                   |
| `Idea`  | Might be worth doing one day; not yet decided                         |

- Every item has one of these types. Ask when it is unclear which fits.
- When an item has a plan, end its line with the plan's path, relative to the notes folder: `- 2026-12-13 Feat: system commands — .plans/FEAT-system-commands.md`. The type stays the same.
- Check for an existing item on the same thing before adding.
- Items carry no numbers in the file. Number them in file order when listing them, so the user can refer to one.
- Keep an item's date when rewording it.
- `BACKLOG.md` has no archive: removing an item just removes its line, and nothing is added to `ARCHIVE.md`.

## Archive

Archive only when the user explicitly asks; finishing a plan does not archive it on its own. Never archive the standing documents `BACKLOG.md`, `HANDOFF.md`, or `ARCHIVE.md`. Archiving is a write, so resolve the folder per Find the folder first (migrating an untracked `_notes/`), and follow Moving files safely.

1. Move the file under `.archive/` in the notes folder, keeping its relative path (a plan goes to `.archive/.plans/`, a spec to `.archive/.specs/`), prefixed with the archive date: `YYYY-MM-DD-<filename>` (create `.archive/` if needed). In tracked notes that keep a legacy archive folder name, use that existing folder.
2. Append one line to the end of the list in `ARCHIVE.md` in the notes folder root, creating it (with a `# Archive` heading) if needed: `- [<archived relative path>](<archived relative path>)`, optionally followed by a small note, for example `- [.archive/.plans/2026-12-13-DEVOPS-123-add-retry-logic.md](.archive/.plans/2026-12-13-DEVOPS-123-add-retry-logic.md) — <small note>`. `ARCHIVE.md` is only that list — a table of contents in the order notes were archived, with at most a few words per entry. No sections or anything beyond the list; the date prefix on the filename is the record. Only append; do not reorder or restructure an existing `ARCHIVE.md`.
3. Move the file, do not copy it, and do not rewrite its contents. Fix pointers in active notes that named the old path.

## Migrate

When the user asks to migrate, fix up, or standardise a project's notes folder — for example, pointing you at this skill on a machine whose projects still use `_notes/` — bring the folder in line with the schema above, following Moving files safely throughout:

1. Inventory first: check whether the notes are tracked, list the whole notes tree (including any `_plans/`, `plans/`, `_specs/`, `specs/`, `_archived/`, or `.archived/`), and count the files. Report the drift you found. If the notes are tracked, stop after the report and ask before renaming anything.
2. Rename folders to the schema: `_notes/` → `.notes/`, `_archived/` or `.archived/` → `.archive/`, `_plans/` or `plans/` → `.plans/`, `_specs/` or `specs/` → `.specs/`. When two legacy folders map to the same new name, or `.notes/` already exists alongside `_notes/`, merge file by file and list any clashes or leftovers for the user.
3. Sort the root: move obvious plans into `.plans/` — names containing `-plan` or starting `plan-`, names starting with a ticket-style id, or documents in the plan format (a Progress checklist of slices). Move obvious specs into `.specs/` — names matching `spec-*`, `*-spec*`, or `architecture*`, or documents describing enduring behaviour or architecture with no slice checklist. Basic notes, `BACKLOG.md`, `ARCHIVE.md`, and standing docs stay at the root. Anything ambiguous (investigations, names you cannot classify) stays put and goes on a list for the user instead of being guessed.
4. Normalise plan names to `{id}-{feature}.md` (see Schema): extract a ticket or kind already present in the name, branch, or document (`DEVOPS-123`, `CHORE`, `FIX`) and put it first in uppercase; kebab-case the feature slug; drop a trailing `-plan`. Never invent an id that is not in evidence. Spec names keep their topic slug (and any existing series numbering); only pull a ticket id to the front when one is in evidence.
5. Fix the archive: files already under an archive folder keep their relative path under `.archive/`; add the `YYYY-MM-DD-` prefix only when the archive date is known (from the date prefix in its `ARCHIVE.md` list entry), otherwise keep the name. Update the `ARCHIVE.md` list so its links point at the new archived paths, and fix pointers in active notes to anything you moved or renamed.
6. Verify: the file count is unchanged, every moved file is accounted for in your report, and no content changed beyond link and path updates. Report old path → new path for every change, plus the ambiguous list and anything left in a legacy folder.
