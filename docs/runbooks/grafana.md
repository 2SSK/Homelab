# Runbook: Grafana

Grafana runs as the native systemd unit `grafana.service` on the `monitoring`
host, binding to `private_ip:3000`. Configuration, datasources, and dashboards
are provisioned by `roles/grafana`.

## Access

Via SSH tunnel (or directly if your source IP is in `firewall_admin_cidrs`):

```bash
ssh -L 3000:<private_ip>:3000 <monitoring-host>
```

Open `http://localhost:3000`. For rotating the admin password, see
[grafana-admin-password.md](grafana-admin-password.md).

## Check service health

```bash
systemctl status grafana
curl -fsS http://<private_ip>:3000/api/health
journalctl -u grafana -n 100 --no-pager
```

## Check datasources

Provisioned datasource UIDs (see [ADR 0002](../adr/0002-datasource-uid-stability.md)):

- Prometheus: `prometheus`
- Loki: `loki`

Check health from the monitoring host using the vault-provisioned password file
(credentials are passed via `curl --config -` on stdin, never on the command
line):

```bash
sudo sh -s <<'EOF'
pw=$(sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' /etc/grafana/admin_password)
printf 'user = "admin:%s"\n' "$pw" |
  curl -fsS --config - http://<private_ip>:3000/api/datasources/uid/prometheus/health
echo
printf 'user = "admin:%s"\n' "$pw" |
  curl -fsS --config - http://<private_ip>:3000/api/datasources/uid/loki/health
echo
EOF
```

## Troubleshooting

### No metrics

1. Open Prometheus `/targets` (via SSH tunnel to port `9090`) and verify the
   affected `node` target is `UP`.
2. Check `node_exporter` on the affected host: `systemctl status node_exporter`.
3. Verify firewall rules allow `monitoring` to reach port `9100`.
4. Check the `prometheus` datasource health above.

### No logs

1. Check `alloy` on the affected host: `systemctl status alloy` and
   `journalctl -u alloy -n 50 --no-pager`.
2. Check `loki` on `monitoring`: `systemctl status loki` and
   `curl -fsS http://<private_ip>:3100/ready`.
3. Verify firewall rules allow `nodes` to reach port `3100`.
4. Check the `loki` datasource health above.

### Missing dashboard or provisioning error

Dashboards are read-only and provisioned from
`roles/grafana/files/dashboards/` (`node-exporter-full.json`,
`homelab-services.json`):

1. Inspect `journalctl -u grafana -n 100 --no-pager` for provisioning errors.
2. Confirm JSON files and `roles/grafana/files/dashboards/README.md` notes.
3. Run `make apply` to restore the provisioned configuration and restart
   `grafana`.

## Recovery

Grafana config, datasources, and dashboards are managed by Ansible. After
fixing the cause:

```bash
make apply
```

Re-check `/api/health` and both datasource health endpoints afterward.
