# Alert-Driven Automation Platform

!!! warning "Internal — do not share externally"
    This site renders pre-discovery artefacts that reference internal alert volumes, infrastructure topology, and remediation surfaces. **Authenticated internal access only.** Do not deploy to a public URL or anywhere indexed by search engines without a Security review of the content.

## The 90-second read

You're here because someone shared this URL ahead of the alert-automation workshop. In one paragraph:

> Our L2/L3 platform teams handle ~**4,000 alerts/minute**. Today the runbooks live in wikis and end with a human running `kubectl` at 03:00. We want to deploy **KeepHQ** as a shared platform so each team encodes its runbooks as version-controlled YAML that triggers automatically on a matching alert and closes the loop with real remediation. Pilot is ≤ 3 teams; full rollout is out of scope for v1. The decision being requested is **go / no-go on starting discovery week 1.**

| What | Where | Reading time |
|---|---|---|
| The ask, the pain, the recommendation | [Project description](alert-automation-project.md) | ~5 min |
| Are we ready to start discovery? (11 items) | [Pre-discovery checklist](alert-automation-pre-discovery.md) | ~10 min |
| How will we actually build it? | [Technical design](alert-automation-hld.md) | ~15 min |

## Read by role

<div class="grid cards" markdown>

-   :material-account-tie: __Leadership / VP__

    ---

    Read the [project description](alert-automation-project.md) — the half-page note. Skip the technical appendix unless you want it. The decision you're being asked to make is summarised in the box above.

-   :material-clipboard-text-outline: __Product / PM__

    ---

    Read the [pre-discovery checklist](alert-automation-pre-discovery.md). It maps the eleven gate items, including OKRs, personas, customer impact, and what discovery week 1 will measure that we can't measure today.

-   :material-sitemap-outline: __Engineering lead__

    ---

    Read the [HLD](alert-automation-hld.md). Eleven components, an ASCII data-flow diagram, integration matrix, and the security/scalability/reliability sections. Stops at the high-level line — schemas and APIs are deferred to discovery.

</div>

## Status & milestones

| Stage | State | Owner |
|---|---|---|
| Pre-discovery write-up | :material-check-circle: complete | Author |
| Pre-discovery gate review | :material-clock-outline: pending | Sponsor + Security + Eng leads |
| Discovery week 1 | :material-clock-outline: starts after gate | Discovery group (§11 of checklist) |
| POC build | :material-clock-outline: ~6 weeks after discovery | Pilot team |
| POC review gate | :material-clock-outline: end of POC | Sponsor |

## Headline numbers

- **~4,000 alerts/minute** ingested today across in-scope platforms — the load-bearing fact.
- **0%** of alerts auto-resolved today; v1 success is the first slice on rails for ≤ 3 pilot teams.
- **One material engineering task** for v1 beyond rollout: finish the ARQ-distributed workflow-execution path (the commented-out TODO at `src/workflowmanager/workflowmanager.py:522-568`).

## How to use this site

- **Search** (top right) — searches across all three docs. Try `4,000 alerts` or `bash` or `Argo`.
- **Left rail** — section ToC for the current doc.
- **Right rail** — anchors for the section you're reading; click the link icon next to a heading to copy a deep-link.
- **Header sun/moon** — toggle dark mode. The site respects your system preference by default.
- **Mobile** — responsive; the ASCII diagram in the HLD scrolls horizontally inside its code block.

## Open follow-ups (not yet decided)

These are deliberate gaps in the v1 of this site. Each one needs a human decision before workshop or shortly after.

- [ ] **Hosting choice.** Local serve / GitHub Pages (private) / internal docs portal — pending.
- [ ] **Security sign-off** on the content being shared (alert volumes, topology, remediation surface).
- [ ] **Stakeholder validation** that "MkDocs Material site" is the right format vs PDF / Confluence / Notion. Asserted, not yet validated with the five workshop invitees.
- [ ] **Personas in §6** of the checklist use illustrative names (Yossi / Maya / Avi). Real pilot-team representatives are assigned during discovery week 1.
- [ ] **Success metric for this site.** Proxy: ≥ 3 of 5 invitees open the URL before the workshop (no analytics wired yet — relies on shared-link reporting).
- [ ] **Content drift.** Source `.md` files live in `keep-workflows/docs/` and are symlinked into this site, so updates there appear here on rebuild — but the rebuild is manual until CI is wired.
