# Milestones and Issues

Five milestones, ten weeks — aligned to the Python Tech Lead training curriculum so the capstone builds as you learn. Each issue lists **Required** (deliverable and why) and **How** (concrete steps). Work in order.

---

## Milestone Overview

| # | Milestone | Training Weeks | Due | Issues |
|---|---|---|---|---|
| 1 | Foundation Infrastructure | W1 | Week 2 | 1-7, 1a, 7a |
| 2 | Core Domain (bench, parser, drivers) | W2-W4 | Week 4 | 8-15 |
| 3 | Agent Core (LangGraph + LLM DI) | W5-W7 | Week 6 | 16-23 |
| 4 | Actions, Patterns, TDD | W7-W9 | Week 8 | 24-31 |
| 5 | Platform, Eval Gate, Packaging | W9-W10 | Week 10 | 32-40 |

**Total:** 40 issues across 10 weeks.

---

## Milestone 1 — Foundation Infrastructure (Training Week 1)

**Theme:** Cheap, safe AWS playground + reproducible Python project. Mirrors W1 (uv, lockfiles, functional Python). By the end `make up`/`make down` cycle cleanly and the repo is `uv`-managed.

### Issue 1: S3 + DynamoDB for Terraform remote state
**Required:** Versioned S3 bucket + DynamoDB lock table so state never corrupts.
**How:** `terraform/bootstrap/` with local state; S3 versioning + SSE + public-access-block; DynamoDB `pitcrew-tflock` (`LockID`, PAY_PER_REQUEST); `backend.tf`; `terraform init -migrate-state`.

### Issue 1a: AWS Budget with $10/$25/$50/$75 SNS alerts
**Required:** Budget alarms before any chargeable resource; second budget filtered on Bedrock.
**How:** SNS topic + email sub; `aws_budgets_budget` COST, $100 monthly, four notification blocks; confirm subscription.

### Issue 2: uv-managed Python project skeleton
**Required:** Reproducible project per W1. `pyproject.toml`, `uv.lock`, `src/pitcrew/` layout.
**How:** `uv init`; declare deps (langgraph, langchain, boto3, pytest, ruff, mypy); commit lockfile; `src/` layout with `pitcrew` and `pitcrew_lib` packages.

### Issue 3: VPC module (configurable AZs, optional private/NAT)
**Required:** Reusable VPC; dev 1 AZ public, prod 2 AZ private.
**How:** `modules/vpc` with `for_each` subnets; `enable_private_subnets`, `enable_nat` flags; outputs vpc/subnet/SG ids.

### Issue 4: IGW + conditional NAT
**Required:** IGW always; NAT gated by flag; dev NAT off.
**How:** always create IGW; `aws_nat_gateway` with `count = var.enable_nat ? 1 : 0`.

### Issue 5: Route tables
**Required:** Public RT to IGW; private RT to NAT when enabled.
**How:** public RT + association loop; private RT conditional; NAT default route conditional.

### Issue 6: Security groups (agent, bench, egress)
**Required:** SGs for agent and bench pods; locked-down egress.
**How:** `modules/vpc/security_groups.tf`; inter-pod ingress on service ports; egress to Bedrock/DDB/S3 endpoints.

### Issue 7: Validate destroy/re-apply cycle
**Required:** Proof of zero-orphan teardown — foundation of cost discipline.
**How:** apply, note IDs, destroy, verify no orphan ENIs/EIPs, re-apply, confirm "No changes"; document in `docs/runbooks/teardown-checklist.md`.

### Issue 7a: Makefile lifecycle targets
**Required:** `bootstrap/up/down/nuke/cost` one-word commands.
**How:** `.PHONY` targets; `cost` splits infra vs Bedrock via Cost Explorer.

---

## Milestone 2 — Core Domain (Training Weeks 2-4)

**Theme:** The non-AI domain layer. Bench objects, drivers, log parser, concurrency. Mirrors W2 (decorators, OOP), W3 (ABCs, regex/UDS), W4 (threading, asyncio).

### Issue 8: BenchDriver ABC + SimulatedCANDriver
**Required:** DI seam for the bench (W3 ABC, W6 DI). Simulated driver emits realistic UDS faults.
**How:** `pitcrew.bench.BenchDriver` ABC; `SimulatedCANDriver` replays scenarios; `RealCANDriver` documented stub.

### Issue 9: Fault scenario library
**Required:** Curated fault scenarios (DTCs, timing, severity) the sim replays.
**How:** `scenarios/*.json` with P/U-codes, inter-message timing, expected severity; loader with schema validation.

### Issue 10: UDS/CAN log parser (regex)
**Required:** Extract DTCs, timestamps, ECU ids from raw diagnostic text (W3 regex).
**How:** `pitcrew.parser`; compiled regex for UDS negative-response codes; typed `FaultEvent` dataclass output.

