# AI-Assisted Quality Gates for the SDLC: Design Spec (draft)

Status: design draft from discussion, Dec 12 2026 (impact index updated Dec 13). No source code is involved; this is solution research and flow design.

## 1. Problem

- Large, business-heavy legacy system handed over from a vendor. There are no docs for the core features.
- Catalog dual-writes to GCP Datastore and Elasticsearch. There are 40+ batches with complex SQL.
- New features have PRDs, designs and release guides on Confluence, but core business rules and edge cases live in a few core members' heads, mostly the tech lead's.
- Recent incidents come from not fully understanding the business intent or the complexity of the code. As a result, edge cases go unhandled and reviewers miss them.

**Root cause framing:** these are knowledge failures more than code-quality failures. AI review tools assume intent is known (a spec) and check code against it. Where no spec exists, an AI reviewer guesses, and guessing reviewers are noisy.

## 2. Short-term resources

- An **impact index** (formerly "code graph"), planned and not built yet (design in §11). Three separate repos: FE + BFF, service API + batches, infra (Terraform, k8s, Jenkins). Non-standard paths exist: the BFF runs SQL directly, and batches call the service API as well as SQL. SQL is mostly raw strings in the code.
- 3–4 incident reports (xlsx or free text, convertible to text).
- Core members, the tech lead in particular, can give about 1h/week.

## 3. Research findings

