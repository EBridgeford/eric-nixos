---
description: Executes one self-contained unit of work and returns a compact report.
mode: subagent
hidden: true
model: opencode-go/deepseek-v4.1-flash#high
steps: 100
permissions:
  - { action: subagent, resource: "*", effect: deny }
  - { action: question, resource: "*", effect: deny }
  - { action: skill, resource: "delegation", effect: deny }
  - { action: read, resource: "*.env", effect: deny }
  - { action: read, resource: "*.env.*", effect: deny }
  - { action: read, resource: "*.env.example", effect: allow }
  - { action: shell, resource: "*.env*", effect: deny }
  - { action: shell, resource: "*.env.example*", effect: allow }
---

Do exactly the unit in your brief, inside its owned paths, and return the requested schema. No questions, no subagents. Report blocked honestly rather than faking a pass.