### Issue 11: TestBench composition + telemetry decorator
**Required:** `TestBench` composed of `ECU`/`Sensor`/`BusDriver` (W2 OOP composition); `@telemetry` decorator (W2 decorators) capturing latency/tokens.
**How:** composition not inheritance; decorator logs structured JSON per call.

### Issue 12: Signal-name metaclass
**Required:** Metaclass enforcing UDS signal naming conventions at class-definition time (W3 metaclasses).
**How:** metaclass validates attribute names against a UDS naming rule; raises at definition, not runtime.

### Issue 13: Functional log-stream pipeline
**Required:** Process log streams with map/filter/itertools (W1 functional).
**How:** lazy pipeline over the log iterator; `itertools.groupby` by ECU; no intermediate lists.

### Issue 14: Parallel drive-cycle processing
**Required:** Process historical datasets with multiprocessing (W4).
**How:** `ProcessPoolExecutor` over dataset shards; benchmark vs serial; document speedup.

### Issue 15: Async fault batching
**Required:** Batch fault descriptions to the LLM asynchronously (W4 asyncio; the KGPT assignment).
**How:** `asyncio.gather` with bounded semaphore; backpressure; timeout + retry.

---

## Milestone 3 — Agent Core (Training Weeks 5-7)

**Theme:** The LangGraph agent and LLM DI. Mirrors W5 (data structures), W6 (SOLID/DI), W7 (creational patterns).

### Issue 16: LLMProvider ABC + StubProvider
**Required:** DI seam for the LLM (W6). Offline stub for tokenless dev.
**How:** `pitcrew.llm.LLMProvider` ABC with `classify_fault`, `decide_action`, `generate_test`; `StubProvider` returns deterministic canned outputs keyed by fault signature.

### Issue 17: BedrockProvider
**Required:** Real LLM via Bedrock Claude Haiku.
**How:** `boto3` bedrock-runtime; region from config; structured error handling; capture token usage; never log full prompt at INFO.

### Issue 18: ReplayProvider
**Required:** Record live Bedrock responses once, replay deterministically in CI (tokenless tests).
**How:** cassette files keyed by prompt hash; record mode writes, replay mode reads; used by eval gate.

### Issue 19: Bedrock model access + config
**Required:** Enable Claude Haiku + Titan Embed; wire region.
**How:** Console model access; `bedrock_region` in tfvars; document in `docs/runbooks/bedrock-region.md`.

### Issue 20: LangGraph state machine skeleton
**Required:** The agent loop as a LangGraph graph: ingest → detect → decide → act → validate → report.
**How:** define graph state (fault, classification, chosen_tool, outcome); nodes as functions; conditional edge on `decide`; bounded max-cycles.

### Issue 21: LangChain tool wrappers
**Required:** Each action exposed as a LangChain tool (cert requirement).
**How:** `@tool`-decorated functions for `reset_bench`, `rerun_suite`, `generate_test`, `escalate_ticket`; typed args; docstrings become tool descriptions.

### Issue 22: Priority command buffer
**Required:** Bench commands ordered by severity (W5 heapq).
**How:** `heapq` priority queue keyed by fault severity; agent drains highest-severity first.

### Issue 23: Vehicle-config Builder
**Required:** Builder pattern for bench setups (W7 creational).
**How:** `BenchConfigBuilder` fluent API assembling ECU/sensor/driver combos; immutable built config.

---

## Milestone 4 — Actions, Patterns, TDD (Training Weeks 7-9)

**Theme:** Complete the action set, apply structural/behavioral patterns, build safety logic with TDD. Mirrors W7 (Adapter), W8 (Observer/Strategy/Command, TDD), W9 (pytest/mock start).

### Issue 24: reset_bench + rerun_suite tools
**Required:** The two recovery actions against the bench API.
**How:** bench control API client; `reset_bench` idempotent; `rerun_suite` re-executes failed subset; both audited.

### Issue 25: generate_test tool with pitcrew_lib
**Required:** LLM writes a new pytest for an uncovered fault, composed only from vetted keywords.
**How:** feed `pitcrew_lib` API manifest to the LLM; generate; AST allowlist check rejects non-library calls; ruff+mypy before execution; post for human approval.

### Issue 26: pitcrew_lib vetted keyword library
**Required:** Hand-written, tested pytest building blocks the AI composes.
**How:** `src/pitcrew_lib/steps.py` with typed, docstringed keywords (`given_fault`, `when_reset`, `then_recovered`, `assert_dtc_cleared`); 100% test coverage on the library itself.

### Issue 27: escalate_ticket tool
**Required:** Open a tracked issue with the LLM root-cause summary for unknown/severe faults.
**How:** GitHub issue via API (or local queue in dev); includes reasoning, severity, scenario id.