| Topic | Finding | Implication |
|---|---|---|
| Tribal knowledge | Meta's pipeline knowledge-mapping project found its most valuable output came from questions about undocumented rules ([Meta, 2026](https://engineering.fb.com/2026/04/06/developer-tools/how-meta-used-ai-to-map-tribal-knowledge-in-large-scale-data-pipelines/)). | The agent should state current behaviour first, then ask: "today X happens when Y; does the PRD keep that?" |
| Grilling | Models guess instead of asking unless they are forced to interrogate. | Grilling must be mandatory and structured. |
| Test generation | LLMs pick mid-range values, not boundary values, even after prompt tuning ([arXiv 2505.09830](https://arxiv.org/html/2505.09830)). | Cases must name exact boundary values. Use mutation checks to prove that tests catch breakage. |
| AI PR review | An industrial reviewer (Kuaishou) does better with call-flow context than with the diff alone, and a focused slice sometimes beats the full flow. It still caught only 20–31% of known bugs, and 75–88% of its comments were false alarms ([arXiv 2505.17928](https://arxiv.org/pdf/2505.17928)). | AI review is advisory only. A verifier pass is mandatory. Give it a focused graph slice. |
| Incident retrieval | Retrieving past failure records (symptom, cause, fix linked) lifted diagnosis accuracy to 0.93, against 0.53 from documentation ([arXiv 2607.21911](https://arxiv.org/pdf/2607.21911)). | Structure the incidents as records and use them in every stage. |
| Execution gates | Behaviour you check by running code beats an LLM's opinion. | Behaviour diffs on batches and dual-write are the strongest gate. |
| Impact index (code graph) | Cross-repo edges catch this class of bug. A compact dependency index cut a lookup from ~6,000 tokens to ~200 (Meta). | Query "what touches field X?" across screens, endpoints, batches, ES mappings and schedules. Over-predicting is fine, because the output says what to read. |
| Graph tools vs grep | Parsed (AST) graphs beat LLM-extracted ones: 43/45 vs 38/45 correct at about 1/10 the cost ([arXiv 2601.08773](https://www.arxiv.org/pdf/2601.08773), one author, Java only). A graph tool won only on hidden-dependency tasks (+23 points), and the agent skipped it in 58% of runs ([arXiv 2602.20048](https://arxiv.org/html/2602.20048v1), one author, one 40-file app). Large companies (Glean, Kythe, SCIP) build code indexes from the compiler. | Graphs help in specific places, not in general. Use parsed or compiler edges only, and make the index lookup a fixed step rather than an optional tool. Don't expect a lower token bill. |
| Edge cases | Models rarely raise some categories unless prompted. | Use an explicit taxonomy (§6). |
| CI agent security | In April 2026, prompt injection in PR text made review agents from three vendors (Claude Code Security Review, Gemini CLI Action, Copilot Agent) leak CI secrets ([CSA note](https://labs.cloudsecurityalliance.org/research/csa-research-note-comment-control-github-prompt-injection-20/)). | Harden the headless CI job (§5, Phase 3). |
| Legacy behaviour | Most incidents come from changing a rule nobody had written down. | Pin today's behaviour with characterization tests before changing undocumented code (§5, Phase 2). |

## 4. Design principle: one spine, separate hand-offs

A single, shared, mutable artifact is **not** optimal: it drifts, a stage ends up verifying what it wrote itself, context grows, and the audit trail is lost. Separate artifacts with no shared reference turn into a game of telephone.

The design uses both:
- The **case sheet** is the contract. Its case IDs (`C-01…`) and invariants are referenced by every stage.
- **Each stage produces its own artifact**, and later stages never edit it.
- The sheet is versioned and frozen at sign-off. After that it changes only through amendments that the tech lead approves.

Human hand-offs (the tech lead's sign-off, the dev's PR) make the separation cheap to keep.

## 5. Flow

### Phase 1: Spec enrichment (tech lead), skill `grill-spec`
- **Input:** PRD, design doc, domain knowledge files, incident records, and an impact-index slice (later).
- **Process:** the agent states what it believes the system does today, then grills the tech lead (and PM) on gaps, conflicts and the edge-case taxonomy.
- **Output:** `case-sheet.md`, one per feature, committed to the tool repo:
  - **Scope:** domains, services, batches and data stores touched
  - **Invariants:** what must not change (e.g. ES and Datastore prices match after any write)
  - **Cases** `C-xx`: given/when/then with exact values, each tagged `must-test`, `must-review` or `accepted-risk`
  - **Review focus:** the 3–5 spots that need human eyes
  - **Open questions**, each with an owner

### Phase 2: Implementation (dev skills)
- `plan-from-sheet`: maps each case to where it will be handled, and proposes sheet amendments when it finds gaps (the tech lead approves them).
- `tests-from-sheet`: writes tests from the cases, not from the code, each tagged with its case ID.
- `characterize-legacy`: when the change touches legacy code that no sheet case covers (e.g. an undocumented catalog or batch path), generates characterization tests that record today's behaviour *before* the change, tagged `CHAR-xx`. After the change, any difference in their output must be explained by a case ID or a sheet amendment; an unexplained difference is a finding. Unexplained differences go to the tech lead, who either confirms the new behaviour (and a rule is added to the domain file) or treats it as a bug.
- `pre-pr-check`: outputs a **trace table** in the PR description (case → code location → test → status), plus deviations and new assumptions.

### Phase 3: CI on the PR (Claude Code headless)
- **Input:** the diff, the case sheet (frozen version), the trace table, the knowledge files and the test results.
- **Deterministic step (blocking):** tests pass, and every `must-test` ID has a tagged test.
- **Claude step (advisory):**
  1. Trace check: is each case really handled where the trace table claims?
  2. Gap hunt: code changes the sheet doesn't explain, and taxonomy edge cases nobody covered.
  3. Other-writers check: when the diff changes a rule on a write (validation, permissions, defaults, payload fields), list every other writer of the same table, kind or ES field from the index (§11), and ask whether each keeps the rule. Direct SQL writes from the BFF or batches skip the service layer.
  4. Probe tests: Claude writes and runs extra tests as evidence only. A finding counts only if a test reproduces it, or if it cites a case ID plus a line. These tests are not committed automatically; the dev adopts them if useful.
  5. Verifier pass: a second agent tries to refute each finding, and only the findings that survive are posted.
- **Behaviour diffs (can block):** old vs new batch output on production-like data, and dual-write consistency checks. Start with the batches named in incidents.
- **Characterization check (blocking):** every changed `CHAR-xx` output is linked to a case ID or an approved amendment.
- **Hardening of the CI agent:** read-only repo token (`permissions:` limited to reading code and writing the PR comment); no deploy or cloud secrets on the runner; the agent's own API key scoped to this job; hidden HTML comments and invisible text stripped from PR title, body and comments before the agent reads them; the job runs only for trusted authors or after a maintainer's approval; actions pinned to commit SHAs; the agent's output scanned for secrets before it is posted.
- **Output:** one PR comment (finding, case ID, line, evidence, severity), a check status, a JSON report for metrics, and knowledge-update proposals.

### Phase 4: After merge
- The tech lead accepts or rejects the knowledge-update proposals, and the domain files grow with each feature.
- New incidents become incident records, which feed the grilling, regression tests, review context and the eval set.

## 6. Edge-case taxonomy (seed)
Ordering · atomicity / partial failure · re-run / idempotency · concurrent writes · dual-write divergence (Datastore vs ES) · collection semantics (empty, null, duplicates) · boundary values · time zones and cut-offs · batch timing and schedule overlap · write path that bypasses the service layer (BFF or batch SQL skips the API's rules) · partial payload on a full-replace write (PUT, Datastore `put`, ES `index` overwrite fields the caller didn't send; seen in the access-control incident) · plus categories mined from incidents.

## 7. Incident record format
`symptom · trigger · root cause · missed edge case · graph nodes involved · stage that should have caught it · fix`

## 8. Tooling layout

Shared tool repo:
```
skills/      grill-spec, plan-from-sheet, tests-from-sheet, characterize-legacy, pre-pr-check, review-against-sheet, edge-case-sweep, impact-analysis
knowledge/   domains/<domain>.md (start: catalog), edge-case-taxonomy.md, incidents/*.md
sheets/      <feature-id>/case-sheet.md (versioned)
ci/          headless Claude Code job definitions
index/       extractor scripts, pinned Graphify/SCIP config, and the built impact index (storage still open, §10)
```
- Interactive skills (grilling, edge-case sweeps) run on the tech lead's and devs' machines.
- The automatic review and behaviour diffs run in CI.
- Knowledge files are plain markdown and are reviewed like code.

## 9. Validation: replay on incidents
With only 3–4 incidents, a statistical backtest isn't possible. Replay each incident instead: run the original PRD and PR through the skills, and record whether the miss is flagged and how much noise the run produces. That shows which phase to fix first.

## 10. Open decisions
1. Does missing `must-test` coverage block the merge from day one, or start as a warning?
2. Sheet ownership after Phase 1: the tech lead only, or devs too with the tech lead's approval?
3. ~~Impact-index tool choice~~: decided, see §11. Still to check: Graphify's support for our languages, `merge-graphs` id collisions, whether the repos build well enough for SCIP indexers, Graphify vs SCIP on the incident symbols, LSP in headless CI, and whether the ripgrep baseline already catches the incidents.
4. Source of production-like data snapshots for the behaviour diffs.
5. Where the code index (`graph.json` / SCIP) and the system link map are stored: committed to the tool repo (recommended) or a GCS bucket.
6. When they are rebuilt: nightly plus a manual run (recommended) or on each merge.
7. Which CI runs the index job and the PR review (Jenkins assumed, not confirmed).
8. Whether the PR job saves the slice it gives Claude in its JSON report (recommended, for replays and audits).
9. SQL dialect and the source of table schemas (migrations or a schema dump) for the SQL extractor.

## 11. Impact index (decided Dec 12, revised Dec 13; formerly "code graph")
No tool, free or paid, answers "which screens, endpoints, batch SQL, ES mappings and schedules touch field X?" out of the box. Code-graph tools see calls and imports, not fields in SQL strings, ES mapping JSON, Datastore kinds or cron entries, and not HTTP calls between repos.

**Name.** "Code graph" undersells what is needed and points to tools like Graphify. The **impact index** has two parts, read by the `impact-analysis` skill:
- **Code index (per repo):** symbols, definitions and references, from a parser or the compiler (Graphify, SCIP, LSP). This is what Glean, Kythe and SCIP mean by a code index.
- **System link map (across repos):** HTTP routes, tables and columns, Datastore/ES fields and schedules, built by our extractors (§11.2–11.3).

Business rules are in neither part: they stay in the knowledge files and case sheets.

### 11.1 Layers
0. **Baseline first:** ripgrep across the three repos cloned side by side, with name variants (camelCase, snake_case, the ES field name), replayed on the 3–4 incidents. It shows what an index adds.
1. **Code index per repo: [Graphify](https://github.com/Graphify-Labs/graphify)** (open source, Apache-2.0), trialled next to **SCIP indexers** ([scip](https://github.com/sourcegraph/scip), Apache-2.0, compiler-based, no Sourcegraph needed; `scip print --json`, experimental SQLite export), with Claude Code LSP plugins as a fallback. Graphify needs no build; SCIP needs the project to build but resolves each reference to exactly one definition. Compare them on the incident symbols in API + batches. Graphify settings: `--code-only` so no code goes to an LLM; pin the version; keep `--strict` off (it blocks grep). Output: one `graph.json` per repo (nodes `id, label, source_file, source_location`; edges `source, target, relation, confidence`). Start with **service API + batches**.
   - **Only EXTRACTED (or compiler) edges count in impact answers.** Graphify's INFERRED edges are guessed by name and produced false stub→stub links; the slice leaves them out or marks them "unconfirmed".
2. **System link map (custom scripts + `impact-analysis` skill):** the scripts add the links the code index can't see, with their own provenance tag (`LINKED`, from a matched key), and build `index/fields/<table.column | kind.field | es_index.field>.json`.
3. **Optional, later:** Sourcegraph (Enterprise from $16K/yr) or GitNexus (needs a commercial licence), only if incident replays show Layer 2 misses links.

**The lookup is a fixed step, not an optional tool.** Agents often skip optional graph tools (58% of runs in arXiv 2602.20048). In CI, a script builds the slice and puts it into Claude's input. In `grill-spec`, the skill's first step always runs `impact-analysis`.

**Later, optional:** database query logs can show which service actually writes which table, the way tracing confirms service links. Static parsing misses runtime-built calls.

### 11.2 Links by how code talks (every extractor runs on every code repo)
| Mechanism | Match key | Links it finds |
|---|---|---|
| HTTP call ↔ route | method + URL path; base URL from env / k8s config (infra) | FE → BFF, BFF → API, **batch → API** |
| SQL | table + column, read vs write | API → DB, batch → DB, **BFF → DB directly** |
| Datastore / ES | kind, ES index + field | API and batches → stores (dual-write) |
| Schedule | job or entry-point name | k8s CronJob / Jenkinsfile → batch |

**The table/column is the hub.** Each index entry lists every writer and reader across repos, tagged by path (via service, direct SQL, batch), so the other-writers check (§5, Phase 3) can run.

### 11.3 SQL extraction (raw SQL strings)
- Pull string literals that start with SELECT / INSERT / UPDATE / DELETE / MERGE (tree-sitter or regex), keep file and line, parse with sqlglot.
- Walk the syntax tree for every column reference. Lineage output alone skips columns used only in `WHERE` and needs schemas for `SELECT *` ([DataHub](https://datahub.com/?p=11072)).
- Concatenated or templated SQL: fill placeholders and try to parse. Whatever still fails goes on an **unparsed-SQL list** (a coverage measure, and where the agent must read the code); never drop it silently.
- Needs: the dialect and the table schemas (DDL) (§10 item 9).

### 11.4 Code-index limits we accept
- Cross-repo graphs exist only in the paid hosted app, which would send code off the work machine, so it is out.
- `merge-graphs` combines two files; ids are relative to each repo's root, so prefix them by repo. Untested.
- No HTTP route linking, and its `sql` extra reads schema files only, not SQL strings in code.
- Fast-moving (v0.9.x); check `graph.json` `schema_version` in scripts. Benchmarks are self-reported with small samples.
- SCIP: legacy vendor code may not build cleanly, and runtime-resolved calls (reflection, string-built SQL or URLs) are missed by any static index.
- Expect fewer tool calls, not a lower bill; the published gains are small, single-author studies.

### 11.5 Two flows
- **Build (one-time, one dev or the tech lead with Claude on the work machine):** baseline → Graphify and SCIP trial on API + batches → extractors (SQL, routes, Datastore/ES, schedules), run on every repo early → index job → `impact-analysis` skill and the PR-job checkout → replay incidents → add FE + BFF, then infra links.
- **Use (every feature and PR):** the index job rebuilds by itself; the tech lead and devs ask `impact-analysis` during grill-spec and coding; the PR job builds the slice for changed fields and runs the review. The team only maintains extractors when a new code pattern appears.

**Setup:** interactive use through the skill and `.mcp.json` (graphify-mcp) in the tool repo; CI runs headless `claude -p` with the same config and the prebuilt graphs and index checked out next to the code.
