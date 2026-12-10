---
name: Delegation
description: Use when the user asks for parallel, multi-agent, or delegated work — "in parallel", "use agents/subagents", "swarm", "orchestrate", "fan out" — or names the orchestrator. Also for work that genuinely cannot fit in one context.
---

# Delegate to the orchestrator

This skill authorizes one `subagent` call to `orchestrator` for the current request. It fans out to DeepSeek workers and reports back once.

**When:** the user explicitly asks for parallel/delegated work or names the orchestrator, or the work cannot fit in one context. Otherwise do it yourself.

**Brief** (the orchestrator sees none of this conversation): goal; the user's requirements and acceptance commands **verbatim**, never weakened or dropped even if they look impossible; background and prior findings; constraints and off-limits paths. Do not split the work yourself or spawn `worker` directly.

Name the project repo in the brief; the orchestrator keeps `.orch/state.md` (queue, slots, branches, lessons) and `.orch/status.md` (one-line heartbeat) there, and its worktree **slot pool** (`orch-wt acquire|release|list`) outlives the batch: don't delete, prune or build in those worktrees.

Note the returned sessionID, tell the user in a line what is running, and **end your turn**. Don't poll.

**One orchestrator per batch.** An orchestrator's instructions are frozen when it starts and its context only grows. Start a **new** `subagent` call (no sessionID) when: the previous orchestrator reported `completed`; the agent, skill or AGENTS files changed since it started; or the work is a new batch. Never two live batches on one machine (the 3 build lanes are machine-wide); at most one per repo, and say which repo owns the lane. The new brief says to continue from `.orch/state.md`. Reuse a sessionID only for follow-ups to the same in-flight batch.

**Instructions and config deploy between batches.** A `nixos-rebuild switch` restarts the opencode service and aborts live workers mid-edit, so edit agent/skill/AGENTS files or switch only with no batch live, then start the next orchestrator so it reads the new text.

When the user adds tasks while an orchestrator is busy on the same batch, send them to the same sessionID as **queued**: the orchestrator starts each unit as a slot frees and merges finished ones meanwhile. Say "after X" only if the order is real.

**Status questions** ("is it stuck?", "can I take the phone?", "what's the verdict?"): read `.orch/status.md` and `.orch/state.md` yourself and answer from them. Don't message the orchestrator.

**On a `state="running"` message:** progress only. Reply only if it carries a decision the user owes or a failure that changes what to do, in one or two lines; otherwise end your turn without text. Never restate progress.

**On the report** (`<background-result>` with `state="completed"`):
- Run its `## Verify` commands exactly as written, each in a fresh shell. Anything that passes only with extra setup has failed.
- Relay the Headline, Decisions needed (with your view), and anything failed or unverified, plainly. Never claim full success for `partial`.
- Mac/iOS builds run once at batch end against `main`, or when a brief's acceptance command is itself a Mac script the parent named; never inside a per-unit gate. If a report lists them as pending, run them before calling the work done.
- Don't redo its investigation. For digging or corrections, call `subagent` again with its sessionID.
