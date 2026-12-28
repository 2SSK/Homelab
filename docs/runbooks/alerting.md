# Runbook: alerting

How an alert reaches you, what each signal means, and how to test or silence
alerts. The design is in [ADR 0003](../adr/0003-observability-architecture.md).

## The path

```
Prometheus rule ──► Alertmanager (monitoring:9093) ──┬─► email  (Gmail SMTP, real alerts)
                                                    └─► webhook (healthchecks.io, Watchdog only)
```

| Piece | Where | Config |
| ----- | ----- | ------ |
| Rules | `/etc/prometheus/rules/*.yml` | `roles/prometheus/templates/watchdog.yml.j2` |
| Routing, receivers | `/etc/alertmanager/alertmanager.yml` | `roles/alertmanager/templates/alertmanager.yml.j2` |
| SMTP password, ping URL | `/etc/alertmanager/smtp_auth_password`, `watchdog_ping_url` (0640 root:alertmanager) | vault: `vault_alertmanager_smtp_password`, `vault_watchdog_ping_url` |

`Watchdog` (`vector(1)`) always fires. A child route sends it only to the
healthchecks.io webhook every 4 minutes. The check has a 5 minute period and
5 minute grace, so healthchecks.io emails you when no ping has arrived for
10 minutes.

## What each signal means

| You receive | Meaning | Do |
| ----------- | ------- | -- |
| Email from Alertmanager (`[FIRING:1] ...`) | A real alert fired | Follow the alert's runbook |
| Email from Alertmanager (`[RESOLVED] ...`) | It cleared | Nothing, check it matches what you did |
| healthchecks.io "DOWN" | The **alerting path itself** is broken: Prometheus, Alertmanager, the monitoring host or its network. Real alerts are not reaching you either | Treat as an incident, see below |
| healthchecks.io "UP" | The path recovered | Check for alerts that fired while it was down |
| A `Watchdog` email | Routing is broken: the child route stopped matching | Fix `alertmanager.yml.j2` |

## healthchecks.io says DOWN

Work from the end of the path back to the start:

```bash
ssh <monitoring-host>
IP=<private_ip>
systemctl is-active alertmanager prometheus
curl -s http://$IP:9093/-/ready
curl -s http://$IP:9090/api/v1/alerts | jq '.data.alerts[].labels.alertname'   # Watchdog listed?
curl -s http://$IP:9093/metrics | grep 'notifications_failed_total{integration="webhook"' | grep -v ' 0$'
journalctl -u alertmanager -u prometheus --since -30m
```

- A service is down: `make apply` restores it, then `journalctl` tells you why it stopped.
- Watchdog not in Prometheus: the rules did not load. Look for `promtool` errors in the last apply.
- Webhook failures above 0: the host cannot reach `hc-ping.com` (DNS, outbound network) or the ping URL is wrong.

## Send a test alert

From the monitoring host:

```bash
/opt/alertmanager/current/amtool alert add TestAlert severity=warning \
  --annotation=summary="test from $(hostname)" \
  --alertmanager.url=http://<private_ip>:9093
```

Arguments without a flag are labels. Annotations need `--annotation`. The
email arrives after `group_wait` (30s). The alert resolves by itself after
`resolve_timeout` (5m), because amtool sends no end time. Not in the inbox: check spam, then
`notifications_failed_total{integration="email"}` and the journal. `authError`
means the app password is wrong or revoked.

## Silence during maintenance

```bash
AM=--alertmanager.url=http://<private_ip>:9093
amtool silence add instance=<host>:9100 --duration=1h --comment="kernel patch" $AM
amtool silence query $AM
amtool silence expire <id> $AM
```

Silence the narrowest matcher that works. Never silence `Watchdog`: it would
turn off the only alert that says alerting is dead. Silences are stored in
`/var/lib/alertmanager`, so they survive restarts.

## Alert runbooks

One short section per rule in `roles/prometheus/files/rules/`. Headings match
each alert's `runbook_url` anchor.

### InstanceDown

- **Meaning:** Prometheus could not scrape `node_exporter` for 2 minutes.
- **First checks:** `ping`/`ssh <host>`, `systemctl status node_exporter`, `journalctl -u node_exporter -n 50`, and check nftables allows port 9100 from `monitoring`.
- **Fix:** Start or repair `node_exporter` (or re-run `make apply`); if the host is unreachable, investigate power, network, or hypervisor console.

### HostCPUHigh

