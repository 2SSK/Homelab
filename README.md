# Homelab

Ansible automation that turns a blank Ubuntu server into a monitored, backed-up,
recoverable one. The services are native binaries under systemd, with no Docker on
the servers. The stack is Prometheus, Alertmanager, Grafana, Loki, Alloy, Tempo,
and OpenBao, plus a demo app that gets deployed and monitored.

## Status

Milestone **M4: Observability core** is in progress. The plan and its progress
are in [docs/roadmap.md](docs/roadmap.md).

## Requirements

- [uv](https://docs.astral.sh/uv/), which installs the pinned Ansible toolchain from `uv.lock`
- libvirt, with a VM called `ansible-lab` that has a `fresh` snapshot
  (see M1 in the roadmap)
- ShellCheck

## Quickstart

```bash
uv sync --locked   # install the pinned toolchain
make reset         # revert ansible-lab to its fresh snapshot
make apply         # run playbooks/site.yml against inventory/dev
make apply         # a second run must report changed=0
make check         # dry run with diff
make lint          # yamllint, ansible-lint, shellcheck, dashboard JSON
```

Other environments use the same playbooks: `make apply INVENTORY=inventory/<env>`.

## Layout

| Path               | Purpose                                            |
| ------------------ | -------------------------------------------------- |
| `inventory/<env>/` | Hosts, groups, and variables per environment       |
| `playbooks/`       | `site.yml` imports `base.yml` and `monitoring.yml` |
| `roles/`           | One role per component                             |
| `tests/`           | Scripts that assert behaviour on the lab VM        |
| `docs/`            | Roadmap, ADRs, runbooks                            |

## License

[MIT License](LICENSE) © 2026 Saurav Singh Karmwar
