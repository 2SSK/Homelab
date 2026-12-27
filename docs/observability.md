# Observability

Homelab v2 runs a native observability stack managed by Ansible. All services
run as systemd units binding to `private_ip`, with configuration and dashboards
provisioned from this repository.

## Components

| Component     | Host         |  Port | Who may reach it                           |
| ------------- | ------------ | ----: | ------------------------------------------ |
| Prometheus    | `monitoring` |  9090 | SSH tunnel (no inbound firewall rule)      |
| Alertmanager  | `monitoring` |  9093 | SSH tunnel (no inbound firewall rule)      |
| Grafana       | `monitoring` |  3000 | `firewall_admin_cidrs` and SSH tunnel      |
| Loki          | `monitoring` |  3100 | `nodes` (Alloy) and local Grafana          |
| Node Exporter | `nodes`      |  9100 | `monitoring` only                          |
| Alloy         | `nodes`      | 12345 | `monitoring` only                          |

Inbound traffic is default-deny (`nftables`); see
[roles/firewall/templates/nftables.conf.j2](../roles/firewall/templates/nftables.conf.j2)
and [ADR 0003](adr/0003-observability-architecture.md).

## Where to look first

- **Grafana:**
  - **Node Exporter Full** (`rYdddlPWk`) — host CPU, memory, disk, network, processes, and systemd-adjacent metrics
  - **Homelab Services** (`homelab-services`) — log volume, error lines, failed units, restarts, and recent errors per host
- **Prometheus alerts:** `/alerts` for pending and firing alerts
- **Alertmanager:** notification delivery and active silences

Access via SSH tunnel:

```bash
ssh -L 3000:<private_ip>:3000 \
    -L 9090:<private_ip>:9090 \
    -L 9093:<private_ip>:9093 \
    <monitoring-host>
```

Then open `http://localhost:3000` (Grafana), `http://localhost:9090/alerts`
(Prometheus), or `http://localhost:9093` (Alertmanager).

## Alerts

Active rules live in [roles/prometheus/files/rules/host.yml](../roles/prometheus/files/rules/host.yml)
and [roles/prometheus/files/rules/watchdog.yml](../roles/prometheus/files/rules/watchdog.yml):

| Alert                    | Meaning                                                           |
| ------------------------ | ----------------------------------------------------------------- |
| `InstanceDown`           | Node exporter target has been unreachable for 2 minutes.          |
| `HostCPUHigh`            | CPU utilization exceeds 90% for 10 minutes.                       |
| `HostMemoryLow`          | Available memory is below 10% for 5 minutes.                      |
| `HostLoadHigh`           | 5-minute load exceeds twice the CPU core count for 15 minutes.    |
| `HostDiskAlmostFull`     | Filesystem has less than 10% free space for 5 minutes.            |
| `HostDiskWillFill`       | Filesystem is predicted to fill within 24 hours (for 1 hour).     |
| `HostInodesLow`          | Filesystem has less than 10% free inodes for 5 minutes.           |
| `HostFilesystemReadOnly` | A monitored filesystem has been read-only for 2 minutes.          |
| `HostOOMKill`            | At least one kernel OOM kill occurred in the last 5 minutes.      |
| `SystemdUnitFlapping`    | A systemd unit restarted more than 3 times in 15 minutes.         |
| `SystemdUnitFailed`      | A systemd unit has been in `failed` state for 5 minutes.          |
| `Watchdog`               | Always-firing heartbeat proving the alerting pipeline is alive.   |

## References

- [ADR 0003: Observability architecture (v2)](adr/0003-observability-architecture.md)
- [ADR 0002: Datasource UID stability](adr/0002-datasource-uid-stability.md)
- [Alerting runbook](runbooks/alerting.md)
- [Grafana runbook](runbooks/grafana.md)
- [Grafana admin password rotation](runbooks/grafana-admin-password.md)
