# Code Review With Agents

Design research for AI-assisted quality gates (Claude agents) on a legacy, business-heavy system.

- `ai-quality-gates-spec.md`: source of truth
- `decisions-log.md`: decisions
- `open-questions.md`: unresolved items
- `context-system.md`: system background
- `incidents/`: incident case studies (empty for now)
- `artifacts/`: HTML exports of the project's artifacts
  - `impact-index-map.html`: impact index map (formerly "Code graph layers map")
  - `ai-quality-gates-research-report.html`: early research report (superseded background; its pipeline diagram widget is not part of the export)
- `scripts/sync.sh`: commits and pushes after Claude copies new versions in

## Syncing from the Claude project

The project files live in claude.ai, so only Claude can read them. To sync, ask Claude in the project:
"sync the project files to the repo". Claude copies the files and artifact exports into this folder,
then runs `scripts/sync.sh "<message>"` to commit and push.
