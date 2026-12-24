# 0003. Observability architecture (v2)

**Status:** Accepted  
**Date:** 2026-12-18  
**Decision Makers:** Homelab owner  
**Tags:** observability, prometheus, loki, alloy, alertmanager, systemd

## Context

v2 replaces the v1 Docker Compose stack. Hosts are Ubuntu 24.04 servers managed
by Ansible, with no container runtime. The dev environment is one VM
(`ansible-lab`, 2 vCPU, 3 GiB RAM, 29 GB disk) that holds every inventory
group, so the whole stack has to fit there next to the demo app.

The stack must:

- collect host metrics and service logs from every node
- alert a human outside the lab, including when the monitoring host itself is down
- be rebuilt from scratch by `make reset && make apply`
- be upgraded and rolled back one pinned version at a time

## Decision

### Data flow

```
every node:       node_exporter :9100 ───────────────┐ scrape (private_ip)
                  journald ── Alloy ── push ──┐      │
monitoring host:                       Loki :3100   Prometheus :9090 ── rules ── Alertmanager :9093
                                          └── Grafana :3000 ──┘                   │
                                                                                  ├── email (Gmail SMTP)
                                                                                  └── Watchdog ── healthchecks.io ── email
```

- **Metrics:** Prometheus scrapes node_exporter on each node's `private_ip`.
  Targets are generated from the inventory (`groups['nodes']`), never typed by hand.
- **Logs:** Alloy on each node reads the systemd journal and pushes to Loki with
  the labels `host`, `unit`, `level`, `env`.
- **Alerts:** Prometheus and Loki rules go to Alertmanager, which emails a human.
- **Dashboards:** Grafana reads Prometheus and Loki through provisioned
  datasources with fixed UIDs ([ADR 0002](0002-datasource-uid-stability.md)).

### Install method

Every component is an upstream release binary under systemd, installed with the
pinned-binary pattern from M3.12:

- download a pinned version and verify its SHA-256 from the release's `sha256sums.txt`
- unpack to `/opt/<name>/<version>/`, point `/opt/<name>/current` at it
- validate config with the component's own checker (`promtool`, `amtool`, `alloy fmt`)
- reload on config change, restart only on a binary or unit change
- health check before the play continues; the previous version stays on disk for rollback

No Docker: one fewer layer between the service and systemd, journald, nftables
and the sandboxing options, and nothing to debug in a container network.
Prometheus tracks the LTS line (3.13, supported to 2027-07-31), so upgrades are
bug fixes unless chosen otherwise.

### Why Alloy for logs

Promtail is deprecated and end of life. Alloy is its replacement, reads the
journal natively, and speaks OpenTelemetry, which M8 needs to send traces from
the demo app to Tempo. One agent per node covers logs now and traces later.

### Why node_exporter stays separate from Alloy

Alloy can embed a node exporter, but then a bad Alloy config or an Alloy crash
takes away logs **and** host metrics at the same moment, which is exactly when
they are needed. A separate node_exporter keeps the failure domains apart, and
keeps the standard `job="node"` that community dashboards and alert rules expect.

### Why Alertmanager, not Grafana alerting

- Rules are files in the repo, tested in CI with `promtool test rules`.
- Routing, grouping and inhibition (no flood of node alerts when the node is down)
  are first-class.
- Alerting keeps working when Grafana is down or being upgraded.

### Notification channel

- **Email over Gmail SMTP** (`smtp.gmail.com:587`, STARTTLS) with a Google app
  password from a dedicated account. Alertmanager supports it natively
  (`email_configs`). The app password lives only in the vault
  (`vault_alertmanager_smtp_password`), never in a template or a log.
- **Dead man's switch:** a `Watchdog` alert that always fires is routed to a
  healthchecks.io ping URL (`vault_watchdog_ping_url`) every few minutes. When
  the pings stop (monitoring host down, Alertmanager broken, network gone),
  healthchecks.io emails independently. A host cannot report its own death; this
  is the only alert that does not depend on the lab working.

### Retention and resource budget (dev VM)

| Component | Retention | Disk budget | RAM target |
| --------- | --------- | ----------- | ---------- |
| Prometheus | 15 days **or** 5 GB, whichever first | 5 GB | ~300 MB |
| Loki | 7 days (compactor) | 5 GB | ~250 MB (~160 MB measured) |
| Grafana | n/a (SQLite) | < 100 MB | ~374 MB (measured) |
| Alertmanager | 5 days of silences/notification log | < 50 MB | ~30 MB |
| Alloy, node_exporter (per node) | n/a | < 100 MB | ~220 MB (measured), ~20 MB |
| **Total** | | **~11 GB of 26 GB free** | **~1,194 MB of 3 GiB** |

RAM targets are estimates except where noted as measured; Grafana's ~374 MB
and Alloy's ~220 MB measured usage replace earlier ~150 MB estimates and should
be revisited if they grow. M4.10 measures the remaining components and sets
`MemoryMax=` once the real numbers are known, so one component cannot push the
host into the OOM killer.

## Consequences

**Positive**

- Each component can be upgraded, rolled back and restarted on its own.
- The firewall stays default-deny: only 9100 is open, and only to `monitoring`.
  UIs are reached through an SSH tunnel (`ssh -L 9090:<private_ip>:9090 ansible-lab`).
- Alerting reaches a human through two independent paths.

**Negative**

- Six roles to write and maintain instead of one Compose file.
- Version bumps are manual: a new version **and** a new checksum per component.
- Gmail limits sending (about 500 messages a day) and can block an account that
  looks abused. Fine for a lab; a production setup would use a transactional mail
  service or a pager.
- Loki on the local filesystem and a single Prometheus are not highly available.
  Accepted for a lab: losing the monitoring host is detected by the external
  heartbeat, not prevented.

## Alternatives considered

| Option | Why not |
| ------ | ------- |
| Docker Compose (v1) | Extra runtime and network layer; v2 is about native systemd operations |
| `prometheus.prometheus` / `grafana.grafana` collections | Maintained and complete, but the point of M4 is to learn the moving parts. Revisit after M4 (open decision 4) |
| Grafana alerting | Rules not testable with `promtool`, alerting tied to Grafana's uptime |
| Telegram or ntfy for alerts | Both work; Gmail SMTP was already set up and email needs no extra app |
| Alloy for host metrics too | Couples metrics and logs into one failure domain (see above) |
| Victoria Metrics / Mimir | Better at scale; Prometheus is the standard to learn first and is enough for a few nodes |
