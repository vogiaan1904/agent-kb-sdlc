# Open questions
| # | Question | Owner |
|---|---|---|
| 1 | Does missing must-test coverage block the merge from day one, or start as a warning? | vogiaan |
| 2 | Case sheet ownership after Phase 1: the tech lead only, or devs with the tech lead's approval? | vogiaan |
| 3 | ~~Impact-index tool~~ Decided (spec §11). Still to check: Graphify supports our languages; `merge-graphs` id collisions; do the repos build for SCIP indexers; Graphify vs SCIP on the incident symbols; LSP in headless CI; does the ripgrep baseline already catch the incidents? | research |
| 4 | Source of production-like data snapshots for the behaviour diffs | vogiaan |
| 5 | Case-sheet template and the grill-spec skill design | next topic |
| 6 | Where the code index and the system link map are stored (tool repo recommended, or a GCS bucket) | vogiaan |
| 7 | When they are rebuilt (nightly + manual recommended, or on each merge) | vogiaan |
| 8 | Which CI runs the index job and the PR review (Jenkins assumed) | vogiaan |
| 9 | Does the PR job save the slice in its JSON report? (recommended) | vogiaan |
| 10 | SQL dialect and source of table schemas (migrations or schema dump) | vogiaan |
