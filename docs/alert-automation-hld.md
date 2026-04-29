# High-Level Technical Design — Alert-Driven Automation Platform on KeepHQ

*Audience: engineering leads, product, technical leadership. Status: draft for review at the end of pre-discovery, before discovery week 1 kicks off.*

---

## 1. System overview

The platform ingests every operational alert produced across the org's observability stack (Prometheus, Datadog, Grafana, Elastic, Kafka topics, vendor webhooks) and runs **declarative YAML workflows** authored by L2/L3 platform teams against each matching alert. Workflows can pull live context (SQL, HTTP, `kubectl`), make CEL-based decisions, and **close the loop with real remediation** — scaling Deployments, restarting Pods, deleting/cleaning PVCs, draining Kafka consumers, running maintenance scripts — replacing today's manual `kubectl` work at 03:00.

The platform is **KeepHQ**, deployed in our infra. The only material engineering work in v1 (beyond rollout) is **finishing Keep's distributed-workflow-execution path** — the commented-out ARQ handler at `src/workflowmanager/workflowmanager.py:522-568` — because at our 4,000 alerts/minute ingest rate, single-node execution is not credible.

Out of scope for v1: org-wide rollout (≤ 3 pilot teams), GUI authoring, Argo/Airflow transpilation, custom triggers, transactional/saga semantics. The Argo per-step *executor* escape hatch is designed-for but not built.

---

## 2. Key components and responsibilities

| # | Component | Responsibility |
|---|---|---|
| 1 | **Ingestion API tier** *(FastAPI + uvicorn, horizontally scaled)* | Receives webhooks/Kafka events from alert sources; authenticates per source; normalises to `AlertDto`; computes fingerprint; enqueues to Redis. |
| 2 | **Redis (ARQ + Sentinel)** | Two queues: `process_event` (alert ingestion fan-out) and **`workflow_run` *(new in v1)***. Also holds throttle counters and rate limits. Sentinel for HA — already supported in `src/common/redis_settings.py`. |
| 3 | **`process_event` workers** *(ARQ-consumer pods, horizontally scaled)* | Per-alert work: dedup (fingerprint), enrichment chain, RulesEngine correlation, **CEL trigger-matching against the tenant's workflows**, and enqueueing matching workflows to `workflow_run`. |
| 4 | **`workflow_run` workers** *(ARQ-consumer pods — `[added]` we finish the TODO at `workflowmanager.py:522-568`)* | Pull a workflow run, build `ContextManager`, execute steps and actions through the provider catalog, apply retries/throttles/conditions, persist `WorkflowExecution` + `WorkflowExecutionLog`. |
| 5 | **Workflow Scheduler (singleton, HA via Redis lease)** *(`[added]` split from current Keep design)* | Today's `WorkflowScheduler` does *both* interval polling and event matching. In v1 we keep only interval-trigger polling here (low QPS); event matching moves into (3). Lease-based active-passive avoids the SPOF. |
| 6 | **Provider catalog** *(in-process Python classes inside the workflow worker)* | 60+ providers — Slack, ServiceNow, Jira, PagerDuty, Datadog query, Postgres, HTTP, `bash`, `python`, **`kubernetes`** (the closed-loop remediation surface). Each is a `BaseProvider` exposing `query()`/`notify()`. |
| 7 | **Postgres (Cloud SQL, HA primary+standby)** | Source of truth for `WorkflowDefinition`, `WorkflowExecution`, `WorkflowExecutionLog`, `Alert`, `Incident`, tenants/identities, audit. |
| 8 | **Secrets backend** | Per-tenant provider credentials (K8s tokens, Slack tokens, DB DSNs, etc.). HashiCorp Vault (`hvac` already a dep) or GCP Secret Manager (`google-cloud-secret-manager` already a dep) — choice deferred to discovery week 1 in concert with Security and IAM. |
| 9 | **Identity / SSO** | Okta or Keycloak (`python-keycloak` is in deps); per-tenant RBAC; tenant_id enforced top-to-bottom. |
| 10 | **Authoring pipeline** *`[added]` GitOps* | Workflows live in per-team Git repos. CI lints YAML, validates CEL, dry-runs against test fixtures (Keep ships a workflow test harness in `tests/workflows/`). On merge to `main`, the pipeline calls Keep's provisioning API to publish to the team's tenant. This implements the v1 anti-promise of "YAML-only authoring, in version control". |
| 11 | **Observability** | Prometheus metrics scrape (`/metrics`); OpenTelemetry traces over OTLP (already wired); JSON structured logs to the org's log aggregator; service-level SLO on Keep itself with its own on-call rotation. |

