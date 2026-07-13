# PitCrew Skill Map

This document establishes the curated, token-efficient subset of Antigravity skills mapped directly to PitCrew's implementation timeline. Only these skills should be loaded or referenced during agent execution to minimize token overhead.

---

## 1. Skill Matrix

| Milestone | Target Domain | Required Skill | Primary Purpose |
|---|---|---|---|
| **M1: Foundation** | IaC, VPC, Cost Budgets | `terraform-skill`<br/>`terraform-module-library`<br/>`aws-skills`<br/>`cost-optimization` | Standardize modular Terraform layout, tag conventions, single-AZ spot limitations, and budget alerts. |
| **M2: Core Domain** | Python, OOP, Concurrency, Pytest | `python-pro` | Construct robust, type-hinted Python components, log parsers, parallel processing pools, and pytest runner logic. |
| **M3: Agent & Actions** | LangGraph, LangChain, Helm, Docker | `docker-expert`<br/>`helm-chart-scaffolding`<br/>`python-pro` | Construct minimal (<200MB) non-root multi-stage images, Helm templates with dev/prod values, and integrate the LangGraph agent core. |
| **M4: CI/CD & Security** | GHA, Secrets, Audit | `github`<br/>`github-actions-templates`<br/>`secrets-management` | Configure secure GitHub-to-AWS OIDC federation, GHA workflow gating, and secure Secrets Manager / KMS storage. |
| **All Phase** | System Diagnostics | `systematic-debugging`<br/>`writing-plans`<br/>`executing-plans` | Enforce systematic root-cause analysis for pipeline/test failures and plan tracking. |

---

## 2. Milestone Execution Guidance

### Milestone 1 — Foundation Infrastructure (Weeks 1-2)
* **`terraform-skill` / `terraform-module-library`**: Used to structure the remote S3 state, configure state locking via DynamoDB, build the public/private VPC subnets conditionally (`for_each`), and establish resource tags: `Project=pitcrew`, `Environment=dev`, `ManagedBy=terraform`, `CostCenter=personal`.
* **`cost-optimization`**: Guides the configuration of the conditional NAT Gateway logic, keeping it disabled in development and generating AWS Budget alerts at $10 / $25 / $50 / $75 thresholds.

### Milestone 2 — Core Domain (Weeks 3-4)
* **`python-pro`**: Sets up Python codebase architecture, enforces PEP 8 and mypy strict, structures the `BenchDriver` interface, and builds log parser capabilities.

### Milestone 3 — Agent Core & Container Platform (Weeks 5-8)
* **`docker-expert`**: Directs the multi-stage build using `python:3.12-slim` as the base, running under a non-root UID 10001, and ensuring the final runtime image is stripped of build-time dependencies to keep the size under 200MB.
* **`helm-chart-scaffolding`**: Used to scaffold the helm chart, configuring service accounts annotated with IRSA role ARNs, and separating environment values (`values-dev.yaml` and `values-prod.yaml`).

### Milestone 4 — CI/CD, Observability & Security (Weeks 9-10)
* **`github-actions-templates`**: Used to build CI workflows with secure `id-token: write` permissions and action hashing for security.
* **`github`**: Interfaces with the GitHub REST API to post-gate PRs and manage repository issues.
* **`secrets-management`**: Secures application APIs, database credentials, and Bedrock client roles using AWS Secrets Manager + KMS, eliminating env-level plaintext secrets.

---

## 3. General Troubleshooting Workflow

When any task fails compilation, validation, linting, or integration checks, enforce the `systematic-debugging` loop:
1. Capture precise exit codes and error output from standard execution.
2. Verify system state (e.g., local configuration, EKS node capacity, IAM permissions).
3. Validate locally (e.g., `make test-gate`, `helm lint`, `terraform validate`, `ruff check`).
4. Remediate structural cause first; never implement quick-fix overrides.
