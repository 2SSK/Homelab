# Grafana admin password rotation

Update `vault_grafana_admin_password` with `make vault-edit`, then run
`make apply`. When `/etc/grafana/admin_password` changes, a handler resets the
password in Grafana's database automatically via `grafana cli`.

## Verify

`make apply` checks both Grafana datasources using the new vault password, or
verify directly:

```bash
ssh ansible-lab sudo sh -s <<'EOF'
pw=$(sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' /etc/grafana/admin_password)
printf 'user = "admin:%s"\n' "$pw" |
  curl -fsS --config - http://192.168.122.208:3000/api/user
EOF
```
