# Provisioned Grafana dashboards

## `node-exporter-full.json`

- Source: <https://grafana.com/grafana/dashboards/1860-node-exporter-full/>
- grafana.com dashboard ID (`gnetId`): `1860`
- Dashboard UID: `rYdddlPWk`
- JSON `version`: `105` (`schemaVersion`: `41`)
- Local modification: `templating.list[ds_prometheus].current` is set to
  `{"selected": true, "text": "Prometheus", "value": "prometheus"}` so the
  dashboard is pinned to the provisioned `prometheus` datasource UID rather
  than relying on the default datasource.
- Enabled opt-in collectors in `roles/node_exporter`: `--collector.processes`
  (Processes Detailed States, PIDs/Threads limits) and `--collector.interrupts`
  (IRQ Detail).
- Expected "No data" on VMs and most VPS hosts (hardware/hypervisor-dependent
  sysfs absent): CPU Frequency Scaling, Hardware Temperature Monitor, Cooling
  Device Utilization, Hardware Fan Speed, CPU Throttling, ECC Memory Errors,
  and Power Supply Status.

## `homelab-services.json`

- Dashboard UID: `homelab-services`
- Datasources: fixed UIDs `prometheus` and `loki`.
- The `$host` variable is populated from Loki's `host` label and is also
  available as a Prometheus label on every node scrape target.
- Panels:
  - Log volume per unit.
  - Error lines per unit.
  - Failed systemd units.
  - Restart increases per unit.
  - Recent error logs.
  - OOM kills per day, split by `oom_scope`.
  - Top OOM-killed processes.
  - Raw kernel OOM kill logs.
- OOM `process` and `oom_scope` values are Loki structured metadata,
  not stream labels. Queries filter them after the stream selector.
- Journal priority values use `error`, `crit`, `alert`, and `emerg` in the
  error panels (Loki reports syslog error priority as `error`, not `err`).