- **Meaning:** Average non-idle CPU stayed above 90% for 10 minutes.
- **First checks:** `top`/`htop` or `ps -eo pid,comm,pcpu --sort=-pcpu | head`, and check recent deploys or cron jobs on the host.
- **Fix:** Stop or throttle the runaway process/unit; if sustained load is expected, resize vCPUs or spread services across hosts.

### HostMemoryLow

- **Meaning:** Available memory stayed below 10% of total RAM for 5 minutes.
- **First checks:** `free -m`, `ps -eo pid,comm,rss --sort=-rss | head`, and `systemd-cgtop --order=memory -n 1`.
- **Fix:** Restart or tune the leaking service, check its `MemoryHigh`/`MemoryMax` limits, or add RAM if steady usage legitimately exceeds the host budget.

### HostLoadHigh

- **Meaning:** 5-minute load average per CPU stayed above 2 for 15 minutes.
- **First checks:** `uptime`, `vmstat 1 5`, `ps -eo stat,pid,comm,pcpu --sort=-pcpu | head`, and `iostat -x 1 3` (check for `D`-state I/O wait vs CPU saturation).
- **Fix:** Resolve the CPU or disk I/O bottleneck driving the runnable/uninterruptible queue; stop stuck jobs or scale resources if persistent.

### HostDiskAlmostFull

- **Meaning:** A non-virtual filesystem has had less than 10% free space for 5 minutes.
- **First checks:** `df -h`, `du -xhd1 / | sort -h`, and check `/var/log`, `/var/lib/loki`, `/var/lib/prometheus`, and `journalctl --disk-usage`.
- **Fix:** Remove stale files/downloads, vacuum old journald logs (`journalctl --vacuum-time=7d`), verify Loki/Prometheus retention is active, or grow the disk.

### HostDiskWillFill

- **Meaning:** Based on the last 6 hours of growth, the filesystem is under 40% free and predicted to hit 0 bytes within 24 hours (sustained for 1 hour).
- **First checks:** `df -h`, `find / -xdev -type f -size +100M -mtime -1`, and inspect the trend in Grafana's Node Exporter Full dashboard.
- **Fix:** Find and stop whatever is growing rapidly (runaway logs, backups, TSDB/chunks); prune unnecessary data or expand the volume before it fills.

### HostInodesLow

- **Meaning:** A non-virtual filesystem has had less than 10% free inodes for 5 minutes (many small files).
- **First checks:** `df -i` and `du --inodes -xd2 / | sort -n | tail -n 20`.
- **Fix:** Delete or archive the directory accumulating tiny files (temp files, mail queues, caches) and fix the job creating them.

### HostFilesystemReadOnly

- **Meaning:** A non-virtual filesystem has been mounted read-only for 2 minutes.
- **First checks:** `findmnt -o TARGET,SOURCE,OPTIONS`, `dmesg -T | tail -n 50`, and `journalctl -k -n 50` for ext4/I/O errors.
- **Fix:** Treat underlying disk/controller errors seriously: back up unpersisted data, inspect SMART/hypervisor health, and schedule `fsck` from maintenance/reboot.

### HostOOMKill

- **Meaning:** The kernel OOM killer terminated at least one process in the last 5 minutes (global or cgroup limit).
- **First checks:** Check the **OOM** row on the **Homelab Services** dashboard (or `{unit="kernel"} | oom_scope!=""` in Grafana Explore) and `journalctl -k --since -30m | grep -i -E 'oom|killed process'`.
- **Fix:** Inspect why the victim hit host RAM or its unit's `MemoryMax` (`systemctl show <unit> -p MemoryHigh -p MemoryMax -p MemoryPeak`); fix the leak or adjust the limit in the role defaults.

### SystemdUnitFlapping

- **Meaning:** A systemd service restarted more than 3 times in the last 15 minutes.
- **First checks:** `systemctl status <unit>` and `journalctl -u <unit> --since -30m` (now includes PID 1 lifecycle lines).
- **Fix:** Fix the crash cause (bad config, missing secret/dependency, permission error, or OOM kill) and re-run `make apply` if config drifted.

### SystemdUnitFailed

- **Meaning:** A systemd unit has been in the `failed` state for 5 minutes.
- **First checks:** `systemctl --failed`, `systemctl status <unit>`, and `journalctl -u <unit> -n 100`.
- **Fix:** Resolve the root cause, restart the unit (or run `make apply`), and clear obsolete transient failures with `systemctl reset-failed <unit>`.

### Watchdog

