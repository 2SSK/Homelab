# Grafana admin password rotation

## Important

Grafana's `admin_password` configuration is used only when the
Grafana database is initialized for the first time.

Changing the Ansible Vault value and deploying the role does not
automatically change the existing admin password in Grafana's database.

## Rotation

1. Update `vault_grafana_admin_password` using:

   ```bash
   make vault-edit
   ```
