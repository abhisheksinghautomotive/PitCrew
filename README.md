# PitCrew

> An autonomous agent that runs an automotive test bench. It reads CAN/UDS diagnostic logs, uses an LLM to root-cause faults, decides whether to reset, re-run, auto-generate a test, or escalate, acts on the bench, and validates recovery with pytest.
> LangGraph + LangChain + AWS Bedrock, deployed on EKS, fully Terraformed, for about five dollars a month.

[![CI](https://img.shields.io/badge/CI-passing-brightgreen)]()
[![Cost](https://img.shields.io/badge/monthly%20cost-~%245-blue)]()
[![Bedrock](https://img.shields.io/badge/inference-AWS%20Bedrock-orange)]()
[![License](https://img.shields.io/badge/license-MIT-lightgrey)]()

Capstone for the Python Tech Lead program, wrapped in a production-grade AWS platform layer.

---

## The Agent Loop

```mermaid
flowchart TD
    START([Fault on bench]) --> INGEST[Parse UDS logs]
    INGEST --> DETECT[LLM: root-cause + severity]
    DETECT --> DECIDE{Choose action}
    DECIDE -->|transient| RESET[reset_bench]
    DECIDE -->|flaky| RERUN[rerun_suite]
    DECIDE -->|no coverage| GEN[generate_test]
    DECIDE -->|severe| ESC[escalate_ticket]
    RESET --> VAL[pytest: recovered?]
    RERUN --> VAL
    GEN --> VAL
    VAL -->|yes| REPORT[Log decision]
    VAL -->|no| DECIDE
    ESC --> REPORT
```

Each action is a LangChain tool. The decision is a LangGraph conditional edge driven by the LLM. The loop is bounded and token-budgeted.

---

## Why It Is Different

| Most portfolio projects | PitCrew |
|---|---|
| Deploy an app on K8s | Deploy an autonomous agent that reasons and acts |
| Call an LLM once | Multi-step LangGraph loop with tool selection |
| Ignore cost | Runs on $5/mo, ephemeral, token-budgeted |
| Overclaim | Simulated bench, human-approval gate, honest framing |

---

## Tech Stack

| Layer | Tooling |
|---|---|
| Agent | LangGraph (core) + LangChain (tools) |
| Inference | AWS Bedrock (Claude 3 Haiku, Titan Embed) |
| Cloud | EKS, ECR, DynamoDB, S3, KMS, Secrets Manager, CloudWatch, Athena |
| IaC | Terraform (modular, remote state) |
| Containers | Docker multi-stage, Helm |
| CI/CD | GitHub Actions, OIDC |
| Language | Python 3.12 (uv-managed) |

No GPU. No third-party LLM API. AWS-only inference.

---

## LLM Wiring — Cheap, Offline, Cloud-Real

The LLM sits behind a dependency-injected `LLMProvider` interface with three swappable implementations:

| Provider | When | Cost |
|---|---|---|
| Stub | Local dev, offline demos | $0 |
| Bedrock | Live reasoning demo, prod | Per token |
| Replay | CI + eval gate | $0 (records once, replays) |

Flip one env var. The agent logic never changes.

---

## Quick Start

```bash
make bootstrap        # tfstate, OIDC, Budget, Bedrock access
make up               # deploy agent + simulated bench on EKS
make demo             # run a fault scenario (offline stub LLM, $0)
make demo-live        # same, with real Bedrock reasoning
make down             # tear down to ~$1/mo
```

**Prerequisites:** AWS CLI, Terraform >= 1.5, kubectl >= 1.28, Helm >= 3.12, Docker, uv. Bedrock model access enabled.

---

## Cost

| State | Cost |
|---|---|
| Active | ~$0.12/hr + Bedrock tokens |
| Per agent run | ~$0.001 |
| At rest | ~$1/mo |
| Typical month | ~$5-8 |

Guardrails: AWS Budgets, spot single-AZ, no NAT, semantic cache on fault signatures, bounded agent loop, nightly teardown workflow.

---

## Security

* Zero static AWS credentials (OIDC for CI, IRSA for pods)
* Bedrock IAM scoped to specific model ARNs
* Human-approval gate on destructive actions in prod mode
* Bounded agent loop + per-run token budget (runaway-cost protection)
* Every decision audited to S3, Athena-queryable
* Hardened pods (non-root, read-only FS, caps dropped)

---

## Training-Curriculum Coverage

PitCrew integrates every session of the Python Tech Lead program: functional Python, decorators, OOP composition, metaclasses/ABCs, regex/UDS parsing, threading/asyncio, heapq, SOLID/DI, creational/structural/behavioral patterns, TDD, pytest/mock, linting, wheel packaging, and the LangChain agent capstone. Full mapping in [architecture.md](./architecture.md#14-training-curriculum-coverage).

---

## Documentation

* [architecture.md](./architecture.md) — system design, agent loop, LLM wiring, cost model, ADRs
* [milestones.md](./milestones.md) — 10-week plan mapped to the training weeks (40 issues)
* [docs/adrs/](./docs/adrs/) — Architecture Decision Records
* [docs/runbooks/](./docs/runbooks/) — cost analysis, teardown, Bedrock region notes

---

## Related Projects

* [verdict](https://github.com/abhishek-singh/verdict) — PR-gating test platform on EKS (classic DevOps)
* [prism](https://github.com/abhishek-singh/prism) — LLM gateway on Bedrock (LLMOps)
* pitcrew — autonomous agent integrating both (the capstone)

Three repos, one story: I build components, then integrate them into platforms.

---

## License

MIT
