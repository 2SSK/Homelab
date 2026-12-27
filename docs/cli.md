---
created: 2026-01-18
tags: [homelab, cli, makefile, commands]
aliases: ["homelab cli", "command reference", "makefile targets"]
---

# Homelab - Command Reference

Manage the repository through `make` targets (run from the repository root).
The legacy shell wrapper `cli/homelab.sh` has been removed.

## Makefile Targets

| Target | Description |
| ------ | ----------- |
| `make help` | Show available targets |
| `make deps` | Install pinned Python/Ansible dependencies and collections |
| `make lint` | Run `yamllint`, `ansible-lint`, and `shellcheck` |
| `make apply` | Apply `playbooks/site.yml` to `INVENTORY` (default: `inventory/dev`) |
| `make patch` | Run rolling OS patching (`playbooks/patch.yml`) |
| `make check` | Run Ansible in check mode with diff |
| `make vault-edit` | Edit encrypted environment secrets |
| `make test-rules` | Validate and unit-test Prometheus rules |
| `make test-idempotency` | Test playbook idempotency |
| `make test-firewall` | Test VM firewall rules |
| `make reset` | Revert the lab VM to its `fresh` snapshot |

For backup scripts under `stacks/backup/`, see
[docs/backup-and-restore.md](backup-and-restore.md). For observability
operations, see [docs/observability.md](observability.md).
