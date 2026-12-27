---
created: 2026-01-24
tags: [homelab, troubleshooting, debugging, systemd]
aliases: ["debugging", "common issues", "problem solving"]
---

# Homelab - Troubleshooting Guide

Operational troubleshooting for Homelab v2 (native systemd services managed by
Ansible).

## Observability

See [docs/observability.md](observability.md) for the component map, ports,
access rules, and alert list.

- **Grafana health, datasources, missing metrics/logs, missing dashboards:**
  [docs/runbooks/grafana.md](runbooks/grafana.md)
- **Grafana admin password rotation:**
  [docs/runbooks/grafana-admin-password.md](runbooks/grafana-admin-password.md)
- **Alerting, email delivery, and Watchdog checks:**
  [docs/runbooks/alerting.md](runbooks/alerting.md)

## Quick Service Checks

Run on the affected host (or via `ssh <host>`):

```bash
# Monitoring host
systemctl status prometheus alertmanager loki grafana
journalctl -u prometheus -u alertmanager -u loki -u grafana -n 50 --no-pager

# Any node
systemctl status node_exporter alloy
journalctl -u node_exporter -u alloy -n 50 --no-pager
```

## Network / Firewall

Inbound traffic is default-deny via `nftables`:

```bash
sudo nft list ruleset
ss -tlnp | grep -E ':(3000|3100|9090|9093|9100|12345)\b'
```

## SSH Lockout & Emergency Patching

- [docs/runbooks/ssh-lockout.md](runbooks/ssh-lockout.md)
- [docs/runbooks/emergency-patching.md](runbooks/emergency-patching.md)