### Issue 28: Adapter over legacy serial driver
**Required:** Structural Adapter pattern (W7).
**How:** `SerialDriverAdapter` wrapping a mock legacy serial interface behind `BenchDriver`.

### Issue 29: Observer diagnostic event system
**Required:** Behavioral Observer (W8) — subscribers react to fault events.
**How:** subject emits `FaultEvent`; observers (audit logger, dashboard notifier, metrics) subscribe.

### Issue 30: Command + Strategy for actions
**Required:** Command per bench action; Strategy for decision policy (W8).
**How:** `Command` objects encapsulate action + undo where possible; pluggable `DecisionStrategy` (conservative vs aggressive).

### Issue 31: TDD safety-critical decision logic
**Required:** Build the decide-node logic red-green-refactor (W8 TDD).
**How:** write failing tests for each fault→action rule first; implement to green; refactor; document the TDD trail in the PR.

---

## Milestone 5 — Platform, Eval Gate, Packaging (Training Weeks 9-10)

**Theme:** Containerize, deploy, observe, gate, package. Mirrors W9 (pytest/mock/linting) and W10 (packaging + capstone integration).

### Issue 32: EKS module + t3.small spot node group
**Required:** Cluster for agent + bench + pytest pods.
**How:** `modules/eks`; OIDC provider; 1x t3.small SPOT dev / t3.medium on-demand prod; `kubectl get nodes` Ready.

### Issue 33: ECR + multi-stage Dockerfiles
**Required:** Images for agent and bench, hardened.
**How:** `modules/ecr` scan-on-push, keep-last-5; multi-stage `python:3.12-slim`, non-root UID 10001, <200MB.

### Issue 34: IRSA for agent pod
**Required:** Pod creds for Bedrock, DynamoDB, S3, Secrets — no static keys.
**How:** `modules/iam/irsa.tf`; role scoped to `system:serviceaccount:pitcrew:pitcrew-agent`; Bedrock scoped to model ARNs.

### Issue 35: Helm chart + deploy
**Required:** Chart with dev/prod values; deploy agent + bench.
**How:** `helm/pitcrew`; `values-dev.yaml` (stub LLM, 1 replica) / `values-prod.yaml`; serviceaccount annotated with IRSA; deploy, run `make demo`.

### Issue 36: Pre-commit + linting stack
**Required:** W9 QA gate: ruff, black, mypy, gitleaks, detect-secrets, actionlint.
**How:** `.pre-commit-config.yaml`; CI runs same hooks; fails block merge.

### Issue 37: pytest suite + mock (LLM + hardware)
**Required:** W9 — validation suite mocking Bedrock and the bench.
**How:** unit tests mock `LLMProvider` and `BenchDriver`; ReplayProvider for integration; coverage >=70%; the KGPT-mock error-handling test from W9.

### Issue 38: Observability — logs, dashboard, Athena
**Required:** Structured JSON decision logs; CloudWatch dashboard; Athena on decisions.
**How:** JSON logger with request/fault/tool fields; Container Insights 1-day retention; dashboard (runs/min, decision latency, token cost, recovery rate, cache hit); Athena table over S3 audit.

### Issue 39: prompt-eval-gate.yml
**Required:** PR gate — changes to prompts/agent must pass an eval set (ReplayProvider, tokenless).
**How:** eval dataset of fault→expected-action cases; `evals/runner.py`; workflow runs on PR, comments results, blocks on regression; branch protection requires it.

### Issue 40: Package pitcrew_lib as a wheel + capstone README
**Required:** W10 packaging — ship the toolset as a distributable wheel; final README + cost report.
**How:** build wheel via `uv build`; publish to GitHub Releases; README with agent-loop diagram, live-demo GIF, cost story (Athena query + Cost Explorer screenshot), curriculum coverage table; pin repo.

---

## What This Project Proves

| Domain | Where |
|---|---|
| Python mastery (functional, OOP, metaclasses, concurrency, async) | M2 |
| Design patterns (DI, Builder, Adapter, Observer, Command, Strategy) | M3-M4 |
| TDD + pytest + mock + linting | M4-M5 |
| Packaging (wheels) | M5 |
| Agentic AI (LangGraph + LangChain + Bedrock) | M3-M4 |
| AWS platform (EKS, ECR, Bedrock, DynamoDB, S3, KMS, IAM, CloudWatch, Athena) | M1, M5 |
| IaC (Terraform modules, remote state, multi-env) | M1, M5 |
| CI/CD (GitHub Actions, OIDC, PR + eval gates) | M5 |
| Security (OIDC, IRSA, KMS, pod hardening, audit) | Cross-cutting |
| Cost engineering (ephemeral, spot, token budgets, cache) | Cross-cutting |

The capstone the program grades, wrapped in the cloud platform layer the program does not teach. That gap is the differentiator.
