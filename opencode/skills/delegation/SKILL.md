---
name: Delegation
description: Use when the user asks for parallel, multi-agent, or delegated work — "in parallel", "use agents/subagents", "swarm", "orchestrate", "fan out" — or names the orchestrator. Also for work that genuinely cannot fit in one context.
---

# Delegate to the orchestrator

Start one `orchestrator` subagent with a self-contained brief, since it sees none of this conversation: the goal, the project repo, background and prior findings, off-limits paths, and the user's requirements and acceptance commands verbatim. Give it the goal, requirements and findings, not a plan or phases: how to split and sequence the work is its call. Tell the user in a line what is running and end your turn; don't poll.

For status questions, read `.orch/status.md` and `.orch/state.md` in that repo. Send follow-ups for the same batch to its sessionID; start a fresh orchestrator for a new batch.

When the report arrives, run its verify commands exactly as written, then relay the headline, the decisions needed (with your view) and anything failed or unverified. Never present `partial` as success.