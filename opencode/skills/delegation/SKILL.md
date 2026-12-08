---
name: Delegation
description: Use when the user asks for parallel, multi-agent, or delegated work — "in parallel", "use agents/subagents", "swarm", "orchestrate", "fan out" — or names the orchestrator. Also for work that genuinely cannot fit in one context.
---

# Delegate to the orchestrator

This skill authorizes one `subagent` call to `orchestrator` for the current request. It fans out to DeepSeek workers and reports back once.

**When:** the user explicitly asks for parallel/delegated work or names the orchestrator, or the work cannot fit in one context. Otherwise do it yourself.

**Brief** (the orchestrator sees none of this conversation): goal; the user's requirements and acceptance commands **verbatim**, never weakened or dropped even if they look impossible; background and prior findings; constraints and off-limits paths. Do not split the work yourself or spawn `worker` directly.

Name the project repo in the brief; the orchestrator keeps `.orch/state.md` (queue, branches, lessons), `.orch/status.md` (one-line heartbeat) and `.orch/errors.log` (one line per worker error) there.

Note the returned sessionID, tell the user in a line what is running, and **end your turn**. Don't poll.

**One orchestrator per task bundle.** An orchestrator's context only grows and its instructions are frozen when it starts. So start a **new** `subagent` call (no sessionID) when: the previous orchestrator reported `completed`; the agent, skill or AGENTS files changed since it started; or the work is a new batch. The new brief says to continue from `.orch/state.md`. Reuse a sessionID only for follow-ups to the same in-flight batch.

When the user adds tasks while an orchestrator is busy on the same batch, send them to the same sessionID as "start now if independent of current work", not "after X"; let the orchestrator decide dependencies.

**Status questions** ("is it stuck?", "can I take the phone?", "what's the verdict?"): read `.orch/status.md` and `.orch/state.md` in the project yourself and answer from them. Don't message the orchestrator for status.

**On a `state="running"` message:** it is progress only. Do not reply unless it contains a decision the user owes or a failure that changes what the user should do; then say that in one or two lines. Otherwise end your turn without text. Never restate the orchestrator's progress.

**On the report** (`<background-result>` with `state="completed"`):
- Run its `## Verify` commands exactly as written, each in a fresh shell. Anything that passes only with extra setup has failed.
- Relay the Headline, Decisions needed (with your view), and anything failed or unverified, plainly. Never claim full success for `partial`.
- Don't redo its investigation. For digging or corrections, call `subagent` again with its sessionID.