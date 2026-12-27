---
created: 2026-01-18
tags: [homelab, installation, ansible, ubuntu]
aliases: ["homelab installation", "server setup"]
---

# Homelab - Installation Guide

Servers are provisioned with Ansible as native systemd services (no Docker).
See [README.md](../README.md) for the quickstart and
[docs/roadmap.md](roadmap.md) for environment setup.

## Prerequisites

- [uv](https://docs.astral.sh/uv/) (installs the pinned Ansible toolchain from `uv.lock`)
- libvirt with an `ansible-lab` VM and `fresh` snapshot for dev
- ShellCheck

## Deploy

```bash
make deps
make apply
make apply   # second run should report changed=0
```

To target another inventory:

```bash
make apply INVENTORY=inventory/<env>
```

Use `make check` to dry-run with diffs, and `make vault-edit` to edit
encrypted secrets.

## Observability

The observability stack (Prometheus, Alertmanager, Loki, Grafana, Alloy, and
Node Exporter) is deployed by `make apply`. See
[docs/observability.md](observability.md) for components, access, alerts, and
runbooks.