- **Meaning:** Heartbeat alert (`vector(1)`) that always fires to prove Prometheus → Alertmanager → healthchecks.io is working.
- **First checks:** If you received this as an **email**, Alertmanager routing is broken; inspect `/etc/alertmanager/alertmanager.yml` and confirm the `Watchdog` child route matches `heartbeat`.
- **Fix:** Restore the `Watchdog` route in `roles/alertmanager/templates/alertmanager.yml.j2` and run `make apply`. Never silence `Watchdog`.

## Drill log

### 2026-12-19: Alertmanager stopped for 11 minutes

Single node `ansible-lab`, times in UTC.

| Time | Event |
| ---- | ----- |
| 10:03:33 | Test alert sent with `amtool`. Alertmanager sent 1 email |
| 10:04:33 | `systemctl stop alertmanager` |
| ~10:05 | Prometheus: `up{job="alertmanager"} = 0`. It cannot alert on this, because its alerts go through the Alertmanager that is down |
| 10:15:33 | `systemctl start alertmanager` |
| 10:15:34 | `/-/ready` returns 200 (1s) |
| by 10:17:04 | First Watchdog ping after restart, 0 webhook failures |

- Recovery: the path was back within 90s of the restart.
- Detection: healthchecks.io was configured to report DOWN after 10 minutes
  without a ping (5m period + 5m grace). The DOWN and UP email times were not
  recorded, so detection time is still unmeasured. Record them on the next run.
- Routing: Watchdog produced 0 emails during the whole run, so the child
  route catches it before the email route.

### 2026-12-21: node_exporter stopped, inhibition checked

Single node `ansible-lab`, times in UTC.

| Time | Event |
| ---- | ----- |
| 11:29:45 | `systemctl stop node_exporter` |
| 11:30:05 | `InstanceDown` pending (20s: one scrape plus one evaluation) |
| 11:32:06 | `InstanceDown` firing (`for: 2m`) |
| by 11:32:51 | Exactly 1 email: `[FIRING:1] InstanceDown` |
| 11:32:51 | Test alert with the same `instance`: suppressed by the inhibit rule |
| 11:32:51 | Test alert with another `instance`: delivered (`equal: [instance]` works) |
| 11:33:36 | `systemctl start node_exporter` |
| 11:33:51 | `InstanceDown` cleared in Prometheus |
| ~11:38 | `[RESOLVED]` emails for `InstanceDown` and the other-instance test alert (sent at the next `group_interval`, 5m) |

- Failure to email: about 3 minutes (20s detection + 2m `for` + 30s `group_wait`).
- Recovery to `[RESOLVED]` email: up to 5 minutes, set by `group_interval`.
- Found before the drill: `HostFilesystemReadOnly` fired on the idle VM.
  node_exporter ran with `ProtectProc=invisible`, could not read
  `/proc/1/mountinfo` and reported its own sandbox mounts, which are read-only
  under `ProtectSystem=strict`. Removing `ProtectProc=invisible` fixed it (8
  false read-only mounts down to 0).

### 2026-12-25: SystemdUnitFlapping and dashboard error-panel drill

Single node `ansible-lab`, times in UTC. Test unit `drill-flaky` was stopped
and cleaned up afterwards; no units were left in `failed`.

| Time | Event | Result |
| ---- | ----- | ------ |
| 04:51:47 | Unit `drill-flaky` started, restarting every 20s | — |
| 04:53:27 | `SystemdUnitFlapping` firing | 1m40s after start, at 5 restarts (rule has no `for:`, fires once count passes 3) |
| by 04:54:12 | Emails | Exactly 1 |
| 04:58:12 | 4 more minutes of flapping | Still 1 email: grouping and the 4h `repeat_interval` hold back repeats |
| — | Dashboard query `level=~"err\|crit\|alert\|emerg"` | 0 lines |
| — | Corrected query `level=~"error\|crit\|alert\|emerg"` | 1 line (the test error sent) |

- Alerting: `SystemdUnitFlapping` fired on schedule and deduplicated repeat
  notifications properly.
- Dashboard bug confirmed: Loki stores error-level entries as `error`, not
  `err`, leaving both error panels blind until the regex was fixed.
- Finding for M8: the unit's own `exit 1` messages did not count as errors.
  systemd logs a service's stderr at `info` priority unless the service marks
  its own level, so the Go API must emit structured JSON logs with a `level`
  field. Without that, "error lines" only counts messages systemd itself writes
  about the unit.
