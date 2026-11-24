---
description: Have subagents argue competing designs under the same rules, then judge them
argument-hint: "<question> [options to pit against each other]"
---
Run a design arena on this question: ${@:-the design decision we are currently discussing.}

1. Set the rules before launching anything. List:
   - the contenders: 2-4 concrete options from our discussion, plus one wildcard that may propose anything better;
   - the hard constraints: decisions I have already made in this conversation, each stated plainly. A contender that breaks one is out;
   - 4-7 scoring criteria, each scored 1-5, shared by every contender.
   If the contenders or constraints are unclear, ask me before launching.
2. Launch one read-only planner subagent per contender, in parallel. Give each the same self-contained brief: the problem, the files to read, the hard constraints, and the criteria. Each one argues for its own option only. It must:
   - give exact signatures or shape, and what each caller would write;
   - score itself honestly against every criterion;
   - concede its real weaknesses;
   - name the strongest attack it expects and its rebuttal;
   - cite file:line for facts.
3. If I add or change a constraint while they run, steer every running contender with the same message.
4. When all have reported, judge them yourself. Check their key claims against the code; never trust a self-score you have not verified. Present:
   - a score table with your scores, not theirs;
   - any contender disqualified, and the constraint it broke;
   - the winner and runner-up, with the deciding reason;
   - any idea worth borrowing from a losing contender.

Do not edit files, stage, or commit. End by asking me to pick.
