---
name: Delegation
description: Use when the user asks for parallel, multi-agent, or delegated work — "in parallel", "use agents/subagents", "swarm", "orchestrate", "fan out" — or names the orchestrator. Also for work that genuinely cannot fit in one context.
---

# Delegate to the orchestrator

This skill authorizes one `subagent` call to `orchestrator` for the current request. It fans out to DeepSeek workers and reports back once.

**When:** the user explicitly asks for parallel/delegated work or names the orchestrator, or the work cannot fit in one context. Otherwise do it yourself.

**Brief** (the orchestrator sees none of this conversation): goal; the user's requirements and acceptance commands **verbatim**, never weakened or dropped even if they look impossible; background and prior findings; constraints and off-limits paths. Do not split the work yourself or spawn `worker` directly.

Note the returned sessionID, tell the user in a line what is running, and **end your turn**. Don't poll.

When the user adds tasks while the orchestrator is busy, send them to the same sessionID as "start now if independent of current work", not "after X"; let the orchestrator decide dependencies.

**On the report** (`<background-result>`; `state="running"` is progress only):
- Run its `## Verify` commands exactly as written, each in a fresh shell. Anything that passes only with extra setup has failed.
- Relay the Headline, Decisions needed (with your view), and anything failed or unverified, plainly. Never claim full success for `partial`.
- Don't redo its investigation. For digging or corrections, call `subagent` again with its sessionID.