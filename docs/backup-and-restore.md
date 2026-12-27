---
created: 2026-03-05
tags: [backup, restic, restore, runbook]
aliases: ["backup guide", "restore runbook"]
---

# backup and restore — homelab

Operator-facing runbook for restic-based backups shipped with this repository. The scripts and systemd templates live under `stacks/backup/`.

overview
--------
- location: `stacks/backup/` (versioned)
- scope: encrypted, incremental backups of system state (`/etc`, systemd units, SSH), application state (docker volumes, bind mounts), and repository artifacts

design goals
------------
- incremental backups with deduplication (restic)
- encrypted at rest
- primary off-host copy on an external USB (mounted at `/mnt/backup`)
- automatable via systemd timers and CI
- regular restore testing (staging + destructive exercises)

quickstart — initialize storage and restic
----------------------------------------
1. mount external USB at `/mnt/backup` (use UUID in `/etc/fstab`):

```bash
sudo mkdir -p /mnt/backup
sudo mount /dev/disk/by-id/<your-device> /mnt/backup
sudo chown root:root /mnt/backup && sudo chmod 700 /mnt/backup
```

2. create restic password file (root-only):

```bash
printf 'REPLACE-WITH-STRONG-PASSWORD' | sudo tee /etc/homelab/restic.pass >/dev/null
sudo chmod 600 /etc/homelab/restic.pass
```

3. copy the example env and point to the password file:

```bash
cp stacks/backup/restic.env.example stacks/backup/restic.env
# edit stacks/backup/restic.env and set RESTIC_PASSWORD_FILE=/etc/homelab/restic.pass
```

4. initialize the restic repository:

```bash
export RESTIC_PASSWORD_FILE=/etc/homelab/restic.pass
restic init --repo /mnt/backup/restic
```

run a backup
------------
From the repository root run:

```bash
sudo bash stacks/backup/backup.sh
```

verify backups
--------------
Run verification and basic integrity checks:

```bash
sudo bash stacks/backup/verify_backup.sh
```

stage and non-destructive restore
--------------------------------
Stage (non-destructive) restores snapshot contents into `/tmp` for inspection:

```bash
sudo bash stacks/backup/restore.sh stage latest
```

destructive restore (example)
-----------------------------
Restore backed-up state from the latest snapshot:

```bash
sudo bash stacks/backup/restore.sh restore latest grafana_data
```

install systemd timers
----------------------
Install the unit and timer templates from `stacks/backup/systemd/` into `/etc/systemd/system/` and enable them:

```bash
sudo cp stacks/backup/systemd/homelab-{backup,prune}.{service,timer} /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now homelab-backup.timer homelab-prune.timer
```

retention & pruning
-------------------
Recommended restic retention policy:

- `--keep-daily 7`
- `--keep-weekly 4`
- `--keep-monthly 6`

Schedule `restic forget` + `--prune` weekly via `homelab-prune.timer`.

offsite copy options
--------------------
- secondary encrypted USB (rotate monthly via `rclone sync`)
- self-hosted MinIO as S3-compatible backend
- copy over Tailscale/SSH with `rclone` or `rsync`

observability
-------------
The verify script writes a Prometheus textfile under `/var/lib/node_exporter/textfile_collector/homelab_backup.prom`. Scrape it and alert on stale backups or verification failures.

troubleshooting
---------------
- restic auth errors: ensure `RESTIC_PASSWORD_FILE` points to a readable file owned by root and `restic.env` references it
- slow backups: inspect volume sizes, disk throughput, and consider logical dumps or block-level snapshots for large datasets

operator checklist
------------------
1. mount USB and initialize restic
2. run `sudo bash stacks/backup/backup.sh`
3. run `sudo bash stacks/backup/verify_backup.sh`
4. install and enable systemd timers if desired
5. schedule monthly destructive restore exercises and keep reports in `/var/backups/homelab/<host>/<ts>/`
