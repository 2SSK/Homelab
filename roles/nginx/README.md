# Nginx

Installs Nginx on the `web` inventory group and configures it as the
reverse proxy for Grafana with JSON access logs.

## Architecture

```text
Administrator
     |
     | TCP/80
     v
   Nginx
   :80
     |
     | HTTP over private network
     v
  Grafana
  :3000
```

## Decisions

1. **Separate playbook (`playbooks/web.yml`):** Kept in its own playbook and
   imported by `playbooks/site.yml`, matching `base.yml` and `monitoring.yml`.
   Each stack can run independently (`make apply PLAYBOOK=playbooks/web.yml`)
   while `site.yml` stays the single entry point that converges everything.
2. **Config validation (`nginx -t -c %s`):** Ansible renders the template to a
   temp file and runs `nginx -t -c <tmp>` before replacing `/etc/nginx/nginx.conf`.
   Absolute `include` directives (`/etc/nginx/mime.types`,
   `/etc/nginx/modules-enabled/*.conf`, `/etc/nginx/conf.d/*.conf`) resolve
   against the live filesystem during validation, so a syntax error in either
   the template or an included file aborts before the live config is touched.
   Validation only triggers when `nginx.conf` itself changes, and a reload
   handler applies changes without dropping connections.
3. **systemd drop-in instead of copying the vendor unit:** Ubuntu 24.04's
   `/usr/lib/systemd/system/nginx.service` has no sandboxing or memory limits.
   `override.conf` layers `MemoryHigh`/`MemoryMax` and hardening
   (`ProtectSystem=strict`, `PrivateTmp`, `NoNewPrivileges`,
   `RestrictAddressFamilies=AF_INET AF_INET6 AF_UNIX`,
   `SystemCallFilter=@system-service`, `MemoryDenyWriteExecute=true`, etc.)
   onto the vendor unit, bringing `systemd-analyze security` from `4.8` to `3.0`.
   `MemoryDenyWriteExecute` is safe because nginx defaults to `pcre_jit off`.
   The root master process retains `CAP_NET_BIND_SERVICE`, `CAP_CHOWN`,
   `CAP_SETUID`, `CAP_SETGID`, and `CAP_DAC_OVERRIDE` (needed because Ubuntu's
   `/var/log/nginx/error.log` and `/etc/logrotate.d/nginx` use
   `0640 www-data adm`). `CAP_KILL` is not needed: reload signals the root
   master (same UID) and master signals `www-data` workers over its Unix
   socketpair. Writable paths are restricted to `/var/log/nginx` and
   `/var/lib/nginx`.