---

## 3. Data flow and interactions

### 3a. ASCII flow diagram

```
                                                                           AUTHORING
   ALERT SOURCES                                                  ┌──────────────────────────┐
 ┌───────────────────────┐                                        │ Per-team Git repos       │
 │ Prometheus AM         │                                        │ workflows/*.yml          │
 │ Datadog               │                                        └────────────┬─────────────┘
 │ Grafana               │                                                     │ CI lint + dry-run
 │ Elastic Watcher       │                                                     │ on merge → provision API
 │ Kafka alert topics    │                                                     ▼
 │ Vendor webhooks       │                                        ┌──────────────────────────┐
 └──────────┬────────────┘                                        │ Keep provisioning API    │
            │ HTTPS / Kafka                                       │ (tenant-scoped)          │
            ▼                                                     └────────────┬─────────────┘
 ┌─────────────────────────┐                                                   │
 │ Ingestion API tier      │                                                   │
 │  FastAPI / uvicorn (HA) │                                                   │
 │  - per-source API key   │                                                   │
 │  - normalise → AlertDto │                                                   │
 │  - compute fingerprint  │                                                   │
 └────────────┬────────────┘                                                   │
              │ enqueue                                                        │
              ▼                                                                ▼
 ┌─────────────────────────────────────┐    ┌──────────────────────────────────────────┐
 │ Redis (ARQ + Sentinel)              │    │ Postgres (Cloud SQL, HA)                 │
 │  • process_event queue              │◀──▶│  • WorkflowDefinition / Revision         │
 │  • workflow_run queue   ★ NEW v1    │    │  • WorkflowExecution + ExecutionLog      │
 │  • throttle counters / rate limits  │    │  • Alert / Incident / Rules              │
 └────────────┬────────────────────────┘    │  • Tenants / Identities / Audit          │
              │                             └──────────────────┬───────────────────────┘
              │                                                │
              ▼                                                │
 ┌────────────────────────────────────┐                        │
 │ process_event workers (ARQ, HA)    │                        │
 │  - dedup (fingerprint)             │                        │
 │  - enrich                          │                        │
 │  - RulesEngine → Incident          │                        │
 │  - CEL trigger-matching            │                        │
 │    per tenant's workflows          │──── enqueue ────┐      │
 └────────────────────────────────────┘                 │      │
                                                        ▼      │
                                       ┌────────────────────────────────────┐
                                       │ workflow_run workers (ARQ, HA)     │
                                       │  ★ NEW: finish workflowmanager     │
                                       │     :522-568 TODO                  │
                                       │  - load workflow + tenant secrets  │
                                       │  - per-step provider invocation    │
                                       │  - retries / throttles / cond.     │
                                       │  - persist execution + log         │──┘
                                       └─────────────┬──────────────────────┘
                                                     │
                                                     ▼
                                       ┌────────────────────────────────────┐
                                       │ Provider catalog (in-process)      │
                                       │  • Slack / ServiceNow / Jira / PD  │
                                       │  • Datadog / Prom / Splunk query   │
                                       │  • HTTP / Postgres                 │
                                       │  • bash / python  ⚠ in-proc        │
                                       │  • kubernetes  ⚠ destructive scope │
                                       └─────────────┬──────────────────────┘
                                                     │ outbound (per-tenant creds)
                                                     ▼
                              ┌──────────────────────────────────────────────┐
                              │ External targets                              │
                              │ Slack / ServiceNow / Jira / PD / K8s API /…  │
                              └──────────────────────────────────────────────┘

 ┌─ INTERVAL TRIGGERS ────────────────┐
 │ Workflow Scheduler (singleton, HA  │
 │ via Redis lease)                   │── enqueues to workflow_run queue ─→  (same path as event)
 │  - polls for interval workflows    │
 └────────────────────────────────────┘

 ┌─────────────────── CROSS-CUTTING ──────────────────────────────────────────┐
 │ SSO (Okta/Keycloak) │ Secrets (Vault / GCP SM) │ Prometheus + OTel + audit │
 │ Per-tenant tenant_id everywhere   │ Network policies: API public, workers │
 │ private │ Service SLO on Keep itself │
 └────────────────────────────────────────────────────────────────────────────┘
```

### 3b. How to read the diagram

