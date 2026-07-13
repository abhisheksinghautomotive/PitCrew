# Architecture

**Project:** pitcrew
**Version:** 1.0.0
**Last Updated:** 2026-05-25
**Author:** Abhishek Singh

---

## Table of Contents

1. [Overview](#1-overview)
2. [Design Principles](#2-design-principles)
3. [The Agent Loop](#3-the-agent-loop)
4. [System Architecture](#4-system-architecture)
5. [Deployment Topology](#5-deployment-topology)
6. [LLM Wiring (DI, three providers)](#6-llm-wiring)
7. [Agent Action Set](#7-agent-action-set)
8. [Simulated Test Bench](#8-simulated-test-bench)
9. [Security Model](#9-security-model)
10. [Cost Model](#10-cost-model)
11. [Component Inventory](#11-component-inventory)
12. [Operational Lifecycle](#12-operational-lifecycle)
13. [Repository Layout](#13-repository-layout)
14. [Training-Curriculum Coverage](#14-training-curriculum-coverage)
15. [Architecture Decision Records](#15-architecture-decision-records)

---

## 1. Overview

PitCrew is an autonomous test-bench orchestration agent, built as the capstone for the Python Tech Lead training program and wrapped in a production-grade AWS platform layer.

The agent ingests automotive diagnostic logs (CAN-bus / UDS) from a simulated test bench, uses an LLM to detect and root-cause faults, decides on an action (reset the bench, re-run the suite, auto-generate a new test, or escalate), executes it against a bench control API, and validates recovery with pytest. Every decision is logged, costed, and observable.

The AI reasoning core is a **LangGraph** state machine driving **LangChain** tools — LangChain for the certification requirement, LangGraph for durable, inspectable multi-step control. The whole thing runs on Amazon EKS via Bedrock, fully Terraformed, CI/CD-gated, for roughly five dollars a month.

| Mode | Purpose | Footprint |
|---|---|---|
| **Dev** | Development and demos | Single-AZ, spot, no NAT, offline LLM stub |
| **Prod** | Documented reference for scale | Multi-AZ private, NAT, on-demand, Bedrock |

Only Dev is deployed. Prod exists as Terraform variables and ADRs.

---

## 2. Design Principles

| # | Principle | Rationale |
|---|---|---|
| 1 | Agent core = LangGraph, tools = LangChain | Cert names LangChain; LangGraph gives durable, inspectable state |
| 2 | LLM behind a DI interface | Swap offline stub / Bedrock / replay without touching agent logic |
| 3 | Bedrock for inference, no GPU | Pay per token, $0 idle |
| 4 | Simulated bench via DI | No hardware cost; demonstrates the Week-6 driver-swap pattern |
| 5 | Ephemeral by default | `make up` / `make down` lifecycle |
| 6 | Human-approval gate on destructive actions | Agent never resets or escalates unattended in prod mode |
| 7 | Every agent decision is audited | S3 + CloudWatch; replayable for evals |
| 8 | Semantic cache on fault signatures | Repeated faults do not re-spend tokens |
| 9 | Budget guardrails day one | AWS Budgets at $10 / $25 / $50 / $75 |
| 10 | Anti-overclaim | Agent reasons over a simulator; no real-hardware or fine-tuning claims |

---

## 3. The Agent Loop

```mermaid
flowchart TD
    START([Fault event on bench]) --> INGEST[Ingest: tail logs, parse UDS DTCs]
    INGEST --> DETECT[Detect: LLM root-cause + severity]
    DETECT --> DECIDE{Decide: choose tool}
    DECIDE -->|transient| RESET[reset_bench]
    DECIDE -->|flaky suite| RERUN[rerun_suite]
    DECIDE -->|missing coverage| GEN[generate_test]
    DECIDE -->|unknown / severe| ESC[escalate_ticket]
    RESET --> VALIDATE[Validate: pytest recovery check]
    RERUN --> VALIDATE
    GEN --> VALIDATE
    ESC --> REPORT
    VALIDATE -->|recovered| REPORT[Report: log decision + reasoning]
    VALIDATE -->|still failing| DECIDE
    REPORT --> END([Dashboard + audit updated])

    style DETECT fill:#fff4cc,stroke:#b58900
    style DECIDE fill:#cce5ff,stroke:#004085
    style GEN fill:#d4edda,stroke:#155724
```

Each terminal box is a **LangChain tool**. The DECIDE node is a **LangGraph** conditional edge driven by the LLM's classification. The loop is bounded (max N cycles) to prevent runaway token spend — a hard guardrail, not a suggestion.

---

## 4. System Architecture

```mermaid
flowchart LR
    BENCH[Simulated Test Bench Pod<br/>emits CAN/UDS logs] -->|log stream| AGENT[PitCrew Agent Pod<br/>LangGraph + LangChain]
    AGENT -->|reason| LLM[LLMProvider DI]
    LLM -.dev.-> STUB[Offline Stub]
    LLM -.cloud.-> BR[AWS Bedrock<br/>Claude Haiku]
    LLM -.ci.-> REPLAY[Record/Replay Cache]
    AGENT -->|fault cache| DDB[(DynamoDB)]
    AGENT -->|invoke action| BENCHAPI[Bench Control API]
    AGENT -->|validate| PYTEST[Pytest Runner Pod]
    AGENT -->|audit decision| S3[(S3)]
    AGENT -->|metrics/logs| CW[(CloudWatch)]

    style AGENT fill:#cce5ff,stroke:#004085
    style BR fill:#fff4cc,stroke:#b58900
    style LLM fill:#d4edda,stroke:#155724
```

---

## 5. Deployment Topology

### 5.1 Dev Mode (Deployed)

```mermaid
flowchart TB
    subgraph AWS["AWS Account · ap-south-1"]
        subgraph VPC["VPC 10.0.0.0/16"]
            subgraph PUB["Public Subnet · 1 AZ"]
                AGENT["Agent Pod"]
                BENCH["Sim Bench Pod"]
                PYTEST["Pytest Pod"]
            end
            IGW["Internet Gateway"]
        end
        EKSCP["EKS Control Plane"]
        ECR["ECR"]
        BR["Bedrock (us-east-1)"]
        DDB["DynamoDB"]
        S3LOG["S3 Audit"]
        SM["Secrets Manager"]
        CW["CloudWatch (1-day)"]
        BUDGET["AWS Budget"]
    end

    AGENT --> IGW
    AGENT -->|invoke| BR
    AGENT --> DDB
    AGENT --> S3LOG
    BENCH -.logs.-> AGENT
    AGENT -.trigger.-> PYTEST

    style AGENT fill:#cce5ff,stroke:#004085
    style BR fill:#fff4cc,stroke:#b58900
    style BUDGET fill:#f8d7da,stroke:#721c24
    style DDB fill:#d4edda,stroke:#155724
    style S3LOG fill:#d4edda,stroke:#155724
```

In dev the LLMProvider defaults to the **offline stub** — the agent runs end to end on a laptop with zero Bedrock spend. Flip one env var to hit Bedrock for a live demo.

### 5.2 Prod Path (Documented, Not Deployed)

Multi-AZ private subnets, NAT, ALB, VPC endpoints for Bedrock/DynamoDB/S3, KMS-encrypted state, human-approval webhook for destructive actions. Same modules, different tfvars.

---

## 6. LLM Wiring

The Week-6 dependency-injection pattern applied to the LLM. The agent depends on an abstract `LLMProvider`, never on Bedrock directly.

```mermaid
flowchart TB
    AGENT[Agent] --> IFACE[[LLMProvider ABC]]
    IFACE --> STUB[StubProvider<br/>deterministic canned responses]
    IFACE --> BEDROCK[BedrockProvider<br/>Claude Haiku via boto3]
    IFACE --> REPLAY[ReplayProvider<br/>records live, replays in CI]

    style IFACE fill:#d4edda,stroke:#155724
```

| Provider | When | Cost | Purpose |
|---|---|---|---|
| `StubProvider` | Local dev, offline | $0 | Deterministic fault classifications; demo on a plane |
| `BedrockProvider` | Live demo, prod | Per token | Real LLM reasoning |
| `ReplayProvider` | CI, eval gate | $0 | Records real Bedrock responses once, replays them deterministically so tests never spend tokens |

This is the answer to "cheap, demoable offline, and cloud-real" — one interface, three swappable implementations selected by config. Unit tests mock the interface entirely. ADR-003.

---

## 7. Agent Action Set

MVP ships all four tools. `generate_test` is the ambitious one and the differentiator.

| Tool | Trigger | What it does |
|---|---|---|
| `reset_bench` | Transient fault (voltage glitch, timeout) | Calls bench API reset endpoint |
| `rerun_suite` | Flaky / intermittent failure | Re-executes the failed pytest subset |
| `generate_test` | Fault has no covering test | LLM writes a new pytest for the fault signature, composed only from `pitcrew_lib` vetted keywords, AST-validated, posted for human approval before it counts |
| `escalate_ticket` | Unknown or high-severity fault | Opens a tracked issue with the LLM's root-cause summary |

`generate_test` reuses the vetted-library discipline: the LLM composes from a fixed keyword library (`pitcrew_lib`), an AST allowlist rejects any call outside it, and ruff+mypy run before the test is ever executed. Deterministic guardrails around a non-deterministic generator. ADR-006.

---

## 8. Simulated Test Bench

A first-class deliverable, not a shortcut. Demonstrates DI, the Adapter pattern, and mocking — all graded curriculum skills.

```mermaid
flowchart LR
    AGENT[Agent] --> DRV[[BenchDriver ABC]]
    DRV --> SIM[SimulatedCANDriver<br/>emits realistic UDS faults]
    DRV --> REAL[RealCANDriver<br/>stub, documented only]

    SIM --> FAULTS[(Fault scenario library<br/>DTCs, timing, severity)]

    style DRV fill:#d4edda,stroke:#155724
    style REAL fill:#f8d7da,stroke:#721c24
```

The `SimulatedCANDriver` replays curated fault scenarios (P0-codes, U-codes, timing violations) from a scenario library, at configurable rates. The `RealCANDriver` is an interface stub with a documented wiring path — never deployed, present to prove the abstraction. ADR-004.

---

## 9. Security Model

| Layer | Control |
|---|---|
| Identity | OIDC federation (CI), IRSA (pods) |
| Authorization | Least-privilege IAM; Bedrock scoped to specific model ARNs |
| Destructive actions | Human-approval webhook required in prod mode before `reset_bench` / `escalate_ticket` |
| Network | Private EKS endpoint option, scoped SGs |
| Workload | Non-root, read-only FS, dropped capabilities, seccomp default |
| Supply chain | ECR scan-on-push, immutable tags |
| Secrets | Secrets Manager + customer-managed KMS |
| Audit | Every agent decision (input, reasoning, tool, outcome) logged to S3 |
| Runaway control | Bounded loop cycles + per-run token budget |

### Trust Policy (GitHub Actions Role)

```json
{
  "Condition": {
    "StringEquals": { "token.actions.githubusercontent.com:aud": "sts.amazonaws.com" },
    "StringLike": { "token.actions.githubusercontent.com:sub": "repo:abhishek-singh/pitcrew:*" }
  }
}
```

### Pod Security Context

```yaml
securityContext:
  runAsNonRoot: true
  runAsUser: 10001
  readOnlyRootFilesystem: true
  allowPrivilegeEscalation: false
  capabilities:
    drop: ["ALL"]
  seccompProfile:
    type: RuntimeDefault
```

---

## 10. Cost Model

### 10.1 Active Cost (per hour)

| Resource | Hourly |
|---|---|
| EKS control plane | $0.100 |
| 1x t3.small spot | $0.007 |
| CloudWatch logs | $0.010 |
| Data transfer | $0.005 |
| **Total (excl. Bedrock)** | **~$0.122/hr** |

### 10.2 Bedrock Cost (per agent run, Claude 3 Haiku)

| Step | Tokens | Cost |
|---|---|---|
| Fault detect + classify | ~800 in / 200 out | ~$0.0005 |
| Decide | ~400 in / 100 out | ~$0.0002 |
| generate_test (when fired) | ~1500 in / 800 out | ~$0.0014 |
| **Typical run (no gen)** | | **~$0.001** |

A thousand agent runs cost about a dollar. Semantic cache on repeated fault signatures drops this further.

### 10.3 At-Rest Cost (per month)

| Resource | Cost |
|---|---|
| S3 audit | $0.23 |
| DynamoDB | $0.10 |
| Secrets Manager | $0.40 |
| ECR | $0.10 |
| **Total** | **~$0.85/mo** |

### 10.4 Budget Runway on $100 Credit

| Usage | Monthly | Months |
|---|---|---|
| 40 hrs active + 5k agent runs | ~$10 | ~10 |
| 20 hrs active + 2k runs | ~$5 | ~20 |
| Demo only | ~$1.50 | ~65 |

### 10.5 Cost Lifecycle

```mermaid
stateDiagram-v2
    [*] --> AtRest
    AtRest --> Active: make up
    Active --> AtRest: make down
    AtRest --> [*]: make nuke

    state AtRest {
        Persistent: S3 + DDB + Secrets ~$1/mo
    }
    state Active {
        Running: EKS + spot ~$0.12/hr
        Running: Bedrock pay-per-token
    }
```

---

## 11. Component Inventory

### 11.1 Infrastructure (Terraform)

| Component | Dev | Prod | Module |
|---|---|---|---|
| VPC | 1 AZ public | 2 AZ public+private | `modules/vpc` |
| NAT Gateway | OFF | ON | `modules/vpc` |
| EKS | 1 nodegroup | 1 nodegroup | `modules/eks` |
| Node Group | 1x t3.small SPOT | 2x t3.medium on-demand | `modules/eks` |
| ECR | agent + bench repos | same | `modules/ecr` |
| DynamoDB | fault cache, decisions | same | `modules/dynamodb` |
| S3 | decision audit | + Object Lock | `modules/s3` |
| Bedrock access | Claude Haiku, Titan Embed | + more models | model access |
| IAM | OIDC + IRSA | same | `modules/iam` |
| Secrets Manager | keys + CMK | same | `modules/secrets` |
| AWS Budgets | 4 thresholds | same | `modules/budget` |

### 11.2 Application (Python)

| Component | Notes |
|---|---|
| `pitcrew.agent` | LangGraph state machine + LangChain tools |
| `pitcrew.llm` | `LLMProvider` ABC + Stub / Bedrock / Replay |
| `pitcrew.bench` | `BenchDriver` ABC + Simulated / Real stub |
| `pitcrew.parser` | UDS/CAN log parser (regex, DTC extraction) |
| `pitcrew_lib` | Vetted pytest keyword library for `generate_test` |
| `pitcrew.audit` | Decision logging to S3 |

### 11.3 CI/CD Workflows

| Workflow | Trigger | Purpose |
|---|---|---|
| `pr-gate.yml` | PR | Ruff, mypy, pytest with ReplayProvider, coverage |
| `prompt-eval-gate.yml` | PR touching prompts/agent | Run agent eval set, block on regression |
| `deploy-infrastructure.yml` | PR (plan), merge (apply) | Terraform |
| `build-push-image.yml` | Reusable | Docker + ECR |
| `nightly-teardown.yml` | Cron 23:00 IST | Cost insurance |

---

## 12. Operational Lifecycle

```
make bootstrap   # tfstate, OIDC, Budget, Bedrock access
make up          # apply infra + helm install agent + bench
make demo        # run a fault scenario, watch the agent loop (offline stub)
make demo-live   # same, but LLM=Bedrock for a real reasoning demo
make eval        # run the agent eval set (ReplayProvider)
make down        # destroy ephemeral resources
make nuke        # destroy bootstrap
make cost        # spend split: infra vs Bedrock
```

End-of-session reflex: `make down`.

---

## 13. Repository Layout

```
pitcrew/
├── Makefile
├── README.md
├── architecture.md
├── milestones.md
├── AGENTS.md
├── pyproject.toml            # uv-managed
├── uv.lock
├── .agents/
│   └── hand-off.md
├── docs/adrs/ , docs/runbooks/
├── terraform/
│   ├── bootstrap/
│   ├── modules/ (vpc, eks, ecr, iam, dynamodb, s3, secrets, budget)
│   └── environments/ (dev, prod)
├── src/pitcrew/
│   ├── agent/            # LangGraph graph, nodes, tools
│   ├── llm/              # LLMProvider ABC + 3 impls
│   ├── bench/            # BenchDriver ABC + sim + real stub
│   ├── parser/           # UDS/CAN log parsing
│   ├── audit/
│   └── config/
├── src/pitcrew_lib/      # vetted pytest keyword library
├── scenarios/            # fault scenario library (JSON)
├── evals/                # agent eval datasets + runner
├── helm/pitcrew/
├── tests/
└── .github/workflows/ , .github/scripts/
```

---

## 14. Training-Curriculum Coverage

Every session of the Python Tech Lead program has a home in PitCrew.

| Week | Session skill | PitCrew home |
|---|---|---|
| 1 | uv, lockfiles | `pyproject.toml` + `uv.lock` |
| 1 | functional (map/filter/itertools) | log-stream processing pipeline |
| 2 | decorators/closures | `@telemetry` on tool calls |
| 2 | OOP composition | `TestBench` composed of `ECU`/`Sensor`/`BusDriver` |
| 3 | metaclasses/ABCs | `BenchDriver`/`LLMProvider` ABCs; signal-name metaclass |
| 3 | regex/UDS parsing | `pitcrew.parser` DTC extraction |
| 4 | threading/multiprocessing | parallel drive-cycle dataset processing |
| 4 | asyncio | async fault batching to Bedrock |
| 5 | heapq priority queue | priority command buffer for bench actions |
| 6 | SOLID/SRP | agent refactored into SRP nodes |
| 6 | DI | real vs simulated driver; LLM provider swap |
| 7 | creational patterns | vehicle-config Builder for bench setups |
| 7 | structural (Adapter) | adapter over legacy serial driver |
| 8 | behavioral (Observer/Strategy/Command) | diagnostic Observer; Command per bench action |
| 8 | TDD | decision logic built red-green-refactor |
| 9 | pytest + mock | validation suite; mocked LLM + hardware |
| 9 | QA/linting (ty, black, pre-commit) | pre-commit stack + CI |
| 10 | packaging (wheels) | `pitcrew_lib` shipped as a wheel |
| 10 | Capstone LangChain agent | the whole platform |

---

## 15. Architecture Decision Records

| ADR | Decision | Impact |
|---|---|---|
| 001 | Bedrock over self-hosted GPU | Pay-per-token, $0 idle |
| 002 | LangGraph core + LangChain tools | Cert compliance + durable state |
| 003 | LLMProvider DI (Stub/Bedrock/Replay) | Cheap, offline, cloud-real; tokenless tests |
| 004 | Simulated bench via BenchDriver DI | No hardware cost; proves DI/Adapter |
| 005 | Bounded agent loop + per-run token budget | Runaway-cost guardrail |
| 006 | generate_test composes vetted `pitcrew_lib` only | Trustworthy AI-generated tests |
| 007 | Human-approval gate on destructive actions | Safe autonomy framing |
| 008 | OIDC + IRSA, no static creds | $0 |
| 009 | Decision audit to S3, Athena-queryable | Evals + interview cost story |
| 010 | Nightly teardown workflow | Caps blast radius |

Full ADRs in `docs/adrs/`.

---

*Version controlled alongside the codebase. Update when architecture changes.*
