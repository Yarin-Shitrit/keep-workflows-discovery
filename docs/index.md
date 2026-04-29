# Alert-Driven Automation Platform

A self-service alert-automation platform built on **KeepHQ** for our L2/L3 platform teams and the application teams downstream of them. Workflows are version-controlled YAML that match incoming alerts via CEL, pull live context, and close the loop with real remediation — replacing the manual `kubectl` work an on-call engineer does at 03:00.

!!! info "Status"
    **Pre-discovery:** complete. **Discovery week 1:** starting after stakeholder sign-off on the artefacts below.

## Discovery artefacts

<div class="grid cards" markdown>

-   :material-file-document-outline: __Project description__

    ---

    Half-page workshop write-up — the pain, the goal, the solution, and the architectural recommendation on why we ship on Keep's engine for v1 rather than transpiling to Argo or Airflow. Includes a deep-dive appendix sourced from the repo.

    [:octicons-arrow-right-24: Read the project description](alert-automation-project.md)

-   :material-clipboard-check-outline: __Pre-discovery checklist__

    ---

    The eleven pre-discovery items: background, problem, scope, supporting data, use cases, personas, customer impact, market, OKRs, stakeholders, and the discovery plan. Items needing empirical data are explicitly scoped to discovery week 1.

    [:octicons-arrow-right-24: Read the checklist](alert-automation-pre-discovery.md)

-   :material-sitemap-outline: __High-level technical design__

    ---

    Eleven-component system overview, ASCII data-flow diagram, integration matrix, and the security/scalability/reliability sections. Stops at the high-level line — detailed schemas and APIs are left to discovery.

    [:octicons-arrow-right-24: Read the HLD](alert-automation-hld.md)

</div>

## Headline numbers

- **~4,000 alerts/minute** ingested across the in-scope platforms — the load-bearing fact that defeats any human-triage strategy.
- **0%** of alerts auto-resolved today; v1 target is to put the first slice of a documented runbook on rails for ≤ 3 pilot teams.
- **One material engineering task** for v1 beyond rollout: finish the ARQ-distributed workflow-execution path (the commented-out TODO at `src/workflowmanager/workflowmanager.py:522-568`).

## How to use this site

- Use the search box (top right) to jump to a phrase across all three docs.
- Each document has a left-hand section ToC and a right-hand anchor list for in-page navigation.
- Toggle the theme via the sun/moon icon in the header.
