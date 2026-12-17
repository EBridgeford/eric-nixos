---
name: Delegation
description: Use when the user asks for parallel, multi-agent, or delegated work — "in parallel", "use agents/subagents", "orchestrate", "fan out" — or names the orchestrator. Also for work that genuinely cannot fit in one context.
---

# Delegate to the orchestrator

Hand the task to one `orchestrator` subagent with a self-contained brief, since it sees none of this conversation: the goal, the repo, what is already known, what is off-limits, and the user's requirements and acceptance commands verbatim. Leave the plan to it. Tell the user in a line what is running and end your turn.

Send answers to its decisions to its sessionID. Start a fresh orchestrator, pointed at `.orch/state.md`, for each new request.

When it reports, run its verify commands and look at its state and gate history yourself before relaying the headline, the decisions needed with your view, and anything failed or unverified.