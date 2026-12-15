---
name: Delegation
description: Use when the user asks for parallel, multi-agent, or delegated work — "in parallel", "use agents/subagents", "orchestrate", "fan out" — or names the orchestrator. Also for work that genuinely cannot fit in one context.
---

# Delegate to the orchestrator

Start one `orchestrator` subagent with a self-contained brief, since it sees none of this conversation: the goal, the project repo, background and prior findings, off-limits paths, and the user's requirements and acceptance commands verbatim. Give it goals and findings, not a plan: splitting and sequencing are its call. Tell the user in a line what is running and end your turn; don't poll.

Answers to its decisions go to its sessionID. A new request after it reports goes to a fresh orchestrator pointed at `.orch/state.md`, so no orchestrator carries a day of context. For status questions, read `.orch/state.md`.

When a report arrives, run its verify commands exactly as written, then relay the headline, the decisions needed (with your view) and anything failed or unverified. Never present `partial` as success. Read the orchestrator's state and gate history yourself before relaying "green" or "landed". Push back on fixed worker caps, on any test weakening, and on a red base. Running workers' session ids appear in your background lists but not in the orchestrator's; pass them on if it needs to reach a worker.