- **Top band** — ingress: alert sources fan into one Ingestion API tier; the parallel right column is the GitOps authoring path that publishes workflow YAML through Keep's provisioning API.
- **Middle band** — Redis is the spine; both queues live here. Postgres is the system of record. Arrows pointing to Postgres are read+write — every worker tier reads workflow definitions and writes execution state.
- **Lower middle band** — two distinct ARQ worker tiers. `process_event` workers are responsible for everything *up to* "this alert matches workflow X"; `workflow_run` workers (★ new in v1) are responsible for everything from "workflow X starts" to "workflow X persisted with results". Splitting them lets us scale them independently — and matters because the matching path is hot at 4K alerts/min while execution depth varies.
- **Lower band** — the provider catalog is in-process to the workflow worker; it is the only point that talks to external targets. The two `⚠` markers (`bash`/`python` and `kubernetes`) are where blast radius lives — they're the reason the per-step Argo executor is a designed-for future escape hatch.
- **Side branch** — the singleton scheduler today does *both* interval and event triggers; in v1 it owns only interval triggers and leases its position in Redis (active-passive HA). Event triggering moved into `process_event` workers above.
- **Cross-cutting band** — concerns that touch every component: identity, secrets, observability, network policy.

The key flow to watch is the **alert path**: `source → ingestion → Redis(process_event) → match → Redis(workflow_run) → exec → providers → external target → DB persistence`. Each `→` is a horizontal-scale boundary.

---

## 4. Integration points

| Direction | System | Mode | Notes |
|---|---|---|---|
| Inbound | Prometheus AlertManager | webhook receiver | per-team API key |
| Inbound | Datadog | webhook | normalised by Keep's Datadog provider parser |
| Inbound | Grafana / Elastic / vendor | webhook | same shape |
| Inbound | Kafka topics | `aiokafka` consumer (already a dep) | for high-volume sources where webhook backpressure is a concern |
| Inbound | PagerDuty | webhook (incident events) | Keep can also trigger on incidents |
| Outbound | Slack / Teams | provider | per-tenant bot token |
| Outbound | ServiceNow / Jira / YouTrack | provider | per-tenant credentials |
| Outbound | Kubernetes API | provider — **remediation surface** | per-tenant K8s ServiceAccount with scoped RBAC |
| Outbound | HTTP arbitrary | provider | least-privilege target allowlist `[added]` |
| Outbound | Postgres targets | provider | per-tenant DSN |
| SSO | Okta / Keycloak | OIDC | already supported |
| Secrets | Vault or GCP Secret Manager | runtime fetch | choice deferred to discovery week 1 |
| Telemetry | OTLP collector + Prometheus + log aggregator | scrape + push | wired into the Keep base image |
| Authoring | GitHub / GitLab `[added]` | CI → provisioning API | per-team repo per tenant |

---

## 5. Security and access considerations

- **Tenant isolation** is the single most load-bearing security property. `tenant_id` is enforced at API auth (per-source key maps to one tenant), at the DB query layer (every model is tenant-keyed), and at the secrets layer (per-tenant provider configs). A regression here is an org-wide incident.
- **Authoring** is gated by Git repo permissions + CI. The provisioning API only accepts pushes signed by the team's CI service account. There is no manual UI provisioning path in v1 — by design.
- **Destructive remediation** (`kubectl delete pvc`, scaling, `bash`/`python` providers). v1 controls:
  - Per-tenant K8s ServiceAccounts with scoped RBAC (no cluster-admin).
  - `[added]` Workflow YAML supports a `confirm:` step that requires a Slack-button ack before continuing — Keep's interactive Slack blocks already permit this. We make it the *recommended pattern* for any step that mutates persistent state.
  - `[added]` "Dry-run mode" tenant-level flag for the first two weeks of any new workflow's life, where `kubernetes` and `bash` providers log the command but do not execute. CI can enforce that new workflows must launch in dry-run.
  - Audit: every step is in `WorkflowExecutionLog` with timestamp, payload, command, result.
- **`bash` / `python` providers run inside the worker process today** — code-injection risk on user-controlled `code:` strings. v1 stays here; the per-step Argo executor is the right v2 mitigation.
- **Network policies**: ingestion API is public (TLS, WAF in front); `process_event` and `workflow_run` workers are private; only `workflow_run` workers have egress to provider targets.
- **Secrets are never in workflow YAML** — only references to `{{ providers.<id> }}`, resolved at execution time from Vault/SM.

---

## 6. Scalability and reliability considerations

