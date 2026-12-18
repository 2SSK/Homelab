# Runbook: emergency patching

A security fix has to reach every node now, without waiting for the nightly
unattended upgrade and without taking all nodes down at once.

## How patching works normally

| Mechanism | What it does | Reboots? |
| --------- | ------------ | -------- |
| `unattended-upgrades` (`apt-daily-upgrade.timer`, daily) | Installs updates from the security pockets | Never (`Automatic-Reboot "false"`, set by `roles/baseline`) |
| `make patch` (`playbooks/patch.yml`) | Full `dist-upgrade` on one host at a time, reboots only if `/var/run/reboot-required` exists, then checks services | Yes, one host at a time |

So a security fix is usually already installed. What it may still need is a
**reboot** (kernel, libc, systemd) or a **restart** of the service that uses
the library. Emergency patching is mostly about getting that done safely.

## 1. Is a host affected?

```bash
ssh <host> 'apt-cache policy <package>'             # installed vs candidate version
ssh <host> 'apt list --upgradable 2>/dev/null'      # everything pending
ssh <host> 'cat /var/run/reboot-required.pkgs'      # which packages want a reboot
ssh <host> 'uname -r'                               # running kernel
```

Compare the installed version with the fixed version in the Ubuntu Security
Notice (USN) for the CVE. Installed >= fixed and, for a kernel, running
kernel = fixed kernel means the host is not affected.

## 2. Patch one host first

`make patch` always targets every node, so run the playbook directly with
`--limit`:

```bash
uv run ansible-playbook -i inventory/dev playbooks/patch.yml \
  --vault-id dev@$HOME/.config/homelab/vault-dev.pass --limit <host>
```

The play runs `preflight` first, so a host that is low on disk or has no time
sync fails before anything changes.

## 3. Then the rest

```bash
make patch
```

`serial: 1` and `max_fail_percentage: 0` mean the first host that fails a check
stops the rollout. The remaining hosts are untouched. Fix the cause, then run
`make patch` again: hosts that are already patched skip the reboot.

## 4. Verify

The playbook already checks that `ssh.socket`, `nftables`, `fail2ban` and
`node_exporter` are active and that `/metrics` answers. After it, confirm by hand:

```bash
ssh <host> 'uname -r; uptime -s; ls /var/run/reboot-required'   # new boot, file gone
make test-firewall                                              # firewall came back after the reboot
make test-idempotency                                           # config unchanged by the upgrade
```

## 5. Roll back a bad kernel

The previous kernel stays installed: `Remove-Unused-Kernel-Packages` keeps the
running one and one older. Check with `dpkg -l 'linux-image-[0-9]*'`.

**The host still boots and SSH works:** make the older kernel the default.
`grub-reboot` (one boot only) does not work here, because the image sets
`GRUB_DEFAULT=0`, not `saved`.

```bash
ssh <host> "sudo grep -E \"^\s*(menuentry|submenu) '\" /boot/grub/grub.cfg | cut -c1-90"
# "1>2" = 2nd top-level entry (Advanced options), its 3rd item: usually the older
# kernel, after the newest kernel and its recovery mode. Check the list first.
ssh <host> 'echo "GRUB_DEFAULT=\"1>2\"" | sudo tee /etc/default/grub.d/99-kernel-rollback.cfg && sudo update-grub && sudo reboot'
```

Check `uname -r` afterwards, then hold the bad kernel
(`sudo apt-mark hold linux-image-<version>`) until a fixed one ships. When it
does, delete `99-kernel-rollback.cfg`, run `sudo update-grub` and patch again.

**The host does not boot:** use the out-of-band console (see
[ssh-lockout.md](ssh-lockout.md)). The cloud image sets `GRUB_TIMEOUT=0` with a
hidden menu, so press `Esc` repeatedly while the VM starts to get the GRUB menu,
then pick *Advanced options* and the older kernel.

Neither rollback path has been tested in a drill yet.

## Drill log

| Date       | Environment | What ran | Result |
| ---------- | ----------- | -------- | ------ |
| 2026-12-18 | dev | `make patch` (13 packages upgraded, reboot required) | Rebooted 09:09 UTC, checks passed |
| 2026-12-18 | dev | `touch /var/run/reboot-required`, `make patch` | Rebooted in 55s total run time, all 4 services active, `/metrics` up, `make test-firewall` and `make test-idempotency` pass |
| 2026-12-18 | dev | `make patch` with nothing pending | Reboot skipped, `changed=0`, 14s |

Kernel stayed `6.8.0-155-generic` in all runs: no newer kernel was published at
the time. A real kernel update, and the rollback above, remain to be drilled.
