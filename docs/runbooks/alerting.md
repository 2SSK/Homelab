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