- **The hot path at 4K alerts/min is *trigger matching*, not workflow execution.** `process_event` workers iterate every workflow per tenant and CEL-eval against the alert. With N workflows per tenant, the inner loop is O(N) per alert. v1 mitigations:
  - `[added]` **Coarse pre-filter** before CEL: index workflows by `(tenant_id, alert_source, severity_floor)` so only candidate workflows enter the CEL evaluation. Reduces N substantially in practice.
  - `[added]` **CEL programme cache** keyed on the workflow's trigger expression. Compile once, evaluate many.
- **Workflow execution scaling**: `workflow_run` worker pods scale horizontally on ARQ queue depth; this is the entire point of finishing the TODO at `workflowmanager.py:522-568`.
- **Postgres pressure** comes from `WorkflowExecutionLog` writes. Mitigations: bulk insert, log-row TTL/archive `[added]`, and read-replica for the audit-UI queries.
- **Redis Sentinel** mode is already supported (`src/common/redis_settings.py`). Production deploys it as 3-node Sentinel; ARQ queues are replicated.
- **Idempotency contract** — workflows are best-effort, must be idempotent. This is an explicit *anti-promise* in the project scope. DLQ (`[added]`) for runs exhausted on retries; runbook is "look at `WorkflowExecutionLog`, decide whether to replay".
- **Service SLO for Keep itself**: `[added]` 99.9% successful workflow-execution dispatch within 5 s of alert ingestion (P95) for v1. Requires the Keep platform team to be on-call for the engine — separate from the workflow-owning teams being on-call for *their* workflows.
- **Disaster recovery**: workflow YAML in Git is source-of-truth; Postgres restores from backup; provisioning API replays workflow definitions. Redis queue contents are ephemeral and lossy by design — this is acceptable because alerts will fire again.

---

## 7. Open questions and risks

1. **Trigger-matching throughput is unproven at 4K/min**. Discovery week 1 must benchmark `process_event` worker throughput with realistic N workflows/tenant and alert payload size. If pre-filter + CEL cache are not enough, we redesign before we ship — this is the single biggest technical risk.
2. **Secrets backend choice (Vault vs GCP SM)** — has security, IAM, ops cost, and per-region failure domain implications. Discovery week 1, jointly with Security and IAM.
3. **Destructive-remediation guardrails** — is the `confirm:` + dry-run pattern enough, or does Security require a centrally-enforced policy engine (OPA/Kyverno-style) in front of the K8s provider? This decision pulls the Argo per-step executor forward.
4. **KeepHQ upstream relationship** — do we maintain a fork or contribute the ARQ-handler completion upstream? Affects long-term maintenance cost. Recommend upstream.
5. **`bash` / `python` providers in-process** — accept the risk for v1 with a documented v2 plan to move them behind the Argo executor. Need explicit Security sign-off on this trade.
6. **GitOps provisioning API contract** — Keep ships a provisioning path under `tests/provision/`; verify it's production-ready or harden it. `[added]`
7. **Per-tenant K8s ServiceAccount RBAC scope** — concrete verbs and resources per tenant must be co-designed with each pilot team. `[added]`
8. **Interval-scheduler HA via Redis lease** is `[added]`; needs prototyping before commit.
9. **The 90% ARQ TODO** at `workflowmanager.py:522-568` is the v1 critical path. Effort estimate, owner, and integration-test plan must all land in discovery week 1.

---

## 8. Assumptions added by this design (for review)

Every `[added]` item above is summarised here so reviewers can challenge them quickly:

- **GitOps authoring pipeline** — implements the "YAML-only, in version control" anti-promise from the pre-discovery doc.
- **Scheduler responsibility split** (interval-only singleton + event-matching in `process_event`) — required to make 4K/min tractable without rewriting Keep.
- **Coarse pre-filter and CEL-program cache** before CEL eval.
- **DLQ for failed workflow runs**.
- **`confirm:` step + tenant-level dry-run flag** for destructive remediation.
- **Service SLO and on-call for the Keep platform itself.**
- **Per-tenant K8s ServiceAccount with scoped RBAC** rather than a shared cluster-admin token.
- **HTTP provider target allowlist per tenant**.
- **`WorkflowExecutionLog` retention/archive policy.**
- **Vault or GCP Secret Manager** as the secrets backend (deferred choice).

---

This design intentionally stops at the "high-level" line: it names the components, the data flow, the boundaries, and the risks — and leaves the detailed component design, schemas, and API contracts to discovery and to the engineering team. Happy to drill into any of the eleven components, the trigger-matching benchmark plan, the destructive-remediation control model, or the ARQ-handler completion plan as a follow-up.