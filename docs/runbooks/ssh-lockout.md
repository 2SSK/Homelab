# Runbook: SSH lockout

The server is running, but nobody can log in over SSH. Ansible, `make apply`,
and every SSH-based tool fail.

## Symptoms

Seen in order during the drill. The failure gets worse as systemd gives up:

| Time after restart | Client sees                                                   | Meaning                                                |
| ------------------ | ------------------------------------------------------------- | ------------------------------------------------------ |
| first seconds      | Connection works                                              | A connection that was already being set up             |
| ~5s                | `kex_exchange_identification: read: Connection reset by peer` | `ssh.socket` accepts, `ssh.service` fails to start     |
| ~10s and later     | `connect to host ... port 22: Connection refused`             | `ssh.socket` hit its start limit and stopped listening |

`ping` and other services still work. Only port 22 is affected.

## Likely causes

1. Invalid sshd config: a hand edit, or a template change deployed without `validate:`
2. A firewall rule that drops port 22 (M3.7 onward)
3. A missing or wrong `authorized_keys` for the admin user (the error is then
   `Permission denied (publickey)`, not a refused connection)
4. fail2ban banned your client IP after repeated failed logins. From another host or the console, `sudo fail2ban-client status sshd` lists banned IPs; `sudo fail2ban-client set sshd unbanip <ip>` clears one.

## Get in: out-of-band console

SSH is the broken thing, so don't use it. Use the console, which needs a local password.

| Environment | Console                                                                                 |
| ----------- | --------------------------------------------------------------------------------------- |
| dev         | `virsh -c qemu:///system console ansible-lab`, Enter to get a prompt, `Ctrl+]` to leave |
| prod        | The VPS provider's web or serial console                                                |

Log in as the admin user (`baseline_admin_user`) with the break-glass password
from the password manager. The vault holds only its hash.

## Diagnose

```bash
sudo sshd -t                                     # names the bad file and line
sudo systemctl status ssh.socket ssh.service --no-pager
sudo journalctl -u ssh -u ssh.socket -n 30 --no-pager
```

For a config error, `sshd -t` prints, for example:

```
/etc/ssh/sshd_config.d/00-ansible-hardening.conf: line 5: Bad configuration option: PasswordAuthentcation
```

## Fix

1. Fix the file `sshd -t` names. For a file managed by Ansible
   (`00-ansible-hardening.conf`), the fastest correct fix is the known-good
   content, then let the next `make apply` own it again.
2. `sudo sshd -t` must print nothing and exit 0.
3. Clear the failed state and start listening again. On Ubuntu 24.04, SSH is
   socket-activated, so the socket has to be restarted too:

   ```bash
   sudo systemctl reset-failed ssh.socket ssh.service
   sudo systemctl restart ssh.socket ssh.service
   ```

   Not yet verified in a drill. Confirm or correct it on the next run.

## Verify

```bash
ss -tln | grep ':22 '                             # on the server: listening
ssh -o BatchMode=yes ansible-lab true; echo $?    # from the laptop: 0
make apply                                        # converges, sshd file back to the managed version
```

## Prevent

- Every sshd change goes through Ansible, with `validate: /usr/sbin/sshd -t -f %s`.
  A bad config is rejected before it reaches the server.
- The handler reloads, never restarts. Open sessions survive a reload.
- Keep a second SSH session open while changing sshd by hand.
- The break-glass password is tested in every drill. A console with an unknown
  password is not a way in.

## Drill log

| Date       | Environment | Cause injected                                     | Lockout confirmed | Recovered    | MTTR |
| ---------- | ----------- | -------------------------------------------------- | ----------------- | ------------ | ---- |
| 2026-12-12 | dev         | Typo in `00-ansible-hardening.conf`, `restart ssh` | 08:50:21 UTC      | `make reset` | n/a  |

2026-12-12: the lockout and its symptoms were confirmed, and the console showed a
login prompt. The break-glass login and the fix steps were **not** performed; the
VM was restored from the `fresh` snapshot instead. The console path stays
unproven until a drill logs in with the break-glass password and records an MTTR.
